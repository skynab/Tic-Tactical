class_name HistoryDialog
extends AcceptDialog

# The History button's screen, on Start a Run: your totals, then every run the
# Profile still remembers, newest first. Only looks, never changes anything.
# Closing it goes back to Start a Run.

const COLOR_DIM := Color(0.74, 0.74, 0.82)
const COLOR_GOLD := Color(1.0, 0.85, 0.35)

# How many days' best daily scores the totals list.
const DAYS_SHOWN := 7

var main: Main
var box: VBoxContainer

func setup(board_owner: Main) -> void:
	main = board_owner
	title = "Run history"
	ok_button_text = "Back"
	visible = false
	size = Vector2i(660, 0)
	var badges := add_button("Achievements")
	badges.name = "AchievementsButton"
	badges.pressed.connect(func():
		hide()
		main.achievements.open(open))
	var scroll := ScrollContainer.new()
	scroll.name = "HistoryScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	scroll.add_child(TouchScroll.new())

func open() -> void:
	_fill(main.run_mode.profile)
	main.layout.popup(self)

func _fill(profile: Profile) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for line in stats_lines(profile):
		_add_text(box, line, 17, COLOR_GOLD)
	var pending := unlock_lines(profile)
	if not pending.is_empty():
		_add_text(box, Lang.t("Still to unlock: %s.", "; ".join(pending)), 16, COLOR_DIM)
	if profile.history.is_empty():
		_add_text(box, "Runs you finish from now on are listed here." if profile.runs_finished > 0
			else "No runs yet. Finish one, won or lost, and it's listed here.", 17, Color.WHITE)
		return
	for entry in profile.history:
		_add_run(entry)

# What's still to unlock and how, soonest first.
static func unlock_lines(profile: Profile) -> Array:
	return profile.pending_milestones().map(func(m):
		return "%s (%s)" % [Lang.t(m["label"]), Lang.t(m["goal"]).trim_suffix(Lang.t(".")).to_lower()])

# The totals at the top, a line each.
static func stats_lines(profile: Profile) -> Array:
	if profile.runs_finished <= 0:
		return []
	var lines: Array = [
		Lang.t("%d run%s finished · %d won (%d%%)", [profile.runs_finished, "" if profile.runs_finished == 1 else "s",
			profile.runs_won, roundi(100.0 * profile.runs_won / profile.runs_finished)]),
		Lang.t("Best score %d · Furthest round %d of %d", [profile.best_score, profile.best_round, RunState.ROUNDS.size()]),
	]
	if profile.best_endless > 0:
		lines.append(Lang.t("Most fights won past the boss: %d", profile.best_endless))
	if profile.best_streak > 1:
		lines.append(Lang.t("Best winning streak %d · Now %d", [profile.best_streak, profile.win_streak]))
	var today := RunState.today_key()
	if not profile.daily.is_empty():
		var days: Array = profile.daily.keys()
		days.sort()
		days.reverse()
		lines.append(Lang.t("Daily runs: %d day%s · Streak %d · Best streak %d", [days.size(), "" if days.size() == 1 else "s",
			profile.daily_streak(today), profile.best_daily_streak()]))
		lines.append(Lang.t("Daily scores: %s", Lang.list(days.slice(0, DAYS_SHOWN).map(func(day):
			return Lang.t("%s: %d", ["today" if day == today else String(day).substr(5), profile.daily[day]])))))
	# The rest is worked out from the runs still listed.
	var ends: Dictionary = {}
	for entry in profile.history:
		if not entry["won"]:
			ends[entry["round_name"]] = int(ends.get(entry["round_name"], 0)) + 1
	var worst := ""
	for place in ends:
		if worst == "" or ends[place] > ends[worst]:
			worst = place
	if worst != "" and ends[worst] > 1:
		lines.append(Lang.t("Most runs end at: %s (%d)", [worst, ends[worst]]))
	return lines

# One run, in words: [what came of it, who played, what they held, how to play it again].
static func run_lines(entry: Dictionary) -> Array:
	var head := "Won" if entry["won"] else Lang.t("Lost at round %d: %s", [entry["round"], entry["round_name"]])
	if entry["endless"] > 0:
		head = Lang.t("Won, then %d more past the boss", entry["endless"])
	var who := Lang.t("%s · %s", [RunState.CHARACTERS[entry["character"]]["name"], RunState.TIERS[entry["tier"]]["name"]])
	if entry["won"]:
		who += Lang.t(" · ♥ %d left", entry["hearts"])
	var held: Array = []
	for kind in entry["shapes"]:
		var bonus := int(entry["shapes"][kind])
		held.append(Lang.t(GameLogic.KIND_NAMES[kind]) + (" +%d" % bonus if bonus > 0 else ""))
	var build := Lang.t("Shapes: %s", Lang.list(held))
	if not entry["relics"].is_empty():
		build += Lang.t("\nRelics: %s", Lang.list(entry["relics"].map(func(id): return RunState.RELICS[id]["name"])))
	if not entry["curses"].is_empty():
		build += Lang.t("\nCurses: %s", Lang.list(entry["curses"].map(func(id): return RunState.CURSES[id]["name"])))
	var last := Lang.t("%s · %s %d", [entry["date"], "Daily run, seed" if entry["daily"] else "Seed", entry["seed"]])
	return [head, who, build, last]

# A daily run to boast about, for pasting into a chat. (The squares are only
# ever copied: the game's own font hasn't got them.)
static func share_text(entry: Dictionary, streak: int) -> String:
	var rounds := RunState.ROUNDS.size()
	var beaten := rounds if entry["won"] else clampi(entry["round"] - 1, 0, rounds - 1)
	var squares := "🟩".repeat(beaten) + ("" if entry["won"] else "🟥") + "⬜".repeat(maxi(0, rounds - beaten - 1))
	var lines := [Lang.t("Tic-Tactical daily run, %s", entry["date"]), Lang.t("%s %d points", [squares, entry["score"]])]
	if entry["won"]:
		lines.append(Lang.t("Won with ♥ %d", entry["hearts"]))
	if streak > 1:
		lines.append(Lang.t("%d days in a row", streak))
	lines.append(SessionLink.page())
	return "\n".join(lines)

# Have `button` copy the daily run `entry` when it's pressed, and say so.
static func copy_from(button: Button, entry: Dictionary, profile: Profile) -> void:
	DisplayServer.clipboard_set(share_text(entry, profile.daily_streak(entry["date"])))
	button.text = "Copied"

func _add_run(entry: Dictionary) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.17, 0.22)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 3)
	panel.add_child(lines)
	var text := run_lines(entry)
	var head := HBoxContainer.new()
	lines.add_child(head)
	head.add_child(RunIcon.make(entry["character"], 34))
	var result := _add_text(head, text[0], 18, Color(0.55, 0.9, 0.55) if entry["won"] else Color(1.0, 0.6, 0.55))
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var score := Label.new()
	score.text = Lang.t("Score %d", entry["score"])
	score.add_theme_font_size_override("font_size", 18)
	score.add_theme_color_override("font_color", COLOR_GOLD)
	head.add_child(score)
	_add_text(lines, text[1], 16, Color.WHITE)
	_add_text(lines, text[2], 16, COLOR_DIM)
	if not entry["relics"].is_empty():
		var icons := HFlowContainer.new()
		lines.add_child(icons)
		for id in entry["relics"]:
			icons.add_child(RunIcon.make(id, 26, RunState.RELICS[id]["name"]))
	var foot := HBoxContainer.new()
	lines.add_child(foot)
	_add_text(foot, text[3], 16, COLOR_DIM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if entry["daily"]:
		var copy := Button.new()
		copy.text = "Copy"
		copy.tooltip_text = "Copy the result to share"
		copy.custom_minimum_size = Vector2(84, ScreenLayout.TOUCH_HEIGHT if main.layout.compact else 32)
		copy.pressed.connect(func(): copy_from(copy, entry, main.run_mode.profile))
		foot.add_child(copy)
	box.add_child(panel)

func _add_text(into: Container, text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	into.add_child(label)
	return label
