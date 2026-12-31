extends Button

# One stop on the run's map, as a picture: crossed swords for a fight, a
# horned skull for an elite, a crown for the boss, a coin bag for a shop, a
# question mark for an event and a campfire for a rest. MapRoad lays these out
# along the road, and the map's legend uses them too (`plain`: no disc).
#
# A Button for its clicks, hover and tooltip; everything you see is _draw().

const COLORS := {
	"fight": Color(0.82, 0.85, 0.95),
	"elite": Color(1.0, 0.42, 0.4),
	"boss": Color(0.95, 0.6, 0.9),
	"shop": Color(1.0, 0.82, 0.35),
	"event": Color(0.5, 0.88, 0.75),
	"rest": Color(1.0, 0.62, 0.3),
}
const GOLD := Color(1.0, 0.85, 0.35)
const DISC := Color(0.17, 0.17, 0.23)
const DONE := Color(0.45, 0.85, 0.5)
const WOOD := Color(0.62, 0.42, 0.28)

var kind := "fight"
# Where the road is: "ahead", "here" (you're on it), "open" (you can pick it),
# "done" (you've been) or "missed" (you went another way).
var state := "ahead"
var plain := false
# Whose face to show instead: a rival or boss in RunIcon, or "".
var portrait := ""
var _time := 0.0
# Pictures are drawn on a -1..1 square; this is its half width in pixels.
var _unit := 1.0

func setup(p_kind: String, p_state: String, px: float, tip: String, p_plain := false) -> void:
	kind = p_kind
	state = p_state
	plain = p_plain
	tooltip_text = tip
	custom_minimum_size = Vector2(px, px)
	size = custom_minimum_size
	disabled = state != "open"
	focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	for look in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(look, StyleBoxEmpty.new())
	if state == "open":
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_process(state == "open")
	queue_redraw()

# The stops you can pick breathe, so they stand out from the rest of the road.
func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()

func _draw() -> void:
	var center := size / 2
	var r := minf(size.x, size.y) / 2
	var color: Color = COLORS[kind]
	if state == "missed":
		color = Color(0.4, 0.4, 0.47)
	elif state == "done":
		color = color.darkened(0.3)
	if not plain:
		if state == "open" and not is_hovered():
			r *= 0.93 + 0.05 * sin(_time * 4.0)
		var lit := state in ["open", "here"]
		draw_circle(center, r, DISC.lightened(0.12) if state == "open" and is_hovered() else DISC, true, -1.0, true)
		draw_arc(center, r - 1.5, 0, TAU, 48, GOLD if lit else color.darkened(0.35), 3.0 if lit else 2.0, true)
	if has_focus(true):
		draw_arc(center, r + 4.0, 0, TAU, 48, Color.WHITE, 3.0, true)
	draw_set_transform(center)
	_unit = r * (1.0 if plain else 0.62)
	if portrait != "":
		var half := r * (1.0 if plain else 0.94)
		var tint := Color(0.42, 0.42, 0.48) if state == "missed" else Color(0.7, 0.7, 0.72) if state == "done" else Color.WHITE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		draw_texture_rect(RunIcon.texture_of(portrait), Rect2(-half, -half, 2 * half, 2 * half), false, tint)
		if not plain and state in ["open", "here"]:
			draw_arc(Vector2.ZERO, r - 1.5, 0, TAU, 48, GOLD, 3.0, true)
	else:
		_draw_kind(color)
	draw_set_transform(Vector2.ZERO)
	if state == "done":
		_draw_check(center + Vector2(r, r) * 0.68, r * 0.36)

func _draw_kind(color: Color) -> void:
	match kind:
		"fight":
			_draw_swords(color)
		"elite":
			_draw_skull(color)
		"boss":
			_draw_crown(color)
		"shop":
			_draw_bag(color)
		"event":
			_draw_question(color)
		"rest":
			_draw_campfire(color)

func _shape(points: Array, color: Color) -> void:
	var scaled := PackedVector2Array(points.map(func(p): return p * _unit))
	draw_colored_polygon(scaled, color)
	# Filled polygons have hard edges; a thin smooth outline hides them.
	scaled.append(scaled[0])
	draw_polyline(scaled, color, 1.0, true)

func _line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	draw_line(a * _unit, b * _unit, color, width * _unit, true)

func _dot(at: Vector2, r: float, color: Color) -> void:
	draw_circle(at * _unit, r * _unit, color, true, -1.0, true)

func _bow(at: Vector2, r: float, from: float, to: float, color: Color, width: float) -> void:
	draw_arc(at * _unit, r * _unit, from, to, 24, color, width * _unit, true)

func _draw_swords(color: Color) -> void:
	for side in [-1.0, 1.0]:
		var tip := Vector2(0.9 * side, -0.9)
		var guard := Vector2(-0.42 * side, 0.42)
		var along := (tip - guard).normalized()
		var across := along.orthogonal()
		_shape([tip, tip - along * 0.25 + across * 0.12, guard + across * 0.12,
			guard - across * 0.12, tip - along * 0.25 - across * 0.12], color)
		_line(guard - across * 0.36, guard + across * 0.36, color, 0.16)
		_line(guard, guard - along * 0.5, color.darkened(0.3), 0.18)

func _draw_skull(color: Color) -> void:
	for side in [-1.0, 1.0]:
		_shape([Vector2(0.28 * side, -0.5), Vector2(0.72 * side, -0.1),
			Vector2(0.98 * side, -0.55), Vector2(0.88 * side, -1.0), Vector2(0.68 * side, -0.62)], color)
	_dot(Vector2(0, -0.05), 0.66, color)
	_shape([Vector2(-0.38, 0.4), Vector2(0.38, 0.4), Vector2(0.3, 0.92), Vector2(-0.3, 0.92)], color)
	for side in [-1.0, 1.0]:
		_shape([Vector2(0.12 * side, 0.12), Vector2(0.5 * side, -0.2), Vector2(0.46 * side, 0.2)], DISC)
		_line(Vector2(0.11 * side, 0.62), Vector2(0.11 * side, 0.95), DISC, 0.08)
	_shape([Vector2(0, 0.26), Vector2(0.1, 0.44), Vector2(-0.1, 0.44)], DISC)

func _draw_crown(color: Color) -> void:
	_shape([Vector2(-0.8, 0.45), Vector2(-0.95, -0.5), Vector2(-0.42, -0.02), Vector2(0, -0.8),
		Vector2(0.42, -0.02), Vector2(0.95, -0.5), Vector2(0.8, 0.45)], color)
	_shape([Vector2(-0.8, 0.56), Vector2(0.8, 0.56), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)], color)
	for at in [Vector2(-0.95, -0.55), Vector2(0, -0.85), Vector2(0.95, -0.55)]:
		_dot(at, 0.14, color)

func _draw_bag(color: Color) -> void:
	_shape([Vector2(-0.3, -0.42), Vector2(-0.5, -0.92), Vector2(-0.15, -0.76), Vector2(0.15, -0.76),
		Vector2(0.5, -0.92), Vector2(0.3, -0.42)], color)
	_shape([Vector2(-0.28, -0.36), Vector2(0.28, -0.36), Vector2(0.68, 0.12), Vector2(0.8, 0.52),
		Vector2(0.6, 0.86), Vector2(-0.6, 0.86), Vector2(-0.8, 0.52), Vector2(-0.68, 0.12)], color)
	_line(Vector2(-0.36, -0.39), Vector2(0.36, -0.39), WOOD, 0.13)
	_dot(Vector2(0, 0.32), 0.3, DISC)
	_dot(Vector2(0, 0.32), 0.18, color)

func _draw_question(color: Color) -> void:
	_bow(Vector2(0, -0.4), 0.42, -PI, PI * 0.42, color, 0.26)
	_line(Vector2(0.13, -0.04), Vector2(0, 0.38), color, 0.26)
	_dot(Vector2(0, 0.74), 0.17, color)

func _draw_campfire(color: Color) -> void:
	var wood := WOOD if state != "missed" else color.darkened(0.3)
	_line(Vector2(-0.8, 0.88), Vector2(0.8, 0.52), wood, 0.22)
	_line(Vector2(-0.8, 0.52), Vector2(0.8, 0.88), wood, 0.22)
	_shape([Vector2(0.05, -1.0), Vector2(0.3, -0.5), Vector2(0.44, -0.62), Vector2(0.6, -0.05),
		Vector2(0.42, 0.42), Vector2(-0.42, 0.42), Vector2(-0.6, 0.0), Vector2(-0.42, -0.4), Vector2(-0.26, -0.24)], color)
	_shape([Vector2(0.03, -0.32), Vector2(0.28, 0.12), Vector2(0.18, 0.42), Vector2(-0.18, 0.42),
		Vector2(-0.28, 0.1)], color.lerp(Color(1.0, 0.95, 0.6), 0.6))

func _draw_check(at: Vector2, r: float) -> void:
	draw_circle(at, r, DONE, true, -1.0, true)
	draw_polyline(PackedVector2Array([at + Vector2(-0.45, 0.02) * r, at + Vector2(-0.1, 0.38) * r,
		at + Vector2(0.48, -0.36) * r]), Color(0.08, 0.14, 0.1), r * 0.26, true)
