extends Button

# A small corner button that's a picture instead of a word: the speaker that
# turns the sound on and off, with a red slash through it when it's off.

const COLOR := Color(0.82, 0.82, 0.9)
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

func _draw_speaker(unit: float) -> void:
	var color := COLOR if button_pressed else COLOR.darkened(0.35)
	_shape([Vector2(-0.95, -0.34), Vector2(-0.5, -0.34), Vector2(0.02, -0.82), Vector2(0.02, 0.82),
		Vector2(-0.5, 0.34), Vector2(-0.95, 0.34)], unit, color)
	for r in [0.42, 0.82]:
		draw_arc(Vector2(0.12, 0) * unit, r * unit, -PI / 4, PI / 4, 16, color, 0.17 * unit, true)
	if not button_pressed:
		draw_line(Vector2(-0.95, 0.95) * unit, Vector2(0.95, -0.95) * unit, SLASH, 0.24 * unit, true)

func _shape(points: Array, unit: float, color: Color) -> void:
	var scaled := PackedVector2Array(points.map(func(p): return p * unit))
	draw_colored_polygon(scaled, color)
	# Filled polygons have hard edges; a thin smooth outline hides them.
	scaled.append(scaled[0])
	draw_polyline(scaled, color, 1.0, true)
