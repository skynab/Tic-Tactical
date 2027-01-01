extends SceneTree

# Plays the real game window from a list of steps, for checking changes by eye.
# Run it through run.sh (see SKILL.md). Clicks go in as mouse events, so what a
# dialog covers or a disabled button blocks is blocked here too.
#
# Uses a throwaway save, never the player's own profile.

# One per process, so drives can run side by side.
var profile_path := "user://drive_profile_%d.cfg" % OS.get_process_id()
const STEP_TIMEOUT := 8.0

var main: Node

# In Godot's order, so a name's place is its button.
const PAD_BUTTONS := ["A", "B", "X", "Y", "Back", "Guide", "Start", "LeftStick", "RightStick", "LB", "RB", "Up", "Down", "Left", "Right"]

func _initialize() -> void:
	Engine.set_meta("tictactical_profile_path", profile_path)
	_clear_profile()
	# A new player is offered the tutorial, which would cover the board.
	if not OS.get_cmdline_user_args().has("newcomer"):
		var profile := Profile.open(profile_path)
		profile.tutorial_seen = true
		profile.save()
	_run.call_deferred()

func _clear_profile() -> void:
	if FileAccess.file_exists(profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(profile_path))
	var run_path := profile_path.get_basename() + "_run.dat"
	if FileAccess.file_exists(run_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(run_path))

func _run() -> void:
	main = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.6).timeout
	for step in OS.get_cmdline_user_args():
		print("step: ", step)
		var error: String = await _step(step)
		if error != "":
			printerr("DRIVE FAILED at '%s': %s" % [step, error])
			_describe()
			_clear_profile()
			quit(1)
			return
	_clear_profile()
	print("DRIVE OK")
	quit(0)

func _step(step: String) -> String:
	var verb := step.get_slice("=", 0)
	var value := step.substr(verb.length() + 1)
	match verb:
		"newcomer":
			pass
		"click":
			return await _click_when_ready(func(): return _find_button(value))
		"cell":
			return await _click_when_ready(func(): return _cell(int(value)))
		"hover":
			var target := _find_button(value)
			if target == null:
				return "no such visible button"
			_move(_center(target))
			await create_timer(0.3).timeout
		"key":
			var code := OS.find_keycode_from_string(value)
			if code == KEY_NONE:
				return "no such key"
			for down in [true, false]:
				var event := InputEventKey.new()
				event.keycode = code & KEY_CODE_MASK
				event.physical_keycode = event.keycode
				event.shift_pressed = bool(code & KEY_MASK_SHIFT)
				event.ctrl_pressed = bool(code & KEY_MASK_CTRL)
				event.pressed = down
				root.push_input(event, true)
			await create_timer(0.3).timeout
		"pad":
			var button := PAD_BUTTONS.find(value)
			if value.begins_with("Push"):
				# The right stick, over and back: PushUp, PushLeft...
				var way: Vector2 = {"PushUp": Vector2.UP, "PushDown": Vector2.DOWN, "PushLeft": Vector2.LEFT, "PushRight": Vector2.RIGHT}.get(value, Vector2.ZERO)
				for lean in [way, Vector2.ZERO]:
					for axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
						var push := InputEventJoypadMotion.new()
						push.axis = axis
						push.axis_value = lean.x if axis == JOY_AXIS_RIGHT_X else lean.y
						Input.parse_input_event(push)
			elif button < 0:
				return "no such button (%s, PushUp...)" % ", ".join(PAD_BUTTONS)
			else:
				for down in [true, false]:
					var event := InputEventJoypadButton.new()
					event.button_index = button as JoyButton
					event.pressed = down
					# Not push_input: moving the focus asks Input what's held.
					Input.parse_input_event(event)
					await create_timer(0.05).timeout
			await create_timer(0.3).timeout
		"type":
			var focus := _focused_edit()
			if focus == null:
				return "no text box on screen"
			focus.text = value
		"wait":
			await create_timer(float(value)).timeout
		"shot":
			await RenderingServer.frame_post_draw
			var error := root.get_texture().get_image().save_png(value)
			if error != OK:
				return "couldn't save the screenshot (%s)" % error_string(error)
		"state":
			_describe()
		_:
			return "unknown step (click, cell, hover, key, pad, type, wait, shot, state)"
	return ""

# Waits for the control to be there and enabled (the computer may be thinking),
# then clicks it. A click counts only once the button reports it: one sent while
# the window is still settling can miss, so it's tried again. If it never
# registers, something is covering the button.
func _click_when_ready(find: Callable) -> String:
	var problem := "not there"
	var deadline := Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000)
	while Time.get_ticks_msec() < deadline:
		var target: BaseButton = find.call()
		if target == null:
			problem = "not there"
		elif target.disabled:
			problem = "disabled"
		else:
			problem = "covered (its clicks don't register)"
			var hit := [false]
			var note := func(): hit[0] = true
			target.pressed.connect(note)
			var at := _center(target)
			_move(at)
			for down in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = down
				event.position = at
				event.global_position = at
				root.push_input(event, true)
			if is_instance_valid(target) and target.pressed.is_connected(note):
				target.pressed.disconnect(note)
			if hit[0]:
				await create_timer(0.4).timeout
				return ""
		await create_timer(0.1).timeout
	return "%s after %d seconds" % [problem, int(STEP_TIMEOUT)]

func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	root.push_input(event, true)

# A control's center in the main window. Dialogs are windows embedded in it, so
# their controls are offset by the dialog's position.
func _center(control: Control) -> Vector2:
	var at := control.get_global_rect().get_center()
	var window := control.get_window()
	return at if window == root else at + Vector2(window.position)

func _cell(index: int) -> BaseButton:
	var cells: Array = main.get_node("VBox/GridRow/GridContainer").get_children()
	cells = cells.filter(func(c): return not c.is_queued_for_deletion())
	return cells[index] if index >= 0 and index < cells.size() else null

func _buttons() -> Array:
	return main.find_children("*", "BaseButton", true, false).filter(
		func(b): return b.is_visible_in_tree() and b.get_window().visible)

# By node name or exact text first, then by text containing the value. A
# dialog's buttons win over the main window's, as they do on screen.
func _find_button(value: String) -> BaseButton:
	var all := _buttons()
	all.sort_custom(func(a, b): return a.get_window() != root and b.get_window() == root)
	for button in all:
		if String(button.name) == value or _text(button) == value:
			return button
	for button in all:
		if _text(button).containsn(value):
			return button
	return null

func _text(button: BaseButton) -> String:
	return button.text if button is Button else ""

func _focused_edit() -> LineEdit:
	for edit in main.find_children("*", "LineEdit", true, false):
		if edit.is_visible_in_tree() and edit.get_window().visible and edit.get_window() != root:
			return edit
	return null

# What's on screen, in text: labels, then the buttons that can be named in a
# click step.
func _describe() -> void:
	for label in main.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.get_window().visible and label.text.strip_edges() != "":
			print("  %s: %s" % [label.name, label.text.replace("\n", " / ")])
	var marks: Array = []
	for cell in main.get_node("VBox/GridRow/GridContainer").get_children():
		marks.append(cell.text if cell.text != "" else ".")
	print("  board: ", " ".join(marks))
	for button in _buttons():
		if button.get_parent().name != "GridContainer":
			print("  button %s%s: %s" % [button.name, " (disabled)" if button.disabled else "", _text(button)])
