class_name Gamepad
extends Node

# Playing with a gamepad. It shares the keyboard's cursor (see Keyboard.gd), and
# only ever presses the game's own buttons. Names are as on an Xbox pad.
#
#   D-pad, left stick   move the cursor; held, it keeps going
#   Right stick         push the board that way
#   A                   place a mark, or press the button the cursor's on
#   B                   put an aimed item away, or close the map
#   X                   undo
#   Y                   go through your items
#   LB, RB              go through the other buttons on screen
#   Start               New Game, or Settings in a run
#   Back                the run's map, or How to play outside one
#   Right stick button  the bigger board
#
# A dialog is a window of its own, which gets its input first and mostly looks
# after itself: it only needs to know which buttons mean OK, Cancel, next and
# previous, which `setup` tells it. The right stick scrolls it, and up and down
# go on to the next control where Godot finds none in that direction
# (see `_tend_dialog`).

const ACTIONS := {
	"ui_accept": JOY_BUTTON_A,
	"ui_cancel": JOY_BUTTON_B,
	"ui_close_dialog": JOY_BUTTON_B,
	"ui_focus_prev": JOY_BUTTON_LEFT_SHOULDER,
	"ui_focus_next": JOY_BUTTON_RIGHT_SHOULDER,
}
const PAD := {
	JOY_BUTTON_DPAD_UP: "up",
	JOY_BUTTON_DPAD_DOWN: "down",
	JOY_BUTTON_DPAD_LEFT: "left",
	JOY_BUTTON_DPAD_RIGHT: "right",
}
const STICKS := [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
# How far a stick has to go to count, and how far back before it can again.
const PUSHED := 0.6
const LET_GO := 0.35
# How long a direction is held before it repeats, and how often it then does.
const REPEAT_AFTER := 0.4
const REPEAT_EVERY := 0.12
# Pixels a second, with the stick all the way over.
const SCROLL_SPEED := 900.0

var main: Main
# The direction being held, and how long until it repeats.
var _held := ""
var _wait := 0.0
# Where the sticks are, and which of the two are pushed already.
var _axes: Dictionary = {}
var _pushed: Dictionary = {}
# The pad last used, and whether a dialog was up a moment ago.
var _device := 0
var _dialog_up := false
# In a dialog: which way is held, and what had the focus last frame.
var _dialog_way := 0
var _dialog_focus: Control = null

func setup(board_owner: Main) -> void:
	main = board_owner
	for action in ACTIONS:
		var event := InputEventJoypadButton.new()
		event.device = -1 # any pad
		event.button_index = ACTIONS[action]
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)

func _input(event: InputEvent) -> void:
	var ours := false
	if event is InputEventJoypadMotion:
		ours = _on_stick(event)
	elif event is InputEventJoypadButton:
		if not event.pressed:
			if PAD.get(event.button_index, "") == _held:
				_held = ""
		elif not main.keyboard.is_dialog_open():
			ours = _press(event.button_index)
	if ours:
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var dialog_up := main.keyboard.is_dialog_open()
	if _dialog_up and not dialog_up:
		_look_again()
	_dialog_up = dialog_up
	if dialog_up:
		_held = ""
		_tend_dialog(delta)
	if _held == "":
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = REPEAT_EVERY
		main.keyboard.step(_held)

func _tend_dialog(delta: float) -> void:
	var dialog := main.layout.top_dialog()
	if dialog == null:
		return
	var lean := _axis_now(JOY_AXIS_RIGHT_Y)
	if absf(lean) >= LET_GO:
		for scroll in dialog.find_children("*", "ScrollContainer", true, false):
			if scroll.is_visible_in_tree():
				scroll.scroll_vertical += roundi(lean * SCROLL_SPEED * delta)
	var way := 0
	var stick := _axis_now(JOY_AXIS_LEFT_Y)
	if _is_down(JOY_BUTTON_DPAD_UP) or stick <= -PUSHED:
		way = -1
	elif _is_down(JOY_BUTTON_DPAD_DOWN) or stick >= PUSHED:
		way = 1
	var focus := dialog.gui_get_focus_owner()
	# Newly pressed, and the focus hasn't moved. (An open list isn't a dialog's
	# focus moving either, but it's busy with the press.)
	if way != 0 and _dialog_way == 0 and focus != null and focus == _dialog_focus \
			and not dialog.get_embedded_subwindows().any(func(w): return w.visible) \
			and not get_viewport().get_embedded_subwindows().any(func(w): return w is Popup and w.visible):
		var next := focus.find_next_valid_focus() if way > 0 else focus.find_prev_valid_focus()
		if next != null:
			next.grab_focus()
			focus = next
	_dialog_way = way
	_dialog_focus = focus

# What the sticks and buttons are doing now, on whichever pad is doing something.
func _axis_now(axis: JoyAxis) -> float:
	var most := Input.get_joy_axis(_device, axis)
	for pad in Input.get_connected_joypads():
		var value := Input.get_joy_axis(pad, axis)
		if absf(value) > absf(most):
			most = value
	return most

func _is_down(button: JoyButton) -> bool:
	return Input.is_joy_button_pressed(_device, button) \
		or Input.get_connected_joypads().any(func(pad): return Input.is_joy_button_pressed(pad, button))

# A dialog had the sticks to itself. One still pushed as it closes has to be let
# go of before it counts.
func _look_again() -> void:
	for axis in STICKS:
		_axes[axis] = _axis_now(axis)
	for right in [false, true]:
		_pushed[right] = "dialog" if _lean(right).length() >= LET_GO else ""

func _lean(right: bool) -> Vector2:
	return Vector2(_axes.get(JOY_AXIS_RIGHT_X if right else JOY_AXIS_LEFT_X, 0.0),
		_axes.get(JOY_AXIS_RIGHT_Y if right else JOY_AXIS_LEFT_Y, 0.0))

func _hold(direction: String) -> void:
	_held = direction
	_wait = REPEAT_AFTER
	main.keyboard.step(direction)

# Act on a button. False when it's one Godot should deal with, or does nothing.
func _press(button: JoyButton) -> bool:
	var keyboard := main.keyboard
	var run_mode := main.run_mode
	var map_open: bool = run_mode.between.map_overlay.visible
	if PAD.has(button):
		_hold(PAD[button])
		return true
	match button:
		JOY_BUTTON_A:
			# It presses whatever has the focus. With nothing there, show the cursor.
			if get_viewport().gui_get_focus_owner() == null:
				keyboard.step("right")
				return true
			return false
		JOY_BUTTON_B:
			return keyboard.click(run_mode.between.map_close_button) if map_open else run_mode.item_bar.put_item_away()
		JOY_BUTTON_BACK:
			if map_open:
				return keyboard.click(run_mode.between.map_close_button)
			return keyboard.click(run_mode.between.run_map_button) or keyboard.click(main.help_button)
	if map_open:
		if button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			keyboard.step("right" if button == JOY_BUTTON_RIGHT_SHOULDER else "left")
			return true
		return false
	match button:
		JOY_BUTTON_X:
			return keyboard.click(main.undo_button)
		JOY_BUTTON_Y:
			return _go_through(keyboard.item_buttons(), 1)
		JOY_BUTTON_LEFT_SHOULDER:
			return _go_through(_other_buttons(), -1)
		JOY_BUTTON_RIGHT_SHOULDER:
			return _go_through(_other_buttons(), 1)
		JOY_BUTTON_START:
			return keyboard.click(keyboard.new_game_button) or keyboard.click(main.settings_button)
		JOY_BUTTON_RIGHT_STICK:
			main.size_button.button_pressed = not main.size_button.button_pressed
			return true
	return false

# A stick moved. A push counts once, in the direction it leans most.
func _on_stick(event: InputEventJoypadMotion) -> bool:
	if not STICKS.has(event.axis):
		return false
	_device = event.device
	_axes[event.axis] = event.axis_value
	var right: bool = event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
	var lean := _lean(right)
	if lean.length() < LET_GO:
		if _pushed.get(right, "") != "" and not right:
			_held = ""
		_pushed[right] = ""
	if main.keyboard.is_dialog_open():
		return false
	if lean.length() >= PUSHED and _pushed.get(right, "") == "":
		var direction := ("right" if lean.x > 0 else "left") if absf(lean.x) > absf(lean.y) else ("down" if lean.y > 0 else "up")
		_pushed[right] = direction
		if not right:
			_hold(direction)
		elif not main.run_mode.between.map_overlay.visible:
			main.keyboard.click(main._arrow_buttons()[direction])
	return true

# Move the focus on through `buttons`, round and round.
func _go_through(buttons: Array, by: int) -> bool:
	if buttons.is_empty():
		return false
	var at := buttons.find(get_viewport().gui_get_focus_owner())
	var next: int = posmod(at + by, buttons.size()) if at >= 0 else (0 if by > 0 else buttons.size() - 1)
	var button: BaseButton = buttons[next]
	if button.focus_mode == Control.FOCUS_NONE:
		# The corner buttons don't take the focus, so that clicking one leaves it
		# where it was. Let this one, for as long as we're on it.
		button.focus_mode = Control.FOCUS_ALL
		button.focus_exited.connect(func(): button.focus_mode = Control.FOCUS_NONE, CONNECT_ONE_SHOT)
	button.grab_focus()
	return true

# Everything that can be pressed besides the board and its arrows.
func _other_buttons() -> Array:
	var arrows := main._arrow_buttons().values()
	return main.find_children("*", "BaseButton", true, false).filter(func(button):
		return button.get_viewport() == main.get_viewport() and button.is_visible_in_tree() and not button.disabled \
			and (button.focus_mode == Control.FOCUS_ALL or "picture" in button) and not button in main.cells and not button in arrows)
