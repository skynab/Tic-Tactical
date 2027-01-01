class_name HoldZoom
extends Control

# Press and hold on the board with a finger and the squares under it show
# enlarged, clear of your hand. Slide to the square you want and lift to play
# there; slide off the board to change your mind. A quick tap plays as usual.
# (Taps that miss a square by a hair are Main's: see its _on_gap_input.)
#
# Only for boards whose squares are small on the screen, only for touch, and
# only if it's on in Settings (Profile.hold_zoom).

const HOLD := 0.3
# Squares this size (as the layout measures them) or larger need no help.
const BIG_ENOUGH := 80
# The enlarged view: its size, the smallest a square is in it, and how far
# it keeps from the finger.
const VIEW := 250.0
const ZOOMED_CELL := 78.0
const CLEAR := 56.0
const MARGIN := 8.0

enum { IDLE, WAITING, OPEN }

var main: Main
var _state := IDLE
var _held := 0.0
var _finger := Vector2.ZERO
# The square a lift would play on, or -1.
var target := -1
# True while the square first pressed is still to hear about the lift, which
# would play there.
var _swallow := false

func setup(board_owner: Main) -> void:
	main = board_owner
	name = "HoldZoom"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	size = Vector2(VIEW, VIEW)
	# The gaps between squares are the grid's own; a hold can start there too.
	main.grid_container.gui_input.connect(_on_gap_input)

func is_open() -> bool:
	return _state == OPEN

# Forget the press: the board has changed under it, or it's been dealt with.
func cancel() -> void:
	_state = IDLE
	target = -1
	visible = false

# A square's own press shouldn't play when the lift has been handled here.
func takes_click() -> bool:
	return _swallow

# What a square has been sent. It only gets a press that nothing covers.
func on_cell_input(event: InputEvent, cell: Control) -> void:
	_on_press(event, cell, cell.size.y)

func _on_press(event: InputEvent, on: Control, cell_px: float) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device == InputEvent.DEVICE_ID_EMULATION and main.run_mode.profile.hold_zoom \
			and cell_px < BIG_ENOUGH:
		_state = WAITING
		_held = 0.0
		_finger = on.get_global_transform() * event.position

func _on_gap_input(event: InputEvent) -> void:
	if not main.cells.is_empty():
		_on_press(event, main.grid_container, main.cells[0].size.y)

func _process(delta: float) -> void:
	# A dialog that opens meanwhile takes the lift for itself.
	if _state != IDLE and main.keyboard.is_dialog_open():
		cancel()
	if _state == WAITING:
		_held += delta
		if _held >= HOLD:
			_state = OPEN
			visible = true
			_follow()
	elif _state == OPEN:
		queue_redraw()

func _input(event: InputEvent) -> void:
	if _state == IDLE or not event is InputEventMouse or event.device != InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion:
		_finger = event.position
		if _state == OPEN:
			_follow()
	elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var chosen := target if _state == OPEN else -1
		_swallow = _state == OPEN
		cancel()
		if _swallow:
			# Once the square has had its lift.
			_play.call_deferred(chosen)

func _play(index: int) -> void:
	_swallow = false
	if index >= 0 and index < main.cells.size() and not main.cells[index].disabled:
		main._on_cell_pressed(index)

func _follow() -> void:
	target = cell_at(_finger)
	position = _place(_finger, main.get_viewport_rect().size)
	queue_redraw()

# The square at `at`, the gaps between them included, or -1 off the board.
func cell_at(at: Vector2) -> int:
	var gap: float = main.grid_container.get_theme_constant("h_separation") / 2.0
	for i in range(main.cells.size()):
		if main.cells[i].get_global_rect().grow(gap).has_point(at):
			return i
	return -1

# Above the finger, or beside it where there's no room above.
static func _place(finger: Vector2, screen: Vector2) -> Vector2:
	var at := finger + Vector2(-VIEW / 2, -CLEAR - VIEW)
	if at.y < MARGIN:
		at = finger + Vector2(CLEAR if finger.x < screen.x / 2 else -CLEAR - VIEW, -VIEW / 2)
	return at.clamp(Vector2(MARGIN, MARGIN), screen - Vector2(VIEW + MARGIN, VIEW + MARGIN))

func _draw() -> void:
	if _state != OPEN or main.cells.is_empty():
		return
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.09, 0.09, 0.12)
	frame.border_color = Color(0.75, 0.75, 0.85)
	frame.set_border_width_all(2)
	draw_style_box(frame, Rect2(Vector2.ZERO, size))
	var zoom := maxf(1.5, ZOOMED_CELL / main.cells[0].size.y)
	for i in range(main.cells.size()):
		_draw_cell(main.cells[i], zoom, i == target)
	draw_style_box(_outline(Color(0.75, 0.75, 0.85), 2, 0), Rect2(Vector2.ZERO, size))

func _draw_cell(cell: Control, zoom: float, chosen: bool) -> void:
	var from: Rect2 = cell.get_global_rect()
	var rect := Rect2((from.position - _finger) * zoom + size / 2, from.size * zoom)
	if cell.tile == "void" or not rect.intersects(Rect2(Vector2.ZERO, size)):
		return
	draw_style_box(cell.get_theme_stylebox("disabled" if cell.disabled else "normal"), rect)
	var font := cell.get_theme_font("font")
	if cell.text != "" and not cell.is_covered():
		var color := cell.get_theme_color("font_disabled_color" if cell.disabled else "font_color")
		_draw_mark(font, cell.text, rect, color)
	elif chosen and not cell.disabled and not main.game_over and not main.run_mode.item_bar.is_aiming():
		# Where your mark would go.
		_draw_mark(font, "O" if main.current_player == 2 and not main.is_notakto() else "X", rect,
			Color(main.mark_color(main.current_player), 0.4))
	var small := int(rect.size.y * 0.2)
	if cell.bonus_icon != null and cell.bonus_icon.visible:
		draw_string(font, rect.position + Vector2(rect.size.x - small * 1.3, small * 1.2), "★",
			HORIZONTAL_ALIGNMENT_LEFT, -1, small, cell.COLOR_BONUS)
	if cell.tile_label != null and cell.tile_label.visible:
		draw_string(font, rect.position + Vector2(6, rect.size.y - 7), cell.tile_label.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, small, cell.tile_label.get_theme_color("font_color"))
	if chosen:
		draw_style_box(_outline(Color(0.95, 0.38, 0.4) if cell.disabled else Color.WHITE, 4, 10), rect)

func _draw_mark(font: Font, text: String, rect: Rect2, color: Color) -> void:
	var px := int(rect.size.y * 0.66)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, rect.get_center() + Vector2(-wide / 2, (font.get_ascent(px) - font.get_descent(px)) / 2),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _outline(color: Color, width: int, corner: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(width)
	box.set_corner_radius_all(corner)
	return box
