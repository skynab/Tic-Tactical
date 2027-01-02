extends SceneTree

# Plays whole roguelike runs through the real game and reports how often they
# are won, for checking the balance after a change. It changes nothing: the
# tables it measures are in RunState.gd and EndlessRounds.gd.
#
#   godot --headless --path tictactoe --script res://tests/simulate_runs.gd -- --runs=50
#
# `--help` lists the options. Run N of every line-up plays seed SEED + N - 1,
# and the stand-ins' dice come from the seed too, so the same command always
# gives the same answer, and two versions of the game are measured on the same
# runs.
#
# The stand-ins play both kinds of decision:
#   - On the board, AIPlayer picks X's moves and items, at the level in PLAYERS.
#     It only sees what a player would (not a mark hidden by the Fog).
#   - Between fights, the simple rules under "Between fights" below pick
#     rewards, stops, shopping and event choices. They're the same for every
#     stand-in, so the gap between two of them is down to play on the board.
# Everything goes through the handlers the real buttons call, so relics, items,
# rivals, boss rules and terrain all work as they do for a player.
#
# It uses a throwaway save, never the player's own profile.

# Who plays: the AIPlayer levels each turn's is drawn from.
const PLAYERS := {
	"careless": [AIPlayer.EASY],
	"casual": [AIPlayer.EASY, AIPlayer.MEDIUM],
	"reasonable": [AIPlayer.MEDIUM],
	"strong": [AIPlayer.HARD],
}

const USAGE := """Plays whole runs and reports win rates.

  --runs=N        runs for each line-up (default 20)
  --player=LIST   careless, casual, reasonable, strong, or all (default reasonable)
  --character=LIST  a character's id, or all (default novice)
  --tier=LIST     0 to 5, or all (default 0)
  --elites=WHEN   skip, or take: fight one whenever at least half healthy (default skip)
  --unlocks=WHAT  all, or none: only what a new player has (default all)
  --endless       keep going past the boss until the hearts run out, and report
                  how far that gets
  --seed=N        the first run's seed (default 1)
  --jobs=N        how many copies of the game to play in at once (default: one
                  fewer than this computer's cores)
  --log           also print a line for each run
  --help          show this

A LIST is separated by commas, and every combination is a line-up of its own."""

# A round that takes this many moves of ours, or a run this many fights, is
# going nowhere: the run is dropped, and the report says so.
const MAX_MOVES := 300
const MAX_FIGHTS := 80
# With --endless, a run that has won this many past the boss stops there, and
# counts as that many: nothing has stopped it, so it could go on for hours.
const ENOUGH_PAST := 40

var runs := 20
var first_seed := 1
var jobs := maxi(1, OS.get_processor_count() - 1)
var elites := "skip"
var unlocks := "all"
var endless := false
var log_runs := false
# Set in the copies --jobs starts: which share of the runs is theirs, and the
# file to leave the results in.
var share := 0
var shares := 1
var out_path := ""

var profile_path := "user://simulate_profile_%d.cfg" % OS.get_process_id()
# Every line-up asked for: {"player", "character", "tier"}.
var lineups: Array = []
# Runs still to play here: {"lineup": index, "seed": int}.
var queue: Array = []
# A record for each run played (see _play_run).
var records: Array = []
var workers: Array = []
var started := Time.get_ticks_msec()
var last_note := 0

# Not typed as Main and RunController: those need the Multiplayer autoload, which
# isn't there yet when this script is compiled.
var main: Node
var run_mode: Node
var dice := RandomNumberGenerator.new()

# ---------------------------------------------------------------------------
# Setting up
# ---------------------------------------------------------------------------

func _initialize() -> void:
	Engine.set_meta(Profile.META_PATH, profile_path)
	var problem := _read_options()
	if problem != "":
		if problem != "help":
			printerr(problem + "\n")
		print(USAGE)
		quit(0 if problem == "help" else 2)
		return
	for at in range(lineups.size()):
		for n in range(runs):
			queue.append({"lineup": at, "seed": first_seed + n})
	if out_path != "":
		queue = range(share, queue.size(), shares).map(func(i): return queue[i])
	else:
		jobs = clampi(jobs, 1, queue.size())
		if jobs > 1:
			_start_workers()
	_play_all.call_deferred()

# Read the command line. Returns what's wrong with it, or "".
func _read_options() -> String:
	var players: Array = ["reasonable"]
	var characters: Array = ["novice"]
	var tiers: Array = ["0"]
	var all_tiers: Array = range(RunState.TIERS.size()).map(func(t): return str(t))
	for arg in OS.get_cmdline_user_args():
		var name := arg.get_slice("=", 0)
		var value := arg.substr(name.length() + 1)
		match name:
			"--help", "-h":
				return "help"
			"--log":
				log_runs = true
			"--endless":
				endless = true
			"--runs", "--seed", "--jobs", "--share", "--shares":
				if not value.is_valid_int() or value.to_int() < (0 if name == "--share" else 1):
					return "%s needs a whole number, 1 or more, not '%s'." % [name, value]
				set({"--seed": "first_seed"}.get(name, name.trim_prefix("--")), value.to_int())
			"--out":
				out_path = value
			"--player":
				players = _list(value, PLAYERS.keys())
			"--character":
				characters = _list(value, RunState.CHARACTERS.keys())
			"--tier":
				tiers = _list(value, all_tiers)
			"--elites", "--unlocks":
				var choices: Array = ["skip", "take"] if name == "--elites" else ["all", "none"]
				if not choices.has(value):
					return "%s is %s, not '%s'." % [name, " or ".join(choices), value]
				set(name.trim_prefix("--"), value)
			_:
				return "Unknown option '%s'." % arg
	for entry in [["player", players, PLAYERS.keys()], ["character", characters, RunState.CHARACTERS.keys()], ["tier", tiers, all_tiers]]:
		for id in entry[1]:
			if not entry[2].has(id):
				return "No %s '%s'. Choose from %s." % [entry[0], id, ", ".join(entry[2])]
	for player in players:
		for character in characters:
			for tier in tiers:
				lineups.append({"player": player, "character": character, "tier": int(tier)})
	return ""

func _list(value: String, everything: Array) -> Array:
	if value == "all":
		return everything
	var out: Array = []
	for id in value.split(","):
		if not out.has(id):
			out.append(id)
	return out

# ---------------------------------------------------------------------------
# Sharing the work out
# ---------------------------------------------------------------------------

func _start_workers() -> void:
	for n in range(jobs):
		var path := ProjectSettings.globalize_path("user://simulate_%d_%d.dat" % [OS.get_process_id(), n])
		var args: Array = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/simulate_runs.gd", "--"]
		args.append_array(OS.get_cmdline_user_args())
		args.append_array(["--share=%d" % n, "--shares=%d" % jobs, "--out=" + path])
		workers.append({"pid": OS.create_process(OS.get_executable_path(), args), "path": path})

# Wait for the copies and gather up what they played. False if any fell short.
func _gather() -> bool:
	while workers.any(func(w): return int(w["pid"]) > 0 and OS.is_process_running(w["pid"])):
		await create_timer(0.25).timeout
		var done := 0
		for worker in workers:
			done += _read_records(worker["path"]).size()
		_note_progress(done)
	for worker in workers:
		records.append_array(_read_records(worker["path"]))
		if FileAccess.file_exists(worker["path"]):
			DirAccess.remove_absolute(worker["path"])
	# In the order one copy would have played them.
	records.sort_custom(func(a, b): return [a["lineup"], a["seed"]] < [b["lineup"], b["seed"]])
	return records.size() == queue.size()

# The records in a copy's file, which it may be part way through writing.
func _read_records(path: String) -> Array:
	var out: Array = []
	var file := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
	while file != null and file.get_position() + 4 <= file.get_length():
		var size := file.get_32()
		if file.get_position() + size > file.get_length():
			break
		out.append(bytes_to_var(file.get_buffer(size)))
	return out

func _note_progress(done: int) -> void:
	if out_path == "" and Time.get_ticks_msec() - last_note > 15000:
		last_note = Time.get_ticks_msec()
		printerr("%d of %d runs played (%ds)" % [done, queue.size(), (last_note - started) / 1000])

func _play_all() -> void:
	last_note = started
	var whole := true
	if not workers.is_empty():
		whole = await _gather()
	else:
		var file := FileAccess.open(out_path, FileAccess.WRITE) if out_path != "" else null
		for job in queue:
			var record: Dictionary = await _play_run(lineups[job["lineup"]], job["seed"])
			record["lineup"] = job["lineup"]
			records.append(record)
			if file != null:
				var bytes := var_to_bytes(record)
				file.store_32(bytes.size())
				file.store_buffer(bytes)
				file.flush()
			_note_progress(records.size())
		_clear_profile()
	if out_path == "":
		_report()
	if not whole:
		printerr("Only %d of %d runs came back: a copy of the game stopped early." % [records.size(), queue.size()])
	quit(0 if whole else 1)

func _clear_profile() -> void:
	Profile.open(profile_path).clear_run()
	if FileAccess.file_exists(profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(profile_path))

# ---------------------------------------------------------------------------
# Playing a run
# ---------------------------------------------------------------------------

# Play one run to its end, in a game of its own. Returns:
#   seed, won, score, hearts — how it came out
#   round     — the furthest round reached
#   past      — fights won past the boss
#   fights    — every fight played, in order (see _play_fight)
#   stuck     — why it was dropped, or ""
func _play_run(lineup: Dictionary, run_seed: int) -> Dictionary:
	_clear_profile()
	var profile := Profile.open(profile_path)
	profile.tutorial_seen = true
	profile.sound = false
	profile.animations = "off"
	profile.save()
	root.size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	main = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	run_mode = main.run_mode
	# The computer answers, and the screens come up, before a call returns.
	main.ai_move_delay = 0.0
	run_mode.run_result_delay = 0.0
	dice.seed = hash("%d:stand-in" % run_seed)
	run_mode.start_run(run_seed, {
		"character": lineup["character"], "tier": lineup["tier"],
		"locked": [] if unlocks == "all" else Profile.new().locked_ids()})

	var run: RunState = run_mode.run
	var fights: Array = []
	var stuck := ""
	var most := MAX_FIGHTS + (4 * ENOUGH_PAST if endless else 0)
	# As they were when the run was won, if it was.
	var hearts := 0
	while stuck == "" and not run.is_over() and run.endless_wins() < ENOUGH_PAST:
		if fights.size() >= most:
			stuck = "still going after %d fights" % most
			break
		var fight := _play_fight(run, PLAYERS[lineup["player"]])
		stuck = fight["stuck"]
		if stuck == "":
			fights.append(fight)
			# Give the screens the frame they expect.
			await process_frame
			if not run.endless:
				hearts = maxi(0, run.hearts)
			if endless and run.can_go_on():
				run_mode.go_on()
			stuck = _move_on(run)
	var record := {
		"seed": run_seed, "won": run.is_won(), "score": run.score(), "hearts": hearts,
		"round": run.furthest_round(), "past": run.endless_wins(), "fights": fights, "stuck": stuck,
	}
	main.queue_free()
	await process_frame
	return record

# Play the fight on the board. Returns:
#   name, elite, rival, rule — what it was
#   stretch — how far past the boss: 0 up to it, then 1, 2...
#   result — "won", "lost" or "drawn"
#   stuck  — why it couldn't be finished, or ""
func _play_fight(run: RunState, levels: Array) -> Dictionary:
	var fight := {
		"name": String(run.current_round()["name"]), "elite": run.in_elite,
		"rival": run_mode.rival, "rule": run_mode.boss_rule, "result": "", "stuck": "",
		"stretch": run.endless_wins() / EndlessRounds.STRETCH + 1 if run.endless else 0,
	}
	run_mode.readout.threat_dialog.hide()
	# Marks we've bumped into in the Fog, until the turn is over.
	var bumped: Array = []
	for _n in range(MAX_MOVES):
		if main.game_over:
			fight["result"] = {RunState.PLAYER: "won", RunState.COMPUTER: "lost"}.get(main.round_winner, "drawn")
			return fight
		if main.current_player != RunState.PLAYER:
			fight["stuck"] = "the computer didn't move in %s" % fight["name"]
			return fight
		var state := _what_we_see(levels[dice.randi_range(0, levels.size() - 1)], bumped)
		# As the computer does with its own, leave items alone half way
		# through a double turn.
		var use: Dictionary = {}
		if run_mode._extra_placements == 0:
			use = AIPlayer.think_item.call(state, run.items, dice, Callable())
			# A mark we've only bumped into in the Fog can't be aimed at.
			if bumped.has(use.get("index", -1)):
				use = {}
		if not use.is_empty():
			var held := run.item_count(use["id"])
			_use_item(use)
			# (Winning with it can bring another: the Tinkerer.)
			if main.game_over:
				continue
			if run.item_count(use["id"]) >= held:
				fight["stuck"] = "%s wouldn't work in %s" % [use["id"], fight["name"]]
				return fight
			if int(use.get("then", -1)) < 0:
				continue
		var move: Dictionary = AIPlayer.choose_move(state, dice) if use.is_empty() \
			else {"type": "place", "index": use["then"]}
		if move.is_empty():
			fight["stuck"] = "nowhere to move in %s" % fight["name"]
			return fight
		if move["type"] == "shift":
			main._on_shift(move["dir"])
			bumped.clear()
		elif int(main.board[move["index"]]) != 0:
			main._on_cell_pressed(move["index"])
			bumped.append(move["index"])
		else:
			main._on_cell_pressed(move["index"])
			bumped.clear()
	fight["stuck"] = "%s went on for %d moves" % [fight["name"], MAX_MOVES]
	return fight

# The round as AIPlayer takes it, from our side of the board.
func _what_we_see(level: int, bumped: Array) -> Dictionary:
	var state: Dictionary = main._ai_state(main.bonus_armed.keys().filter(func(i): return main.bonus_armed[i]))
	var board: Array = main._visible_board()
	for i in bumped:
		board[i] = main.board[i]
	state["board"] = board
	state["player"] = RunState.PLAYER
	state["difficulty"] = level
	# These two are the rival's.
	state["steals_left"] = 0
	state["shift_cost"] = AIPlayer.SHIFT_COST
	return state

# Use an item as AIPlayer.think_item means it: press it, then what it's aimed at.
func _use_item(use: Dictionary) -> void:
	run_mode.item_bar._on_item_pressed(use["id"])
	for key in ["from", "index"]:
		if use.has(key):
			main._on_cell_pressed(use[key])
	if use.has("dir"):
		main._on_shift(use["dir"])

# ---------------------------------------------------------------------------
# Between fights
# ---------------------------------------------------------------------------

# Deal with every screen from the end of one fight to the start of the next.
# Returns why it couldn't, or "".
func _move_on(run: RunState) -> String:
	for _n in range(30):
		if run.is_over():
			return ""
		if run_mode._run_result_open:
			run_mode._on_run_result_closed()
		elif run_mode.between._reward_open:
			run_mode.between._take_reward(_best(run.offers.map(func(offer): return _worth(run, offer))))
		elif run_mode.between._choosing:
			run_mode.between._on_map_node_pressed(_pick_stop(run))
		elif run_mode.between._node_open:
			_visit(run)
		elif not main.game_over:
			return ""
		else:
			break
	return "no way on after %s" % run.last_round()["name"]

# The place of the largest number, the first of them if there's a tie.
func _best(values: Array) -> int:
	return values.find(values.max())

func _hurt(run: RunState) -> int:
	return run.max_hearts - run.hearts

# What a reward is worth to us, on about the scale of the shops' prices.
# They're judgment calls, kept rough on purpose: a new shape comes first until
# there are a few, relics that act on the board beat ones that pay coins, and
# hearts count for more the more are gone.
func _worth(run: RunState, reward: Dictionary) -> float:
	match String(reward["type"]):
		"shape":
			return 10.0 if run.shapes.size() < 4 else 6.0
		"relic":
			if reward["id"] in ["purse", "piggy_bank", "haggler", "star_seeker"]:
				return 5.0
			return 9.0 if reward["id"] in ["first_strike", "second_wind", "compass", "head_start"] else 7.0
		"upgrade":
			return 5.0
		"item":
			return 4.0
		"heart":
			return 2.5 * mini(RunState.MEND_HEAL, _hurt(run)) + (4.0 if run.hearts <= 3 else 0.0)
		"cleanse":
			return 7.0
		"bargain":
			var both := 0.0
			for part in reward["rewards"]:
				both += _worth(run, part)
			# A curse costs about what a shop would charge to lift it, and more.
			return both - 8.0
	return 0.0

# Which of the stops we can get to: a rest when hurting, a shop with coins to
# spend, and otherwise whatever's there.
func _pick_stop(run: RunState) -> int:
	var open := run.open_stops()
	return open[_best(open.map(func(index):
		match String(run.fork_nodes()[index]["type"]):
			"elite":
				return 9 if elites == "take" and run.hearts * 2 >= run.max_hearts else 0
			"rest":
				return 8 if _hurt(run) >= 4 else 2
			"shop":
				return 5 if run.coins >= RunState.PRICES["shape"] else 1
		return 3))]

func _visit(run: RunState) -> void:
	match run_mode.between._node_kind:
		"shop":
			# The best thing we can pay for, until nothing's worth its price.
			while true:
				var values: Array = run.shop.map(func(slot):
					if slot["sold"] or run.coins < int(slot["price"]):
						return -1.0
					return _worth(run, slot["reward"]))
				if values.is_empty() or values.max() < 4.0:
					break
				run_mode.between._on_buy(_best(values))
		"event":
			run_mode.between._on_event_choice(_event_choice(run, run_mode.between._event_id))
		"rest":
			# Heal if there's much to heal, or train our lines.
			run_mode.between._on_rest_choice(run.rest_options()[0 if _hurt(run) >= 2 else 1])
	run_mode.between._on_node_left()

# Take what an event offers when it's cheap for what it gives. Curses aren't,
# nor is gambling coins. The last choice always walks away, so an event that
# isn't here is passed by.
func _event_choice(run: RunState, id: String) -> int:
	var wanted: Array = []
	match id:
		"cache":
			wanted = [0]
		"shrine":
			wanted = [0] if run.hearts >= 7 and run.shapes.size() > 1 else []
		"smith":
			wanted = [1, 0]
		"fountain":
			wanted = [1, 0] if _hurt(run) >= 4 else [1]
		"shapeshifter", "wanderer":
			wanted = [0]
		"herbalist":
			wanted = [0, 1]
		"collector":
			wanted = [0]
		"library":
			wanted = [0, 1] if run.hearts >= 7 and run.shapes.size() < 4 else [1]
		"trial":
			wanted = [0] if run.hearts >= 6 else []
	for choice in wanted:
		if run.event_choice_open(id, choice):
			return choice
	return RunState.EVENTS[id]["choices"].size() - 1

# ---------------------------------------------------------------------------
# The report
# ---------------------------------------------------------------------------

func _report() -> void:
	print("Runs from seed %d, elites: %s, unlocks: %s. (Ranges are 95%% likely to hold the true rate.)" % [
		first_seed, elites, unlocks])
	for at in range(lineups.size()):
		var lineup: Dictionary = lineups[at]
		var all := records.filter(func(r): return r["lineup"] == at)
		var played := all.filter(func(r): return r["stuck"] == "")
		print("\n== %s player, %s, %s ==" % [String(lineup["player"]).capitalize(),
			RunState.CHARACTERS[lineup["character"]]["name"], RunState.TIERS[lineup["tier"]]["name"]])
		if log_runs:
			for r in all:
				print("  seed %d: %s, round %d, %d hearts, score %d, %d fights%s%s" % [
					r["seed"], "won" if r["won"] else "lost", r["round"], r["hearts"], r["score"], r["fights"].size(),
					", %d won past the boss" % r["past"] if endless and r["won"] else "",
					"" if r["stuck"] == "" else ", DROPPED"])
		for r in all:
			if r["stuck"] != "":
				print("  Dropped seed %d: %s" % [r["seed"], r["stuck"]])
		if played.is_empty():
			continue
		var wins := played.filter(func(r): return r["won"])
		print("  Runs won         %s" % _rate(wins.size(), played.size()))
		print("  Reached the boss %s" % _rate(
			played.filter(func(r): return r["round"] == RunState.ROUNDS.size()).size(), played.size()))
		print("  Average score %d%s" % [_average(played, "score"),
			", hearts left after a win %.1f" % _average(wins, "hearts") if not wins.is_empty() else ""])
		if endless and not wins.is_empty():
			_report_endless(wins)
		_report_fights(played)
	print("\n%d runs in %d seconds." % [records.size(), (Time.get_ticks_msec() - started) / 1000])

# How far the runs that were won got past the boss. The other tables are only
# about the fights up to it.
func _report_endless(wins: Array) -> void:
	var past: Array = wins.map(func(r): return r["past"])
	past.sort()
	print("  Fights won past the boss: %.1f on average, half the runs between %d and %d, middle %d, most %d%s" % [
		_average(wins, "past"), past[past.size() / 4], past[past.size() * 3 / 4], past[past.size() / 2], past[-1],
		" (%d stopped there)" % past.count(ENOUGH_PAST) if past[-1] == ENOUGH_PAST else ""])
	var fights: Array = []
	for r in wins:
		for i in range(r["fights"].size()):
			var fight: Dictionary = r["fights"][i].duplicate()
			fight["ended"] = i == r["fights"].size() - 1 and r["past"] < ENOUGH_PAST
			if fight["stretch"] > 0 and not fight["elite"]:
				fights.append(fight)
	var in_order: Array = range(ENOUGH_PAST).map(func(n): return str(n))
	_table("Past the boss", fights.filter(func(f): return f["rule"] == ""), func(f): return "Stretch %d" % f["stretch"],
		in_order.map(func(n): return "Stretch " + n))
	_table("Its boss", fights.filter(func(f): return f["rule"] != ""), func(f): return "Stretch %d" % f["stretch"],
		in_order.map(func(n): return "Stretch " + n))

func _report_fights(played: Array) -> void:
	var fights: Array = []
	for r in played:
		for i in range(r["fights"].size()):
			var fight: Dictionary = r["fights"][i]
			fight["ended"] = not r["won"] and i == r["fights"].size() - 1
			if fight["stretch"] == 0:
				fights.append(fight)
	var ladder: Array = []
	for i in range(RunState.ROUNDS.size() - 1):
		for spec in [RunState.ROUNDS[i]] + RunState.OTHER_ROUNDS.get(i, []):
			ladder.append(spec["name"])
	_table("Round", fights.filter(func(f): return not f["elite"] and f["rule"] == ""), func(f): return f["name"], ladder)
	_table("Boss", fights.filter(func(f): return f["rule"] != ""),
		func(f): return String(f["name"]).trim_prefix("Boss: "))
	_table("Boss rule", fights.filter(func(f): return f["rule"] != ""),
		func(f): return RunState.BOSS_RULES[f["rule"]]["name"])
	_table("Rival", fights.filter(func(f): return f["rival"] != "" and not f["elite"]),
		func(f): return RunState.RIVALS[f["rival"]]["name"])
	_table("Elite", fights.filter(func(f): return f["elite"]), func(f): return String(f["name"]).trim_prefix("Elite: "), ladder)

# How the fights went, grouped by what `name_of` calls them: in `order`, or
# hardest first. Draws and defeats are replayed, so a run can count here more
# than once.
func _table(title: String, fights: Array, name_of: Callable, order: Array = []) -> void:
	if fights.is_empty():
		return
	var rows: Dictionary = {}
	for f in fights:
		var row: Dictionary = rows.get_or_add(name_of.call(f), {"won": 0, "lost": 0, "drawn": 0, "ended": 0, "played": 0})
		row["played"] += 1
		row[f["result"]] += 1
		row["ended"] += int(f["ended"])
	var names := rows.keys()
	if order.is_empty():
		names.sort_custom(func(a, b): return float(rows[a]["won"]) / rows[a]["played"] < float(rows[b]["won"]) / rows[b]["played"])
	else:
		names.sort_custom(func(a, b): return order.find(a) < order.find(b))
	print("\n  %-18s %-24s %5s %5s %10s" % [title, "Fights won", "Lost", "Drawn", "Ended runs"])
	for id in names:
		var row: Dictionary = rows[id]
		print("  %-18s %-24s %5d %5d %10d" % [id, _rate(row["won"], row["played"]), row["lost"], row["drawn"], row["ended"]])

# "31 of 50, 62% (48-74)": the rate, and its 95% Wilson interval.
func _rate(hits: int, total: int) -> String:
	var z := 1.96
	var p := float(hits) / total
	var middle := (p + z * z / (2 * total)) / (1 + z * z / total)
	var spread := z * sqrt(p * (1 - p) / total + z * z / (4.0 * total * total)) / (1 + z * z / total)
	return "%d of %d, %d%% (%d-%d)" % [hits, total, roundi(100 * p),
		roundi(100 * maxf(0.0, middle - spread)), roundi(100 * minf(1.0, middle + spread))]

func _average(from: Array, field: String) -> float:
	return from.reduce(func(sum, r): return sum + r[field], 0.0) / from.size()
