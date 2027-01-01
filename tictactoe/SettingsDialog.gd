class_name SettingsDialog
extends AcceptDialog

# The gear button's screen: how the game sounds, moves and looks on this
# device. Nothing here changes the rules (that's New Game). Every change takes
# effect at once and is saved in the Profile.

var main: Main
var language_option: OptionButton
var sound_check: CheckBox
var volume_slider: HSlider
var music_check: CheckBox
var music_slider: HSlider
var vibration_check: CheckBox
var animation_option: OptionButton
var pause_option: OptionButton
var contrast_check: CheckBox
var marks_option: OptionButton
var zoom_check: CheckBox
var tutorial_button: Button
var _rows: Array = []
# True while the controls are being set to match the profile.
var _filling := false

func setup(board_owner: Main) -> void:
	main = board_owner
	title = "Settings"
	ok_button_text = "Close"
	visible = false
	size = Vector2i(500, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)

	language_option = OptionButton.new()
	language_option.custom_minimum_size.x = 150
	language_option.add_item("Same as this device")
	for locale in Lang.LANGUAGES:
		language_option.add_item(Lang.LANGUAGES[locale])
	language_option.item_selected.connect(_on_choice_made.unbind(1))
	_add_row(box, "Language", [language_option])
	sound_check = CheckBox.new()
	sound_check.text = "On"
	sound_check.toggled.connect(_on_sound_choice)
	volume_slider = _make_volume_slider(_on_volume_changed)
	_add_row(box, "Sound effects", [sound_check, volume_slider])
	music_check = CheckBox.new()
	music_check.text = "On"
	music_check.toggled.connect(func(_on): _on_sound_choice(false))
	music_slider = _make_volume_slider(_on_music_volume_changed)
	_add_row(box, "Music", [music_check, music_slider])
	# Only where there's something to buzz.
	if main.board_fx.can_vibrate:
		vibration_check = CheckBox.new()
		vibration_check.text = "On"
		vibration_check.toggled.connect(_on_choice_made.unbind(1))
		_add_row(box, "Vibration", [vibration_check])
	animation_option = _make_option(Profile.ANIMATIONS)
	_add_row(box, "Animations", [animation_option])
	pause_option = _make_option(Profile.PAUSES)
	_add_row(box, "Computer's pause", [pause_option])
	zoom_check = CheckBox.new()
	zoom_check.text = "Zoom in while I hold"
	zoom_check.toggled.connect(_on_choice_made.unbind(1))
	_add_row(box, "Touch and hold", [zoom_check])
	_add_hint(box, "On boards with small squares: hold, slide to the square you want, and lift to play there.")
	marks_option = _make_option(Profile.MARKS)
	_add_row(box, "Mark colors", [marks_option])
	contrast_check = CheckBox.new()
	contrast_check.text = "High contrast"
	contrast_check.toggled.connect(_on_choice_made.unbind(1))
	_add_row(box, "Easier to see", [contrast_check])
	_add_hint(box, "A paler blue and a deeper orange, easier to tell apart if you're color-blind.")

	tutorial_button = Button.new()
	tutorial_button.text = "Play the tutorial"
	tutorial_button.pressed.connect(func():
		hide()
		main.tutorial.start())
	box.add_child(tutorial_button)
	_rows.append(tutorial_button)
	var badges := Button.new()
	badges.name = "AchievementsButton"
	badges.text = "Achievements"
	badges.pressed.connect(func():
		hide()
		main.achievements.open(open))
	box.add_child(badges)
	_rows.append(badges)

func _add_hint(box: Container, text: String) -> void:
	var hint := Label.new()
	hint.text = text
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 440
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.74, 0.74, 0.82))
	box.add_child(hint)

func _add_row(box: Container, text: String, controls: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 170
	label.add_theme_font_size_override("font_size", 18)
	row.add_child(label)
	for control in controls:
		row.add_child(control)
	box.add_child(row)
	_rows.append(row)

func _make_volume_slider(on_change: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.max_value = 1.0
	slider.step = 0.1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = "Volume"
	slider.value_changed.connect(on_change)
	return slider

func _make_option(choices: Dictionary) -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size.x = 150
	for id in choices:
		option.add_item(choices[id]["name"] if choices[id] is Dictionary else choices[id][0])
	option.item_selected.connect(_on_choice_made.unbind(1))
	return option

func open() -> void:
	var profile: Profile = main.run_mode.profile
	_filling = true
	language_option.select(1 + Lang.LANGUAGES.keys().find(profile.language))
	# What you can hear: with the speaker off, that's neither.
	sound_check.button_pressed = profile.sound and not profile.muted
	volume_slider.value = profile.volume
	music_check.button_pressed = profile.music and not profile.muted
	music_slider.value = profile.music_volume
	if vibration_check != null:
		vibration_check.button_pressed = profile.vibration
	animation_option.select(maxi(0, Profile.ANIMATIONS.keys().find(profile.animations)))
	pause_option.select(maxi(0, Profile.PAUSES.keys().find(profile.ai_pause)))
	contrast_check.button_pressed = profile.high_contrast
	for i in range(marks_option.item_count):
		var id: String = Profile.MARKS.keys()[i]
		var locked := not profile.has_marks(id)
		marks_option.set_item_disabled(i, locked)
		marks_option.set_item_text(i, Lang.t("%s (%d achievements)", [Profile.MARKS[id]["name"], Profile.MARKS[id]["needs"]])
			if locked else String(Profile.MARKS[id]["name"]))
	marks_option.select(maxi(0, Profile.MARKS.keys().find(profile.marks)))
	marks_option.disabled = profile.high_contrast
	zoom_check.button_pressed = profile.hold_zoom
	_filling = false
	tutorial_button.visible = main.tutorial.can_start()
	# Big enough for a finger on a phone.
	for row in _rows:
		row.custom_minimum_size.y = ScreenLayout.TOUCH_HEIGHT if main.layout.compact else 36
	main.layout.popup(self)

# Put the saved settings into effect.
func apply() -> void:
	var profile: Profile = main.run_mode.profile
	if Lang.use(profile.language):
		main.refresh_text()
	main.board_fx.volume = profile.volume
	main.board_fx.vibration = profile.vibration
	main.apply_sound()
	main.music.volume = profile.music_volume
	main.board_fx.pace = Profile.ANIMATIONS[profile.animations][1]
	main.ai_move_delay = Profile.PAUSES[profile.ai_pause][1]
	main.show_palette("contrast" if profile.high_contrast else profile.marks)

# The effects or the music switched on or off, each without the other. If the
# speaker was off, only what's ticked here comes back.
func _on_sound_choice(sample: bool) -> void:
	if _filling:
		return
	var profile: Profile = main.run_mode.profile
	profile.sound = sound_check.button_pressed
	profile.music = music_check.button_pressed
	profile.muted = false
	profile.save()
	main.apply_sound()
	if sample:
		main.board_fx.play_sound("place")

func _on_volume_changed(value: float) -> void:
	if _filling:
		return
	var profile: Profile = main.run_mode.profile
	profile.volume = value
	profile.save()
	apply()
	# Turning it up means you want to hear it.
	if value > 0.0 and not sound_check.button_pressed:
		sound_check.button_pressed = true
	else:
		main.board_fx.play_sound("place")

func _on_music_volume_changed(value: float) -> void:
	if _filling:
		return
	var profile: Profile = main.run_mode.profile
	profile.music_volume = value
	profile.save()
	apply()
	if value > 0.0:
		music_check.button_pressed = true

func _on_choice_made() -> void:
	if _filling:
		return
	var profile: Profile = main.run_mode.profile
	profile.language = "" if language_option.selected <= 0 else Lang.LANGUAGES.keys()[language_option.selected - 1]
	profile.animations = Profile.ANIMATIONS.keys()[animation_option.selected]
	profile.ai_pause = Profile.PAUSES.keys()[pause_option.selected]
	if vibration_check != null:
		profile.vibration = vibration_check.button_pressed
	profile.high_contrast = contrast_check.button_pressed
	profile.marks = Profile.MARKS.keys()[maxi(0, marks_option.selected)]
	marks_option.disabled = profile.high_contrast
	profile.hold_zoom = zoom_check.button_pressed
	profile.save()
	apply()
