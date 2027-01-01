class_name Achievements
extends RefCounted

# The badges you can earn: what each asks for, and how to tell. Pure rules;
# the Profile keeps the ones you have, and AchievementsDialog shows them and
# announces new ones. Earning enough of them opens new mark colors
# (Profile.MARKS); what a run can unlock is in Profile.MILESTONES.

# id -> name, what to do, and its picture (a RunIcon id).
const LIST := {
	"first_win": {"name": "Off the Mark", "text": "Win a game against the computer.", "icon": "head_start"},
	"triple": {"name": "Three at Once", "text": "Score 3 shapes with a single move.", "icon": "star_seeker"},
	"arrow_win": {"name": "Push Comes to Shove", "text": "Beat the computer with an arrow press.", "icon": "momentum"},
	"on_merit": {"name": "On Merit", "text": "Beat the Hard computer in free play without using Undo.", "icon": "thick_skin"},
	"five": {"name": "Long Haul", "text": "Beat the computer at five in a row.", "icon": "quiver"},
	"notakto": {"name": "Last One Standing", "text": "Beat the Hard computer at Notakto.", "icon": "sudden_death"},
	"first_puzzle": {"name": "Puzzler", "text": "Solve a puzzle.", "icon": "rotate"},
	"all_puzzles": {"name": "Mastermind", "text": "Solve every puzzle.", "icon": "architect"},
	"grandmaster": {"name": "Checkmate", "text": "Beat the Grandmaster to win a run.", "icon": "grandmaster"},
	"warden": {"name": "Jailbreak", "text": "Beat the Warden to win a run.", "icon": "warden"},
	"frost_queen": {"name": "Thaw", "text": "Beat the Frost Queen to win a run.", "icon": "frost_queen"},
	"dragon": {"name": "Dragonslayer", "text": "Beat the Dragon to win a run.", "icon": "dragon"},
	"unhurt": {"name": "Not a Scratch", "text": "Win a run with all your hearts.", "icon": "heart"},
	"cursed": {"name": "Worth It", "text": "Win a run while cursed.", "icon": "crooked"},
	"simple": {"name": "Keep It Simple", "text": "Win a run knowing no more than 2 shapes.", "icon": "compass"},
	"three_wins": {"name": "Hat Trick", "text": "Win 3 runs in a row.", "icon": "lucky_charm"},
	"full_cast": {"name": "Full Cast", "text": "Win a run as every character.", "icon": "gambler"},
	"top_tier": {"name": "Top of the Ladder", "text": "Win a run on the hardest tier.", "icon": "phoenix"},
	"daily_3": {"name": "Regular", "text": "Finish the daily run 3 days in a row.", "icon": "fog"},
	"daily_7": {"name": "All Week Long", "text": "Finish the daily run 7 days in a row.", "icon": "wildfire"},
	"puzzle_week": {"name": "Daily Dose", "text": "Solve the daily puzzle 7 days in a row.", "icon": "nudge"},
}

# What a finished run earns. `entry` is the run as Profile.history keeps it,
# and already counted in `profile`.
static func for_run(entry: Dictionary, profile: Profile) -> Array:
	var out: Array = []
	if entry["daily"]:
		for days in [3, 7]:
			if profile.daily_streak(entry["date"]) >= days:
				out.append("daily_%d" % days)
	if not entry["won"]:
		return out
	for boss in RunState.ROUNDS.slice(-1) + RunState.OTHER_BOSSES:
		if boss["name"] == entry["round_name"]:
			out.append(String(boss["icon"]))
	if entry["unhurt"]:
		out.append("unhurt")
	if not entry["curses"].is_empty():
		out.append("cursed")
	if entry["shapes"].size() <= 2:
		out.append("simple")
	if profile.win_streak >= 3 or profile.best_streak >= 3:
		out.append("three_wins")
	if entry["tier"] == RunState.TIERS.size() - 1:
		out.append("top_tier")
	if profile.won_as.size() >= RunState.CHARACTERS.size():
		out.append("full_cast")
	return out

# What beating the computer in a round earns. `facts`:
#   by_arrow — an arrow press won it
#   hard     — the computer was on Hard
#   k        — how many in a row make a line
#   notakto  — it was Notakto
#   run      — it was a round of a run
#   undone   — Undo was used
static func for_win(facts: Dictionary) -> Array:
	var out: Array = ["first_win"]
	if facts["by_arrow"]:
		out.append("arrow_win")
	if facts["run"]:
		return out
	if facts["hard"] and not facts["undone"]:
		out.append("on_merit")
	if facts["k"] >= 5 and not facts["notakto"]:
		out.append("five")
	if facts["notakto"] and facts["hard"]:
		out.append("notakto")
	return out

# How far along the ones that take several goes are, like "2 of 6", or "".
static func progress(id: String, profile: Profile) -> String:
	match id:
		"full_cast":
			return Lang.t("%d of %d", [profile.won_as.size(), RunState.CHARACTERS.size()])
		"all_puzzles":
			return Lang.t("%d of %d", [profile.puzzles.size(), Puzzles.LIST.size()])
		"puzzle_week":
			return Lang.t("%d of %d", [mini(profile.puzzle_streak(RunState.today_key()), 7), 7])
		"three_wins":
			return Lang.t("%d of 3", mini(profile.win_streak, 3))
		"daily_3", "daily_7":
			var days := 3 if id == "daily_3" else 7
			return Lang.t("%d of %d", [mini(profile.daily_streak(RunState.today_key()), days), days])
	return ""
