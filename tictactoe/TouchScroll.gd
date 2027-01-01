class_name TouchScroll
extends Node

# Lets a finger scroll a ScrollContainer from anywhere in it. By itself Godot
# only scrolls when the drag starts on something that ignores touches, so a
# list full of checkboxes and number boxes hardly scrolls at all.
#
# A press is held back until it's clear what it is: moving makes it a scroll
# and the control under it never hears of it, while letting go or holding
# still passes it on as an ordinary press. A real mouse isn't affected.
#
# Add one as a child of the ScrollContainer.

# How far a finger strays before it's scrolling, and how long it has to.
const SLOP := 10.0
const HOLD := 0.25
# How quickly a flick dies down.
const FRICTION := 4.0

enum { IDLE, WAITING, SCROLLING }

var _scroll: ScrollContainer
var _state := IDLE
var _press: InputEventMouseButton
var _held := 0.0
var _from := 0.0
# Scrolling, in pixels a second, and where it's got to between whole pixels.
var _speed := 0.0
var _at := 0.0
var _last_y := 0.0
var _last_ms := 0
# True while passing a press on, which comes back through _input.
var _passing := false

func _ready() -> void:
	_scroll = get_parent()

func _input(event: InputEvent) -> void:
	if _passing or not event is InputEventMouse or event.device != InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_speed = 0.0
			_state = IDLE
			if not _can_scroll(event.position):
				return
			_state = WAITING
			_press = event.duplicate()
			_held = 0.0
			get_viewport().set_input_as_handled()
		elif _state == WAITING:
			# A tap. Taking the press marks this event as used too, so the
			# control gets a copy of it.
			_pass_on([_press, event.duplicate()])
			get_viewport().set_input_as_handled()
		elif _state == SCROLLING:
			_state = IDLE
			# Resting before lifting isn't a flick.
			if Time.get_ticks_msec() - _last_ms > 80:
				_speed = 0.0
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _state != IDLE:
		var moved: float = event.position.y - _press.position.y
		if _state == WAITING and absf(moved) > SLOP:
			_state = SCROLLING
			_from = _scroll.scroll_vertical + moved
			_last_y = event.position.y
			_last_ms = Time.get_ticks_msec()
		if _state == SCROLLING:
			_scroll.scroll_vertical = int(_from - moved)
			_at = _scroll.scroll_vertical
			var now := Time.get_ticks_msec()
			if now > _last_ms:
				_speed = lerpf(_speed, (_last_y - event.position.y) * 1000.0 / (now - _last_ms), 0.5)
				_last_y = event.position.y
				_last_ms = now
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _state == WAITING:
		_held += delta
		if _held >= HOLD:
			_pass_on([_press])
	elif _state == IDLE and absf(_speed) > 20.0:
		# At the end of the list, or something else has moved it.
		if _scroll.scroll_vertical != int(_at):
			_speed = 0.0
			return
		_at += _speed * delta
		_scroll.scroll_vertical = int(_at)
		_speed *= exp(-FRICTION * delta)

# Something to scroll, under this finger, and not by its scroll bar.
func _can_scroll(at: Vector2) -> bool:
	var bar := _scroll.get_v_scroll_bar()
	return _scroll.is_visible_in_tree() and bar.visible and _scroll.get_global_rect().has_point(at) \
		and not bar.get_global_rect().has_point(at)

func _pass_on(events: Array) -> void:
	_state = IDLE
	_passing = true
	for event in events:
		get_viewport().push_input(event, true)
	_passing = false
