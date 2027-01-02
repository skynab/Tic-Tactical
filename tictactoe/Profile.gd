extends RefCounted
class_name Profile

# Progress that outlives a run: how you've done, what you've unlocked, the
# difficulty tiers open to you, and your best daily-run scores. Saved to a
# ConfigFile in user:// (the game's own data folder), loaded at startup, and
# updated when a run starts and when it ends.
#
# Pure bookkeeping apart from load/save: Main.gd owns one, hands its locks to
# each new RunState, and passes the finished run back to `record_run`.
#
# Where it's saved: DEFAULT_PATH, unless something has set the Engine meta
# value META_PATH (the test runner does, so tests never touch your real
# progress).

const DEFAULT_PATH := "user://profile.cfg"
const META_PATH := "tictactical_profile_path"
const SECTION := "profile"

# Milestones: things a run can do that unlock something for every run after.
# What they unlock starts out locked: relics and shapes stay out of reward
# offers, shops and events, and characters can't be picked. See `_met`.
const MILESTONES := [
	{"id": "lucky_charm", "kind": "relic", "label": "Relic: Lucky Charm", "goal": "Finish a run.", "check": "finished"},
	{"id": "ring", "kind": "shape", "label": "Shape: Ring", "goal": "Take 3 new shapes in one run.", "check": "shapes3"},
	{"id": "x_cross", "kind": "shape", "label": "Shape: X cross", "goal": "Beat an elite.", "check": "elite"},
	{"id": "first_strike", "kind": "relic", "label": "Relic: First Strike", "goal": "Hold 10 coins at once.", "check": "coins10"},
	{"id": "architect", "kind": "character", "label": "Character: The Architect", "goal": "Reach the boss.", "check": "boss"},
	{"id": "gambler", "kind": "character", "label": "Character: The Gambler", "goal": "Win a run.", "check": "won"},
	{"id": "archer", "kind": "character", "label": "Character: The Archer", "goal": "Beat 2 elites in one run.", "check": "elites2"},
	{"id": "tinker", "kind": "character", "label": "Character: The Tinker", "goal": "Finish a run holding 4 relics.", "check": "relics4"},
	{"id": "star_map", "kind": "relic", "label": "Relic: Star Map", "goal": "Finish a daily run.", "check": "daily"},
	{"id": "trophy", "kind": "relic", "label": "Relic: Trophy", "goal": "Win a run after beating an elite.", "check": "won_elite"},
	{"id": "bedroll", "kind": "relic", "label": "Relic: Bedroll", "goal": "Win a run on Tier 1 or higher.", "check": "won_tier"},
	{"id": "stubborn", "kind": "relic", "label": "Relic: Stubborn Streak", "goal": "Win a run with 3 hearts or fewer left.", "check": "won_close"},
	{"id": "exile", "kind": "character", "label": "Character: The Exile", "goal": "Win a run while cursed.", "check": "won_cursed"},
]

# The colors X and O can come in (Cell.PALETTES has them), and how many
# achievements each takes.
const MARKS := {
	"classic": {"name": "Classic", "needs": 0},
	"meadow": {"name": "Meadow", "needs": 3},
	"reef": {"name": "Reef", "needs": 7},
	"royal": {"name": "Royal", "needs": 12},
	"moonlight": {"name": "Moonlight", "needs": 17},
}

# The Settings screen's choices. Each is what's saved -> [its name, its value].
# How fast BoardFX plays; 0 leaves the movement out.
const ANIMATIONS := {"slow": ["Slow", 0.6], "normal": ["Normal", 1.0], "fast": ["Fast", 2.0], "off": ["Off", 0.0]}
# How long the computer waits before it moves, in seconds.
const PAUSES := {"short": ["Short", 0.15], "normal": ["Normal", 0.45], "long": ["Long", 1.2]}

const HISTORY_MAX := 50

var path: String = DEFAULT_PATH
var runs_started: int = 0
var runs_finished: int = 0
var runs_won: int = 0
var best_round: int = 0
var best_score: int = 0
# The most fights won past the boss in one run.
var best_endless: int = 0
# Runs won in a row: now, and the most so far.
var win_streak: int = 0
var best_streak: int = 0
# The last HISTORY_MAX finished runs, newest first, each as `_summary` gives it.
var history: Array = []
# Milestone ids reached.
var unlocks: Array = []
# The highest difficulty tier you can pick (see RunState.TIERS). Winning a
# run at your top tier opens the next.
var tier_unlocked: int = 0
# Daily runs: "YYYY-MM-DD" -> best score that day.
var daily: Dictionary = {}
# Achievements earned: id -> the day you got it (see Achievements).
var achievements: Dictionary = {}
# The characters you've won a run as.
var won_as: Array = []
# The puzzles you've solved, by name (see Puzzles).
var puzzles: Array = []
# The days you've solved the daily puzzle: "YYYY-MM-DD" -> true.
var daily_puzzles: Dictionary = {}
# Whether to show a run's info on the board screen: "show", "hide", or "" to
# show it wherever there's room.
var run_info: String = ""
# One of Lang.LANGUAGES, or "" to go by the device.
var language: String = ""
# Whether the sound effects are on, as `music` is for the music, and whether the
# speaker button has silenced both.
var sound: bool = true
var muted: bool = false
# The Settings screen's choices (ANIMATIONS and PAUSES).
var volume: float = 1.0
var music: bool = true
var music_volume: float = 0.7
var vibration: bool = true
var animations: String = "normal"
var ai_pause: String = "normal"
var high_contrast: bool = false
# One of MARKS. High contrast goes over it.
var marks: String = "classic"
# Whether holding a finger on the board enlarges it (see HoldZoom).
var hold_zoom: bool = true
# Whether the board has the room the score and such would take (the size button).
var big_board: bool = false
# The free-play game last started from the New Game dialog, in the shape
# Main._capture_settings gives; {} if there hasn't been one.
var free_play: Dictionary = {}
# True once the tutorial has been offered, whatever the answer was.
var tutorial_seen: bool = false

# The profile file this session should use.
static func session_path() -> String:
	if Engine.has_meta(META_PATH):
		return String(Engine.get_meta(META_PATH))
	return DEFAULT_PATH

# The saved profile at `file` (the session's when blank), or a fresh one if
# there's nothing saved yet or the file can't be read.
static func open(file: String = "") -> Profile:
	var profile := Profile.new()
	profile.path = file if file != "" else session_path()
	var cfg := ConfigFile.new()
	if cfg.load(profile.path) != OK:
		return profile
	profile.runs_started = int(cfg.get_value(SECTION, "runs_started", 0))
	profile.runs_finished = int(cfg.get_value(SECTION, "runs_finished", 0))
	profile.runs_won = int(cfg.get_value(SECTION, "runs_won", 0))
	profile.best_round = int(cfg.get_value(SECTION, "best_round", 0))
	profile.best_score = int(cfg.get_value(SECTION, "best_score", 0))
	profile.best_endless = int(cfg.get_value(SECTION, "best_endless", 0))
	profile.win_streak = int(cfg.get_value(SECTION, "win_streak", 0))
	profile.best_streak = int(cfg.get_value(SECTION, "best_streak", 0))
	var saved_history: Variant = cfg.get_value(SECTION, "history", [])
	for raw in saved_history if saved_history is Array else []:
		if raw is Dictionary and profile.history.size() < HISTORY_MAX:
			profile.history.append(_clean_summary(raw))
	var saved_unlocks: Variant = cfg.get_value(SECTION, "unlocks", [])
	profile.unlocks = (saved_unlocks as Array).duplicate() if saved_unlocks is Array else []
	profile.tier_unlocked = clampi(int(cfg.get_value(SECTION, "tier_unlocked", 0)), 0, RunState.TIERS.size() - 1)
	var saved_daily: Variant = cfg.get_value(SECTION, "daily", {})
	profile.daily = (saved_daily as Dictionary).duplicate() if saved_daily is Dictionary else {}
	var saved_badges: Variant = cfg.get_value(SECTION, "achievements", {})
	profile.achievements = (saved_badges as Dictionary).duplicate() if saved_badges is Dictionary else {}
	var saved_wins: Variant = cfg.get_value(SECTION, "won_as", [])
	profile.won_as = (saved_wins as Array).filter(func(id): return RunState.CHARACTERS.has(id)) if saved_wins is Array else []
	for entry in profile.history:
		profile._note_character(entry)
	var saved_puzzles: Variant = cfg.get_value(SECTION, "puzzles", [])
	profile.puzzles = (saved_puzzles as Array).duplicate() if saved_puzzles is Array else []
	var saved_days: Variant = cfg.get_value(SECTION, "daily_puzzles", {})
	profile.daily_puzzles = (saved_days as Dictionary).duplicate() if saved_days is Dictionary else {}
	profile._catch_up()
	profile.run_info = String(cfg.get_value(SECTION, "run_info", ""))
	profile.language = String(cfg.get_value(SECTION, "language", ""))
	if not Lang.LANGUAGES.has(profile.language):
		profile.language = ""
	profile.sound = bool(cfg.get_value(SECTION, "sound", true))
	if cfg.has_section_key(SECTION, "muted"):
		profile.muted = bool(cfg.get_value(SECTION, "muted"))
	elif not profile.sound:
		# From when "sound" was the speaker, which silenced the music too.
		profile.muted = true
		profile.sound = true
	profile.volume = clampf(float(cfg.get_value(SECTION, "volume", 1.0)), 0.0, 1.0)
	profile.music = bool(cfg.get_value(SECTION, "music", true))
	profile.music_volume = clampf(float(cfg.get_value(SECTION, "music_volume", 0.7)), 0.0, 1.0)
	profile.vibration = bool(cfg.get_value(SECTION, "vibration", true))
	profile.animations = String(cfg.get_value(SECTION, "animations", "normal"))
	if not ANIMATIONS.has(profile.animations):
		profile.animations = "normal"
	profile.ai_pause = String(cfg.get_value(SECTION, "ai_pause", "normal"))
	if not PAUSES.has(profile.ai_pause):
		profile.ai_pause = "normal"
	profile.high_contrast = bool(cfg.get_value(SECTION, "high_contrast", false))
	profile.marks = String(cfg.get_value(SECTION, "marks", "classic"))
	if not profile.has_marks(profile.marks):
		profile.marks = "classic"
	profile.hold_zoom = bool(cfg.get_value(SECTION, "hold_zoom", true))
	profile.big_board = bool(cfg.get_value(SECTION, "big_board", false))
	profile.tutorial_seen = bool(cfg.get_value(SECTION, "tutorial_seen", false))
	var saved_game: Variant = cfg.get_value(SECTION, "free_play", {})
	profile.free_play = (saved_game as Dictionary).duplicate(true) if saved_game is Dictionary else {}
	return profile

func save() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "runs_started", runs_started)
	cfg.set_value(SECTION, "runs_finished", runs_finished)
	cfg.set_value(SECTION, "runs_won", runs_won)
	cfg.set_value(SECTION, "best_round", best_round)
	cfg.set_value(SECTION, "best_score", best_score)
	cfg.set_value(SECTION, "best_endless", best_endless)
	cfg.set_value(SECTION, "win_streak", win_streak)
	cfg.set_value(SECTION, "best_streak", best_streak)
	cfg.set_value(SECTION, "history", history)
	cfg.set_value(SECTION, "unlocks", unlocks)
	cfg.set_value(SECTION, "tier_unlocked", tier_unlocked)
	cfg.set_value(SECTION, "daily", daily)
	cfg.set_value(SECTION, "achievements", achievements)
	cfg.set_value(SECTION, "won_as", won_as)
	cfg.set_value(SECTION, "puzzles", puzzles)
	cfg.set_value(SECTION, "daily_puzzles", daily_puzzles)
	cfg.set_value(SECTION, "run_info", run_info)
	cfg.set_value(SECTION, "language", language)
	cfg.set_value(SECTION, "sound", sound)
	cfg.set_value(SECTION, "muted", muted)
	cfg.set_value(SECTION, "volume", volume)
	cfg.set_value(SECTION, "music", music)
	cfg.set_value(SECTION, "music_volume", music_volume)
	cfg.set_value(SECTION, "vibration", vibration)
	cfg.set_value(SECTION, "animations", animations)
	cfg.set_value(SECTION, "ai_pause", ai_pause)
	cfg.set_value(SECTION, "high_contrast", high_contrast)
	cfg.set_value(SECTION, "marks", marks)
	cfg.set_value(SECTION, "hold_zoom", hold_zoom)
	cfg.set_value(SECTION, "big_board", big_board)
	cfg.set_value(SECTION, "free_play", free_play)
	cfg.set_value(SECTION, "tutorial_seen", tutorial_seen)
	return cfg.save(path)

# ---------------------------------------------------------------------------
# The run in progress
# ---------------------------------------------------------------------------
#
# Kept in a file of its own beside the profile, written after every move, so
# closing the game doesn't lose the run. Raise RUN_VERSION when a change to the
# game means an older save can't be played on; it's then ignored.

const RUN_VERSION := 1

func run_path() -> String:
	return path.get_basename() + "_run.dat"

func has_saved_run() -> bool:
	return not saved_run().is_empty()

func save_run(data: Dictionary) -> void:
	var file := FileAccess.open(run_path(), FileAccess.WRITE)
	if file != null:
		file.store_var({"version": RUN_VERSION, "run": data})
		file.close()

# What `save_run` was last given, or {} if there's nothing that can be used.
func saved_run() -> Dictionary:
	if not FileAccess.file_exists(run_path()):
		return {}
	var file := FileAccess.open(run_path(), FileAccess.READ)
	# It starts with the length of what follows; if that's off, it was cut short.
	if file == null or file.get_length() < 8 or file.get_32() != file.get_length() - 4:
		return {}
	file.seek(0)
	var data: Variant = file.get_var()
	if not data is Dictionary or data.get("version") != RUN_VERSION or not data.get("run") is Dictionary:
		return {}
	return data["run"]

func clear_run() -> void:
	if FileAccess.file_exists(run_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(run_path()))

# ---------------------------------------------------------------------------
# What's open
# ---------------------------------------------------------------------------

# Relic and shape ids still locked, for RunState's "locked" option.
func locked_ids() -> Array:
	var out: Array = []
	for m in MILESTONES:
		if String(m["kind"]) in ["relic", "shape"] and not unlocks.has(m["id"]):
			out.append(String(m["id"]))
	return out

# Character ids you can pick: the Novice always, the rest once unlocked.
func characters() -> Array:
	var out: Array = []
	for id in RunState.CHARACTERS:
		if id == "novice" or unlocks.has(id):
			out.append(id)
	return out

# Milestones not reached yet, for the Start Run screen.
func pending_milestones() -> Array:
	var out: Array = []
	for m in MILESTONES:
		if not unlocks.has(m["id"]):
			out.append(m)
	return out

# Whether you've the achievements for mark colors `id`.
func has_marks(id: String) -> bool:
	return MARKS.has(id) and achievements.size() >= int(MARKS[id]["needs"])

func daily_best(date_key: String) -> int:
	return int(daily.get(date_key, -1))

# How many days in a row you've finished the daily run, up to `today`. Today's
# still to be played doesn't break it.
func daily_streak(today: String) -> int:
	return _streak(daily, today)

# The same for the daily puzzle.
func puzzle_streak(today: String) -> int:
	return _streak(daily_puzzles, today)

static func _streak(done: Dictionary, today: String) -> int:
	var day := today if done.has(today) else day_before(today)
	var days := 0
	while done.has(day):
		days += 1
		day = day_before(day)
	return days

func best_daily_streak() -> int:
	var best := 0
	for day in daily:
		best = maxi(best, daily_streak(day))
	return best

static func day_before(date_key: String) -> String:
	return Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(date_key + "T12:00:00") - 86400)

# ---------------------------------------------------------------------------
# Recording
# ---------------------------------------------------------------------------

func record_start() -> void:
	runs_started += 1

# Count a finished run (won or lost; an abandoned run isn't finished) and
# check its milestones. Returns what changed, for the result screen:
#   "score"      — the run's score (RunState.score)
#   "unlocked"   — the MILESTONES entries newly reached
#   "tier_up"    — the tier newly opened, or -1
#   "daily_best" — true when this beat the day's best (daily runs only)
func record_run(run: RunState) -> Dictionary:
	runs_finished += 1
	var won := run.is_won()
	win_streak = win_streak + 1 if won else 0
	best_streak = maxi(best_streak, win_streak)
	history.push_front(_summary(run))
	history.resize(mini(history.size(), HISTORY_MAX))
	_note_character(history[0])
	if won:
		runs_won += 1
	best_round = maxi(best_round, run.furthest_round())
	var score := run.score()
	best_score = maxi(best_score, score)
	var unlocked: Array = []
	for m in MILESTONES:
		if not unlocks.has(m["id"]) and _met(String(m["check"]), run):
			unlocks.append(String(m["id"]))
			unlocked.append(m)
	var tier_up := -1
	if won and run.tier >= tier_unlocked and tier_unlocked < RunState.TIERS.size() - 1:
		# (A saved run can outrank a profile that has been reset since.)
		tier_unlocked = mini(run.tier + 1, RunState.TIERS.size() - 1)
		tier_up = tier_unlocked
	var day_best := false
	if run.daily_key != "" and score > daily_best(run.daily_key):
		daily[run.daily_key] = score
		day_best = true
	return {"score": score, "unlocked": unlocked, "tier_up": tier_up, "daily_best": day_best}

# Note how far past the boss a won run got, once it has ended. `record_run`
# counted it when the boss fell, so this only adds to that. True for a new best.
func record_endless(run: RunState) -> bool:
	var wins := run.endless_wins()
	if not history.is_empty() and history[0]["won"] and history[0]["seed"] == run.run_seed:
		history[0]["endless"] = wins
	var best := wins > best_endless
	best_endless = maxi(best_endless, wins)
	return best

# Reach the milestones that runs in the history would have, for someone who
# played them before there were any for it. (It doesn't say who beat an elite.)
func _catch_up() -> void:
	for entry in history:
		var done: Array = ["daily"] if entry["daily"] else []
		if entry["won"]:
			if entry["tier"] >= 1:
				done.append("won_tier")
			if entry["hearts"] <= 3:
				done.append("won_close")
			if not entry["curses"].is_empty():
				done.append("won_cursed")
		for m in MILESTONES:
			if done.has(m["check"]) and not unlocks.has(m["id"]):
				unlocks.append(String(m["id"]))

func _note_character(entry: Dictionary) -> void:
	if entry["won"] and not won_as.has(entry["character"]):
		won_as.append(entry["character"])

# What the history keeps of a finished run.
static func _summary(run: RunState) -> Dictionary:
	return {
		"date": run.daily_key if run.daily_key != "" else RunState.today_key(),
		"daily": run.daily_key != "",
		"won": run.is_won(),
		"round": run.furthest_round(),
		"round_name": String(run.current_round()["name"]),
		"score": run.score(),
		# Fights won past the boss: see `record_endless`.
		"endless": 0,
		"hearts": maxi(0, run.hearts),
		"unhurt": run.hearts >= run.max_hearts,
		"character": run.character,
		"tier": run.tier,
		"seed": run.run_seed,
		"shapes": run.shapes.duplicate(),
		"relics": run.relics.duplicate(),
		"curses": run.curses.duplicate(),
	}

# A saved summary with anything missing, or no longer in the game, made good.
static func _clean_summary(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for field in ["date", "round_name", "character"]:
		out[field] = str(raw.get(field, "?"))
	if not RunState.CHARACTERS.has(out["character"]):
		out["character"] = "novice"
	for field in ["round", "score", "endless", "hearts", "tier", "seed"]:
		var n: Variant = raw.get(field)
		out[field] = int(n) if n is int or n is float else 0
	out["tier"] = clampi(out["tier"], 0, RunState.TIERS.size() - 1)
	for field in ["daily", "won", "unhurt"]:
		out[field] = raw.get(field) is bool and raw[field]
	var kinds: Variant = raw.get("shapes")
	out["shapes"] = {}
	for kind in kinds if kinds is Dictionary else {}:
		if GameLogic.KIND_NAMES.has(kind):
			out["shapes"][kind] = int(kinds[kind]) if kinds[kind] is int else 0
	for field in ["relics", "curses"]:
		var known: Dictionary = RunState.RELICS if field == "relics" else RunState.CURSES
		var ids: Variant = raw.get(field)
		out[field] = ids.filter(func(id): return known.has(id)) if ids is Array else []
	return out

# Whether `run` reached milestone check `check`.
static func _met(check: String, run: RunState) -> bool:
	match check:
		"finished":
			return true
		"shapes3":
			return run.shapes_taken >= 3
		"elite":
			return run.elites_beaten >= 1
		"coins10":
			return run.max_coins >= 10
		"boss":
			return run.furthest_round() >= run.round_count()
		"won":
			return run.is_won()
		"elites2":
			return run.elites_beaten >= 2
		"relics4":
			return run.relics.size() >= 4
		"daily":
			return run.daily_key != ""
		"won_elite":
			return run.is_won() and run.elites_beaten >= 1
		"won_tier":
			return run.is_won() and run.tier >= 1
		"won_close":
			return run.is_won() and run.hearts <= 3
		"won_cursed":
			return run.is_won() and not run.curses.is_empty()
	return false
