extends Button

# A small corner button that's a picture instead of a word:
#   sound — the speaker that turns the sound on and off, with a red slash
#           through it when it's off
#   map   — the folded map that opens a run's road
#   help  — the question mark that opens How to Play
#   settings — the gear that opens Settings
#   size  — arrows pointing out, to make the board bigger, or in, to put it back
#   undo  — the curved arrow that takes a move back, dim when there's none

const COLOR := Color(0.82, 0.82, 0.9)
const PAPER := Color(0.93, 0.8, 0.55)
const SLASH := Color(0.95, 0.3, 0.3)

@export var picture := "sound"

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for look in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.24, 0.24, 0.31) if look.begins_with("hover") else Color(0.16, 0.16, 0.21)
		style.set_corner_radius_all(8)
		add_theme_stylebox_override(look, style)
	toggled.connect(func(_on): queue_redraw())

func _draw() -> void:
	# Pictures are drawn on a -1..1 square around the middle.
	var unit := minf(size.x, size.y) * 0.32
	draw_set_transform(size / 2)
	match picture:
		"sound":
			_draw_speaker(unit)
		"map":
			_draw_map(unit)
		"help":
			_draw_question(unit)
		"settings":
			_draw_gear(unit)
		"size":
			_draw_size(unit)
		"undo":
			_draw_undo(unit)

func _draw_speaker(unit: float) -> void:
	var color := COLOR if button_pressed else COLOR.darkened(0.35)
	_shape([Vector2(-0.95, -0.34), Vector2(-0.5, -0.34), Vector2(0.02, -0.82), Vector2(0.02, 0.82),
		Vector2(-0.5, 0.34), Vector2(-0.95, 0.34)], unit, color)
	for r in [0.42, 0.82]:
		draw_arc(Vector2(0.12, 0) * unit, r * unit, -PI / 4, PI / 4, 16, color, 0.17 * unit, true)
	if not button_pressed:
		draw_line(Vector2(-0.95, 0.95) * unit, Vector2(0.95, -0.95) * unit, SLASH, 0.24 * unit, true)

func _draw_question(unit: float) -> void:
	var line := PackedVector2Array()
	for n in range(17):
		line.append((Vector2(0, -0.42) + Vector2.from_angle(PI + n * PI * 1.42 / 16) * 0.46) * unit)
	line.append(Vector2(0, 0.22) * unit)
	line.append(Vector2(0, 0.42) * unit)
	draw_polyline(line, COLOR, 0.24 * unit, true)
	draw_circle(Vector2(0, 0.82) * unit, 0.17 * unit, COLOR, true, -1.0, true)

func _draw_gear(unit: float) -> void:
	for n in range(8):
		var out := Vector2.from_angle(n * TAU / 8)
		draw_line(out * 0.5 * unit, out * 0.98 * unit, COLOR, 0.34 * unit, true)
	draw_arc(Vector2.ZERO, 0.52 * unit, 0, TAU, 32, COLOR, 0.4 * unit, true)

func _draw_size(unit: float) -> void:
	for way: float in [1.0, -1.0]:
		var corner := Vector2(0.9, -0.9) * way
		var middle := Vector2(0.16, -0.16) * way
		draw_line(corner * unit, middle * unit, COLOR, 0.2 * unit, true)
		# The arrowhead: at the corner, or at the middle once it's big.
		var tip := middle if button_pressed else corner
		var back := (0.62 if button_pressed else -0.62) * way
		draw_polyline(PackedVector2Array([(tip + Vector2(back, 0)) * unit, tip * unit, (tip + Vector2(0, -back)) * unit]),
			COLOR, 0.2 * unit, true)

func _draw_undo(unit: float) -> void:
	var color := COLOR.darkened(0.6) if disabled else COLOR
	# Most of a circle, running back to an arrowhead at its top left.
	draw_arc(Vector2(0.1, 0.12) * unit, 0.68 * unit, -PI * 0.72, PI * 0.72, 24, color, 0.22 * unit, true)
	_shape([Vector2(-0.98, -0.36), Vector2(-0.18, -0.92), Vector2(-0.1, 0.02)], unit, color)

func _draw_map(unit: float) -> void:
	# Three folded panels, a dotted trail and an X at the end of it.
	for n in range(3):
		var x := -1.0 + n * 0.667
		var left := 0.0 if n % 2 == 0 else 0.26
		var right := 0.26 - left
		_shape([Vector2(x, -0.95 + left), Vector2(x + 0.667, -0.95 + right),
			Vector2(x + 0.667, 0.7 + right), Vector2(x, 0.7 + left)], unit, PAPER if n % 2 == 0 else PAPER.darkened(0.2))
	for at in [Vector2(-0.7, 0.45), Vector2(-0.45, 0.15), Vector2(-0.12, 0.12), Vector2(0.14, 0.3)]:
		draw_circle(at * unit, 0.1 * unit, Color(0.4, 0.28, 0.2), true, -1.0, true)
	for way: float in [1.0, -1.0]:
		draw_line(Vector2(0.4, -0.42 * way - 0.12) * unit, Vector2(0.85, 0.2 * way - 0.12) * unit, SLASH.darkened(0.15), 0.18 * unit, true)

func _shape(points: Array, unit: float, color: Color) -> void:
	var scaled := PackedVector2Array(points.map(func(p): return p * unit))
	draw_colored_polygon(scaled, color)
	# Filled polygons have hard edges; a thin smooth outline hides them.
	scaled.append(scaled[0])
	draw_polyline(scaled, color, 1.0, true)
