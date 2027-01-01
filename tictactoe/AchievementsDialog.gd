class_name AchievementsDialog
extends AcceptDialog

# The list of achievements, and the note that slides in when you earn one.
# Everything that can earn one comes through `earn`.

const COLOR_GOLD := Color(1.0, 0.85, 0.35)
const COLOR_DIM := Color(0.66, 0.66, 0.74)
const NOTE_TIME := 4.0

var main: Main
var box: VBoxContainer
# The note, which waits its turn until no dialog is in its way.
var note: Button
var _waiting: Array = []
var _left := 0.0
# Where closing the list goes back to, if anywhere.
var _back := Callable()

func setup(board_owner: Main) -> void:
	main = board_owner
	title = "Achievements"
	ok_button_text = "Close"
	visible = false
	size = Vector2i(620, 0)
	for left in [confirmed, canceled]:
		left.connect(_on_closed)
	var scroll := ScrollContainer.new()
	scroll.name = "AchievementsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)
	scroll.add_child(TouchScroll.new())

	note = Button.new()
	note.name = "AchievementNote"
	note.visible = false
	note.focus_mode = Control.FOCUS_NONE
	note.add_theme_font_size_override("font_size", 18)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.15, 0.1)
	style.border_color = COLOR_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(10)
	for state in ["normal", "hover", "pressed"]:
		note.add_theme_stylebox_override(state, style)
	note.pressed.connect(func():
		_left = 0.0
		note.visible = false
		open())
	main.add_child(note)

# Hand out the achievements in `ids` you don't have yet. `quietly` skips the note.
func earn(ids: Array, quietly := false) -> void:
	var profile: Profile = main.run_mode.profile
	var fresh: Array = ids.filter(func(id): return Achievements.LIST.has(id) and not profile.achievements.has(id))
	for id in fresh:
		var had := Profile.MARKS.keys().filter(profile.has_marks)
		profile.achievements[id] = RunState.today_key()
		if quietly:
			continue
		_waiting.append(id)
		for marks in Profile.MARKS:
			if profile.has_marks(marks) and not had.has(marks):
				_waiting.append(marks)
	if not fresh.is_empty():
		profile.save()

# What the runs in the history would have earned, for someone who played them
# before there were achievements.
func catch_up() -> void:
	var profile: Profile = main.run_mode.profile
	for entry in profile.history:
		earn(Achievements.for_run(entry, profile), true)

func _process(delta: float) -> void:
	if note == null:
		return
	if note.visible:
		_left -= delta
		note.modulate.a = clampf(_left * 2.0, 0.0, 1.0)
		if _left <= 0.0:
			note.visible = false
	elif not _waiting.is_empty() and not main.keyboard.is_dialog_open() and not main.run_mode.between.map_overlay.visible:
		_show_note(_waiting.pop_front())

func _show_note(id: String) -> void:
	if Achievements.LIST.has(id):
		RunIcon.put_on(note, Achievements.LIST[id]["icon"], 40)
		note.text = Lang.t("Achievement: %s", Achievements.LIST[id]["name"])
	else:
		RunIcon.put_on(note, "star_seeker", 40)
		note.text = Lang.t("New mark colors in Settings: %s", Profile.MARKS[id]["name"])
	note.modulate.a = 1.0
	note.reset_size()
	note.position = Vector2((main.size.x - note.get_combined_minimum_size().x) / 2, 8)
	note.visible = true
	_left = NOTE_TIME

func _on_closed() -> void:
	hide()
	var back := _back
	_back = Callable()
	if back.is_valid():
		back.call()

# Show the list. `back` opens the screen it was opened from again.
func open(back := Callable()) -> void:
	_back = back
	var profile: Profile = main.run_mode.profile
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var count := _label(Lang.t("%d of %d earned", [profile.achievements.size(), Achievements.LIST.size()]), 18, COLOR_GOLD)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(count)
	for id in Profile.MARKS:
		if not profile.has_marks(id):
			var next := _label(Lang.t("New mark colors at %d: %s", [Profile.MARKS[id]["needs"], Profile.MARKS[id]["name"]]), 16, COLOR_DIM)
			next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			box.add_child(next)
			break
	for id in Achievements.LIST:
		box.add_child(_row(id, profile))
	main.layout.popup(self)

func _row(id: String, profile: Profile) -> Control:
	var info: Dictionary = Achievements.LIST[id]
	var done := profile.achievements.has(id)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.19, 0.13) if done else Color(0.15, 0.15, 0.19)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var icon := RunIcon.make(info["icon"], 40)
	if not done:
		icon.modulate = Color(0.45, 0.45, 0.5, 0.6)
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	words.add_child(_label(info["name"], 18, COLOR_GOLD if done else Color.WHITE))
	words.add_child(_label(info["text"], 16, Color(0.8, 0.8, 0.86) if done else COLOR_DIM))
	var far := "✓" if done else Achievements.progress(id, profile)
	if far != "":
		var side := _label(far, 16, COLOR_GOLD if done else COLOR_DIM)
		side.autowrap_mode = TextServer.AUTOWRAP_OFF
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(side)
	return panel

func _label(text: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	return label
