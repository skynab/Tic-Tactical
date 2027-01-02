extends Control

# The run's road, drawn as a map: it climbs from the first fight at the bottom
# to the boss at the top, with a MapIcon for every stop and a dotted path
# between them. The way you've come is a solid line. RunController puts it in
# the map screen; the road itself is RunState's `map`.

# You picked stop `index` at the fork you're standing at.
signal stop_pressed(index: int)

const MapIconScript = preload("res://MapIcon.gd")
const PATH_AHEAD := Color(0.46, 0.46, 0.56)
const PATH_MISSED := Color(0.27, 0.27, 0.33)
const LABEL_WIDTH := 190.0
# Kept clear on the right, for the names beside the last lane.
const NAME_ROOM := 44.0

# Every stop, one Array of icons per layer of the map from `first` on.
var stops: Array = []
# The bottom layer shown (RunState.road_start).
var first := 0
var _run: RunState
# A stop -> the Label naming it.
var _names: Dictionary = {}
# The lanes of each layer still in play (RunState.road).
var lanes: Array = []

func setup(run: RunState, choosing: bool, icon_px: int, step: float, text_px: int) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_run = run
	stops = []
	_names = {}
	lanes = run.road()
	var small_px := maxi(13, int(text_px * 0.85))
	first = run.road_start()
	custom_minimum_size.y = step * (run.map.size() - first)
	for i in range(first, run.map.size()):
		var layer: Dictionary = run.map[i]
		var icons: Array = []
		if String(layer["kind"]) == "fight" and layer.has("rivals"):
			var k := int(layer["round"])
			for j in range(layer["rivals"].size()):
				var state := "ahead"
				if not lanes[i].has(j):
					state = "missed"
				elif k < run.round_index:
					state = "done"
				elif i == run.layer:
					state = "here"
				var rival: Dictionary = RunState.RIVALS[layer["rivals"][j]]
				var icon := _add_stop("fight", state, icon_px, "%s\n%s" % [
					run.round_title(k), Lang.t("%s: %s", [rival["name"], rival["text"]])])
				icon.portrait = layer["rivals"][j]
				icons.append(icon)
				_add_name(icon, Lang.t(rival["name"]).trim_prefix("The "), state, small_px)
		elif String(layer["kind"]) == "fight":
			var k := int(layer["round"])
			var boss := RunState.is_boss_round(k)
			var state := "ahead"
			if k < run.round_index:
				state = "done"
			elif i == run.layer:
				state = "here"
			var title := String(run.round_spec(k)["name"])
			var icon := _add_stop("boss" if boss else "fight", state, icon_px, run.round_title(k))
			if boss:
				icon.portrait = String(run.round_spec(k)["icon"])
			icons.append(icon)
			_add_name(icon, title.trim_prefix("Boss: "), state, text_px)
		else:
			var picked := int(layer["picked"])
			var nodes: Array = layer["nodes"]
			for j in range(nodes.size()):
				var state := "ahead"
				if j == picked:
					state = "here" if i == run.layer else "done"
				elif not lanes[i].has(j):
					state = "missed"
				elif choosing and i == run.layer:
					state = "open"
				var icon := _add_stop(String(nodes[j]["type"]), state, icon_px, RunState.node_label(nodes[j]))
				if state == "open":
					icon.name = "MapStop%d" % j
					icon.pressed.connect(func(): stop_pressed.emit(j))
				icons.append(icon)
		stops.append(icons)
	_place()

# Write a fight's name beside it: the round's, or the rival's in its lane.
func _add_name(icon: Button, text: String, state: String, px: int) -> void:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(LABEL_WIDTH, icon.custom_minimum_size.y)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", MapIconScript.GOLD if state == "here"
		else Color(0.55, 0.55, 0.62) if state == "done"
		else Color(0.4, 0.4, 0.46) if state == "missed" else Color(0.86, 0.86, 0.92))
	# The path passes behind the name.
	label.add_theme_color_override("font_outline_color", Color(0.11, 0.11, 0.15))
	label.add_theme_constant_override("outline_size", 8)
	add_child(label)
	_names[icon] = label

func _add_stop(kind: String, state: String, px: int, tip: String) -> Button:
	var icon := Button.new()
	icon.set_script(MapIconScript)
	icon.setup(kind, state, px, tip)
	add_child(icon)
	return icon

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place()

# The first fight and the bosses are in the middle and the lanes between them spread
# out across the road, all
# nudged off the grid a little (the same way every time for a given run) so it
# looks like a path and not a table.
func _place() -> void:
	if stops.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:road" % _run.run_seed)
	var step := size.y / stops.size()
	for i in range(stops.size()):
		var row: Array = stops[i]
		for j in range(row.size()):
			var icon: Button = row[j]
			var px: Vector2 = icon.custom_minimum_size
			var x := (size.x - NAME_ROOM) * ((j + 0.5) / row.size() + rng.randf_range(-0.03, 0.03))
			var slack := maxf(0.0, step - px.y - 6.0) / 2
			var y := size.y - step * (i + 0.5) + rng.randf_range(-slack, slack)
			icon.position = Vector2(x, y) - px / 2
			if _names.has(icon):
				_names[icon].position = icon.position + Vector2(px.x + 8, 0)
	queue_redraw()

func _draw() -> void:
	for i in range(stops.size() - 1):
		for a in range(stops[i].size()):
			for b in range(stops[i + 1].size()):
				if _leads_on(i, a, b):
					_draw_path(stops[i][a], stops[i + 1][b])

# Whether there's a path from stop `a` of row `i` to stop `b` of the next.
func _leads_on(i: int, a: int, b: int) -> bool:
	var next: Dictionary = _run.map[first + i + 1]
	if next.has("from"):
		return next["from"][a].has(b)
	return a == b or not next.has("rivals")

func _draw_path(from: Button, to: Button) -> void:
	var a := from.position + from.size / 2
	var b := to.position + to.size / 2
	var along := (b - a).normalized()
	a += along * (from.size.x / 2 + 5)
	b -= along * (to.size.x / 2 + 5)
	if from.state == "done" and to.state in ["done", "here"]:
		draw_line(a, b, MapIconScript.GOLD.darkened(0.15), 4.0, true)
		return
	var color := PATH_AHEAD
	if "missed" in [from.state, to.state]:
		color = PATH_MISSED
	elif to.state == "open":
		color = MapIconScript.GOLD
	var dots := maxi(2, int(a.distance_to(b) / 11.0))
	for n in range(dots + 1):
		draw_circle(a.lerp(b, float(n) / dots), 2.4, color, true, -1.0, true)
