extends RefCounted

# Unit tests for Profile.gd: saved progress between runs. Each test uses its
# own throwaway file in user:// and removes it afterwards.

var failures: Array = []
const FILE := "user://test_profile_unit.cfg"

func run_all() -> Array:
	failures = []
	test_tests_use_a_throwaway_profile()
	test_a_fresh_profile()
	test_save_and_load()
	test_missing_or_bad_file_is_fresh()
	test_finishing_a_run_unlocks_lucky_charm()
	test_each_milestone()
	test_tiers_climb_one_at_a_time()
	test_a_top_tier_win_on_a_fresh_profile()
	test_harder_milestones()
	test_history_catches_up()
	test_mark_colors()
	test_puzzle_streaks()
	test_daily_bests()
	test_daily_streaks()
	test_achievements()
	test_run_history()
	test_bad_history_is_made_good()
	test_endless_best()
	_remove(FILE)
	return failures

# The runner points the session at a test file, so the scene tests (which
# finish runs and save) never write to the player's real profile.
func test_tests_use_a_throwaway_profile() -> void:
	_expect_true(Profile.session_path() != Profile.DEFAULT_PATH,
		"tests must not save to the real profile (session path is %s)" % Profile.session_path())

func test_a_fresh_profile() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	_expect_eq(p.runs_started, 0, "no runs yet")
	_expect_eq(p.characters(), ["novice"], "only the Novice to start with")
	_expect_eq(p.tier_unlocked, 0, "only the standard tier to start with")
	var locked := p.locked_ids()
	locked.sort()
	_expect_eq(locked, ["bedroll", "first_strike", "lucky_charm", "ring", "star_map", "stubborn", "trophy", "x_cross"], "six relics and two shapes start locked")
	_expect_eq(p.pending_milestones().size(), Profile.MILESTONES.size(), "every milestone still to reach")

func test_save_and_load() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	p.runs_started = 3
	p.runs_won = 1
	p.unlocks = ["architect", "ring"]
	p.tier_unlocked = 2
	p.daily = {"2026-12-25": 640}
	p.tutorial_seen = true
	_expect_eq(p.save(), OK, "saving should work")
	var back := Profile.open(FILE)
	_expect_eq(back.runs_started, 3, "runs started come back")
	_expect_eq(back.runs_won, 1, "wins come back")
	_expect_true(back.tutorial_seen, "the tutorial isn't offered twice")
	_expect_eq(back.unlocks, ["architect", "ring"], "unlocks come back")
	_expect_eq(back.tier_unlocked, 2, "the tier comes back")
	_expect_eq(back.daily_best("2026-12-25"), 640, "daily bests come back")
	_expect_true(back.characters().has("architect"), "an unlocked character can be picked")
	_expect_false(back.locked_ids().has("ring"), "an unlocked shape isn't locked")

func test_missing_or_bad_file_is_fresh() -> void:
	_remove(FILE)
	_expect_eq(Profile.open(FILE).runs_started, 0, "a missing file is a fresh profile")
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string("this is not a config file [[[")
	f.close()
	_expect_eq(Profile.open(FILE).runs_started, 0, "an unreadable file is a fresh profile")
	_remove(FILE)

func _finished_run(won: bool) -> RunState:
	var run := RunState.new(1)
	if won:
		for i in range(run.round_count()):
			run.record_result(RunState.PLAYER)
			run.skip_offers()
	else:
		while not run.is_over():
			run.record_result(RunState.COMPUTER, 9)
	return run

func test_finishing_a_run_unlocks_lucky_charm() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	var record := p.record_run(_finished_run(false))
	_expect_eq(p.runs_finished, 1, "a finished run is counted")
	_expect_eq(p.runs_won, 0, "a lost one isn't a win")
	var ids: Array = []
	for m in record["unlocked"]:
		ids.append(m["id"])
	_expect_eq(ids, ["lucky_charm"], "finishing any run unlocks the Lucky Charm")
	_expect_false(p.locked_ids().has("lucky_charm"), "and it's no longer locked")
	_expect_eq(int(record["score"]), p.best_score, "the score is the best so far")

func test_each_milestone() -> void:
	var run := RunState.new(1)
	run.shapes_taken = 3
	run.elites_beaten = 1
	run.max_coins = 15
	run.round_index = run.round_count() - 1   # at the boss
	run.hearts = 0                            # and lost there
	_expect_true(Profile._met("shapes3", run), "3 shapes taken")
	_expect_true(Profile._met("elite", run), "an elite beaten")
	_expect_true(Profile._met("coins10", run), "10 coins held")
	_expect_true(Profile._met("boss", run), "the boss reached")
	_expect_false(Profile._met("won", run), "not won")
	var p := Profile.open(FILE)
	p.unlocks = []
	p.record_run(run)
	for id in ["lucky_charm", "ring", "x_cross", "first_strike", "architect"]:
		_expect_true(p.unlocks.has(id), "%s should unlock" % id)
	_expect_false(p.unlocks.has("gambler"), "the Gambler needs a win")
	_expect_false(p.unlocks.has("archer") or p.unlocks.has("tinker"), "nor these yet")
	run.elites_beaten = 2
	run.relics = ["quiver", "purse", "anchor", "compass"]
	p.record_run(run)
	_expect_true(p.unlocks.has("archer"), "2 elites unlock the Archer")
	_expect_true(p.unlocks.has("tinker"), "4 relics unlock the Tinker")
	p.record_run(_finished_run(true))
	_expect_true(p.unlocks.has("gambler"), "a win unlocks the Gambler")

func test_a_top_tier_win_on_a_fresh_profile() -> void:
	var profile := Profile.new()
	var run := RunState.new(1, {"tier": RunState.TIERS.size() - 1})
	run.round_index = run.round_count()
	var record := profile.record_run(run)
	_expect_eq(int(record["tier_up"]), RunState.TIERS.size() - 1, "there's no tier past the top one to open")

func test_tiers_climb_one_at_a_time() -> void:
	var p := Profile.new()
	p.record_run(_finished_run(true))
	_expect_eq(p.tier_unlocked, 1, "a standard win opens tier 1")
	p.record_run(_finished_run(true))
	_expect_eq(p.tier_unlocked, 1, "winning below your top tier opens nothing")
	var at_one := RunState.new(1, {"tier": 1})
	for i in range(at_one.round_count()):
		at_one.record_result(RunState.PLAYER)
		at_one.skip_offers()
	var record := p.record_run(at_one)
	_expect_eq(p.tier_unlocked, 2, "a tier 1 win opens tier 2")
	_expect_eq(int(record["tier_up"]), 2, "and says so")
	p.tier_unlocked = RunState.TIERS.size() - 1
	var top := RunState.new(1, {"tier": p.tier_unlocked})
	for i in range(top.round_count()):
		top.record_result(RunState.PLAYER)
		top.skip_offers()
	p.record_run(top)
	_expect_eq(p.tier_unlocked, RunState.TIERS.size() - 1, "there's nothing past the top tier")

func test_harder_milestones() -> void:
	var run := RunState.new(1, {"tier": 1, "daily": "2027-01-01"})
	run.elites_beaten = 1
	run.hearts = 3
	run.curses = ["crooked"]
	for check in ["won_elite", "won_tier", "won_close", "won_cursed"]:
		_expect_false(Profile._met(check, run), "%s takes a win" % check)
	_expect_true(Profile._met("daily", run), "a daily run counts either way")
	run.round_index = run.round_count()
	for check in ["won_elite", "won_tier", "won_close", "won_cursed"]:
		_expect_true(Profile._met(check, run), "%s is met" % check)
	run = _finished_run(true)
	run.elites_beaten = 0
	for check in ["daily", "won_elite", "won_tier", "won_close", "won_cursed"]:
		_expect_false(Profile._met(check, run), "%s isn't met by an ordinary win" % check)
	for m in Profile.MILESTONES:
		var table: Dictionary = {"relic": RunState.RELICS, "character": RunState.CHARACTERS}.get(m["kind"], GameLogic.KIND_NAMES)
		_expect_true(table.has(m["id"]), "%s should unlock something" % m["id"])

# Someone who won while cursed before it unlocked anything has it unlocked.
func test_history_catches_up() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	var run := _finished_run(true)
	run.curses = ["crooked"]
	p.record_run(run)
	p.unlocks = ["lucky_charm"]
	p.save()
	var back := Profile.open(FILE)
	_expect_true(back.unlocks.has("exile"), "a cursed win in the history unlocks the Exile")
	_expect_false(back.unlocks.has("star_map") or back.unlocks.has("bedroll"), "and nothing it didn't do")
	_expect_eq(Profile.open(FILE).unlocks.count("exile"), 1, "once")

func test_mark_colors() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	_expect_true(p.has_marks("classic") and not p.has_marks("meadow"), "the usual colors to start with")
	var most := 0
	for id in Profile.MARKS:
		most = maxi(most, Profile.MARKS[id]["needs"])
		_expect_true(load("res://Cell.gd").PALETTES.has(id), "%s needs its colors" % id)
	_expect_true(most <= Achievements.LIST.size(), "there are enough achievements for them all")
	p.marks = "meadow"
	p.save()
	_expect_eq(Profile.open(FILE).marks, "classic", "colors you haven't earned aren't kept")
	for id in Achievements.LIST.keys().slice(0, Profile.MARKS["meadow"]["needs"]):
		p.achievements[id] = "2027-01-01"
	p.save()
	_expect_eq(Profile.open(FILE).marks, "meadow", "ones you have are")

func test_puzzle_streaks() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	for day in ["2026-12-30", "2026-12-31", "2027-01-01"]:
		p.daily_puzzles[day] = true
	p.save()
	p = Profile.open(FILE)
	_expect_eq([p.puzzle_streak("2027-01-01"), p.puzzle_streak("2027-01-02"), p.puzzle_streak("2027-01-03")], [3, 3, 0], "daily puzzles in a row")
	_expect_eq(p.daily_streak("2027-01-01"), 0, "which aren't daily runs")

func test_daily_bests() -> void:
	var p := Profile.new()
	var day := "2026-12-25"
	var run := RunState.new(RunState.daily_seed(day), {"daily": day})
	run.coins = 40
	run.hearts = 0
	_expect_true(bool(p.record_run(run)["daily_best"]), "the first daily score is the day's best")
	var worse := RunState.new(RunState.daily_seed(day), {"daily": day})
	worse.coins = 0
	worse.hearts = 0
	_expect_false(bool(p.record_run(worse)["daily_best"]), "a lower score isn't")
	_expect_eq(p.daily_best(day), run.score(), "the best is kept")
	_expect_eq(p.daily_best("2026-12-26"), -1, "another day has none")

func test_daily_streaks() -> void:
	_expect_eq(Profile.day_before("2027-01-01"), "2026-12-31", "days go back over a new year")
	_expect_eq(Profile.day_before("2028-03-01"), "2028-02-29", "and a leap day")
	var p := Profile.new()
	_expect_eq([p.daily_streak("2027-01-02"), p.best_daily_streak()], [0, 0], "no dailies, no streak")
	for day in ["2026-12-20", "2026-12-21", "2026-12-22", "2026-12-31", "2027-01-01"]:
		p.daily[day] = 100
	_expect_eq(p.daily_streak("2027-01-01"), 2, "days in a row, today's done")
	_expect_eq(p.daily_streak("2027-01-02"), 2, "today's still to come")
	_expect_eq(p.daily_streak("2027-01-03"), 0, "a day missed ends it")
	_expect_eq(p.best_daily_streak(), 3, "the best is remembered")
	_expect_true("\n".join(HistoryDialog.stats_lines(_played(p))).contains("Best streak 3"), "and shown")
	var run := RunState.new(1, {"daily": "2027-01-01"})
	run.round_index = 2
	run.hearts = 0
	var text := HistoryDialog.share_text(Profile._summary(run), 2)
	_expect_true(text.contains("🟩🟩🟥⬜⬜") and text.contains("%d points" % run.score()) and text.contains("2 days in a row"), "a lost daily to share: %s" % text)
	_expect_true(text.ends_with(SessionLink.PAGE_URL), "with where to play")
	run.round_index = run.round_count()
	run.hearts = 4
	text = HistoryDialog.share_text(Profile._summary(run), 1)
	_expect_true(text.contains("🟩🟩🟩🟩🟩\u0020") or text.contains("🟩🟩🟩🟩🟩 "), "a won one: %s" % text)
	_expect_true(text.contains("♥ 4") and not text.contains("in a row"), "with the hearts left, and no streak of one")

func _played(p: Profile) -> Profile:
	p.runs_finished = 1
	return p

func test_achievements() -> void:
	for id in Achievements.LIST:
		_expect_true(RunIcon.has(Achievements.LIST[id]["icon"]), "%s needs a picture" % id)
	var p := Profile.new()
	var run := RunState.new(5, {"character": "archer", "tier": RunState.TIERS.size() - 1})
	run.round_index = run.round_count()
	run.curses = ["brittle"]
	p.record_run(run)
	var got := Achievements.for_run(p.history[0], p)
	for id in ["unhurt", "cursed", "simple", "top_tier", run.boss_icon()]:
		_expect_true(got.has(id), "a won run should earn %s: %s" % [id, got])
	_expect_false(got.has("full_cast") or got.has("three_wins"), "but not what takes several")
	_expect_eq(p.won_as, ["archer"], "who won is kept")
	p.record_run(run)
	p.record_run(run)
	_expect_true(Achievements.for_run(p.history[0], p).has("three_wins"), "three in a row")
	run.round_index = 1
	run.hearts = 0
	p.record_run(run)
	_expect_eq(Achievements.for_run(p.history[0], p), [], "a lost run earns nothing")
	var facts := {"by_arrow": true, "hard": true, "k": 5, "notakto": false, "run": false, "undone": false}
	_expect_eq(Achievements.for_win(facts), ["first_win", "arrow_win", "on_merit", "five"], "a win over the Hard computer")
	facts.merge({"undone": true, "by_arrow": false, "notakto": true, "k": 3}, true)
	_expect_eq(Achievements.for_win(facts), ["first_win", "notakto"], "Undo costs you On Merit")
	facts["run"] = true
	_expect_eq(Achievements.for_win(facts), ["first_win"], "free play's don't count in a run")
	var file := "user://test_badges.cfg"
	p.path = file
	p.achievements = {"triple": "2027-01-01"}
	p.puzzles = ["Nudge"]
	p.save()
	var back := Profile.open(file)
	_remove(file)
	_expect_eq([back.achievements, back.puzzles, back.won_as], [p.achievements, p.puzzles, ["archer"]], "they're saved")

func test_run_history() -> void:
	var file := "user://test_history.cfg"
	_remove(file)
	var p := Profile.new()
	p.path = file
	var won := RunState.new(77, {"character": "architect", "tier": 2})
	won.round_index = won.round_count()
	won.relics = ["quiver"]
	won.shapes["line"] = 2
	p.record_run(won)
	p.record_run(won)
	var lost := RunState.new(78, {"daily": "2026-12-25"})
	lost.round_index = 1
	lost.hearts = 0
	p.record_run(lost)
	p.save()
	var again := Profile.open(file)
	_remove(file)
	_expect_eq(again.history, p.history, "the history should survive a restart")
	_expect_eq([again.win_streak, again.best_streak], [0, 2], "and the streaks")
	_expect_eq(again.history.map(func(e): return e["seed"]), [78, 77, 77], "newest first")
	var head: Dictionary = again.history[0]
	_expect_eq([head["won"], head["daily"], head["date"], head["round_name"]], [false, true, "2026-12-25", "Open Ground"], "how it ended")
	var lines := HistoryDialog.run_lines(again.history[1])
	_expect_eq(lines[0], "Won", "a win says so")
	_expect_true(lines[1].contains("The Architect") and lines[1].contains("Tier 2"), "with who played: %s" % lines[1])
	_expect_true(lines[2].contains(" +2") and lines[2].contains("Quiver"), "and what they held: %s" % lines[2])
	_expect_true(HistoryDialog.stats_lines(again)[0].contains("3 runs finished · 2 won (67%)"), "the totals add up")
	for i in range(Profile.HISTORY_MAX + 5):
		p.record_run(lost)
	_expect_eq(p.history.size(), Profile.HISTORY_MAX, "only the latest are kept")
	_expect_true("\n".join(HistoryDialog.stats_lines(p)).contains("Most runs end at: Open Ground (50)"), "where runs end")

func test_bad_history_is_made_good() -> void:
	var file := "user://test_bad_history.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value(Profile.SECTION, "history", ["junk", {}, {"character": "nobody", "tier": 99, "shapes": {"blob": 1, "line": "x"},
		"relics": ["gone", "quiver"], "curses": 4, "won": "yes", "score": "lots"}])
	cfg.save(file)
	var p := Profile.open(file)
	_remove(file)
	_expect_eq(p.history.size(), 2, "what isn't a run is dropped")
	for entry in p.history:
		_expect_eq(HistoryDialog.run_lines(entry).size(), 4, "and the rest can be shown")
	_expect_eq(p.history[1]["relics"], ["quiver"], "without relics that no longer exist")

func test_endless_best() -> void:
	_remove(FILE)
	var p := Profile.open(FILE)
	for wins in [3, 1]:
		var run := _finished_run(true)
		var score := run.score()
		p.record_run(run)
		run.go_on()
		for n in range(wins):
			run.record_result(RunState.PLAYER)
		_expect_eq(p.record_endless(run), wins == 3, "%d is a best or isn't" % wins)
		_expect_eq([p.history[0]["endless"], p.history[0]["score"]], [wins, score], "the run's entry says how far it got")
	_expect_eq([p.runs_finished, p.runs_won, p.win_streak, p.best_endless], [2, 2, 2, 3], "each run counts once, as a win")
	_expect_eq(p.best_round, RunState.ROUNDS.size(), "the furthest round is still out of the ladder")
	p.record_run(_finished_run(false))
	var stray := _finished_run(true)
	stray.go_on()
	p.record_endless(stray)
	_expect_eq(p.history[0]["endless"], 0, "a lost run isn't taken for it")
	p.save()
	var back := Profile.open(FILE)
	_expect_eq([back.best_endless, back.history[1]["endless"]], [3, 1], "and it's all saved")

func _remove(file: String) -> void:
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func _expect_eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual != expected:
		failures.append("%s (expected %s, got %s)" % [msg, str(expected), str(actual)])

func _expect_true(value: bool, msg: String) -> void:
	if not value:
		failures.append("%s (expected true)" % msg)

func _expect_false(value: bool, msg: String) -> void:
	if value:
		failures.append("%s (expected false)" % msg)
