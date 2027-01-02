class_name RunReadout
extends Node

# Everything that says how the game stands: what each side scores, the chips for
# the relics, curses and rules in force, the Rules and How to play screens, and
# the announcement as a round starts. The shapes panel, the rules and the help
# are free play's too.

var run_mode: RunController
var main: Main
# The run in progress, or null.
var run: RunState:
	get: return run_mode.run

var threat_portraits: HBoxContainer
var run_build: VBoxContainer
var run_chips: HFlowContainer
var rules_button: Button
var info_button: Button
var rules_dialog: AcceptDialog
var rules_box: VBoxContainer

# ---- What each side scores ----
# A panel that stays up all round: a row of diagrams for you and one for the
# computer. A warning screen also points out the computer's extra shapes (see
# RunState.computer_extra_shapes) when the round first starts.
var shapes_panel: PanelContainer
var you_shapes: HFlowContainer
var cpu_shapes: HFlowContainer
var threat_dialog: AcceptDialog
var threat_dialog_text: Label
var threat_dialog_shapes: HFlowContainer
var threat_dialog_rule: Label

const RULE_COLORS := {
	"Rival": Color(0.95, 0.6, 0.9),
	"Boss rule": Color(0.95, 0.6, 0.9),
	"Relic": Color(1.0, 0.85, 0.35),
	"Curse": Color(1.0, 0.45, 0.5),
	"Tile": Color(0.78, 0.78, 0.86),
	"Character": Color(0.4, 0.8, 1.0),
}
const NOTAKTO_RULES := "Both players place X, on any live board. Three in a row kills a board, and nobody can play there again. Whoever kills the last board loses."
const NOTAKTO_ARROW_RULES := " An arrow slides the marks on every live board one step. Marks pushed off a board are gone, and dead boards stay as they are."
const HELP := [
	["The goal", "Take turns placing marks. Make a shape that counts, such as three in a row, to win or to score its points. New Game sets which shapes count, and whether the first one wins or you play to a points target. Against the computer you can play either side, and you choose who goes first."],
	["Arrows", "Instead of placing, press an arrow beside the board to push every piece one step that way. Pieces pushed off the edge are gone. You only get a few, and an arrow usually takes your turn."],
	["★ squares", "Place on one to earn an extra arrow."],
	["Scoring again", "In a points game, a shape needs at least one mark that hasn't already scored that kind of shape. Sliding a finished shape along earns nothing. Point at a square or an arrow (on a touch screen, hold a finger on it) to see what it would score: what pays lights up with its points, and what doesn't turns grey and says why."],
	["Undo", "The curved arrow in the top right corner takes back your last move, along with the computer's reply. It's not there in runs or online."],
	["Special tiles", "Some boards have walls, pits, ice and more. More options in New Game lists what each one does."],
	["Notakto", "A game of its own, among the presets in New Game: both players place X, three in a row kills a board, and whoever kills the last board loses."],
	["Bonus powers", "Items such as Swap and Eraser are used on your turn, before you place. Press one above or beside the board, then pick its target. Powers that are always on just work."],
	["Runs", "Start Run is a climb against the computer. Win rounds to earn coins and rewards, choose your road on the map, and make your hearts last to the boss. Your run is saved as you play, so you can close the game and continue later."],
	["Settings", "The gear button has the sound, the speed of the animations and the computer, and high-contrast colors."],
	["Keyboard", "Arrow keys move around the board and Enter places a mark. Go past the edge to reach the arrow there, or hold Shift and press an arrow key to push the board right away. Ctrl+Z or U is undo, 1 to 9 use items, N is New Game, B makes the board bigger, M is the run's map, S is Settings and H is this help. Tab reaches the other buttons."],
	["Gamepad", "The D-pad or left stick moves around the board, and A places a mark. Push the right stick to push the board. X is undo, Y goes through your items, B puts one away, LB and RB reach the other buttons, Start is New Game and Back is the run's map."],
	["Online", "Open Online play, host a game and send the link to a friend."],
]
# What the panel shows for the free-play game, so it's only redone on a change.
var _free_shown := ""
# With no more shapes than this, there's room for their names.
const FREE_NAMES_MAX := 3
# The sizes the panel's shapes can be drawn at, largest first, as [diagram,
# text, space between shapes, whether there's a caption]. It takes the first
# that gets everything on one line. The largest is for a wide screen, and the
# smallest are for a phone: a side panel has height to spare for a second line.
const SHAPE_SIZES := [[30, 17, 12, true], [26, 17, 10, true], [24, 15, 8, true], [22, 14, 6, true],
	[22, 13, 6, false], [20, 13, 4, false]]
# Between your shapes and the computer's when they share a line.
const SIDES_GAP := 18
const CAPTION_WIDTH := 42

# Called from RunController's setup. The panels are in Main's layout, and the dialogs
# on the RunMode node.
func setup(controller: RunController) -> void:
	run_mode = controller
	main = controller.main
	run_build = main.get_node("VBox/RunBuild")
	run_chips = main.get_node("VBox/RunBuild/RunChips")
	rules_button = main.get_node("VBox/RunRow/RunRulesButton")
	rules_button.pressed.connect(_show_rules)
	info_button = main.get_node("VBox/RunRow/RunInfoButton")
	info_button.pressed.connect(_on_info_pressed)
	rules_dialog = run_mode.get_node("RulesDialog")
	run_mode.get_node("RulesDialog/RulesScroll").add_child(TouchScroll.new())
	rules_box = run_mode.get_node("RulesDialog/RulesScroll/RulesBox")
	shapes_panel = main.get_node("VBox/RunShapes")
	you_shapes = main.get_node("VBox/RunShapes/Sides/YouRow/Shapes")
	cpu_shapes = main.get_node("VBox/RunShapes/Sides/CpuRow/Shapes")
	var shapes_style := StyleBoxFlat.new()
	shapes_style.bg_color = Color(0.15, 0.15, 0.2)
	shapes_style.border_color = Color(0.34, 0.34, 0.44)
	shapes_style.set_border_width_all(1)
	shapes_style.set_corner_radius_all(10)
	shapes_panel.add_theme_stylebox_override("panel", shapes_style)
	shapes_panel.gui_input.connect(_on_shapes_panel_input)
	shapes_panel.tooltip_text = "Click for the names and rules"
	threat_dialog = run_mode.get_node("ThreatDialog")
	threat_dialog_text = run_mode.get_node("ThreatDialog/ThreatDialogBox/ThreatDialogText")
	threat_dialog_shapes = run_mode.get_node("ThreatDialog/ThreatDialogBox/ThreatDialogShapes")
	threat_dialog_rule = run_mode.get_node("ThreatDialog/ThreatDialogBox/ThreatDialogRule")
	threat_portraits = HBoxContainer.new()
	threat_portraits.alignment = BoxContainer.ALIGNMENT_CENTER
	threat_portraits.add_theme_constant_override("separation", 16)
	run_mode.get_node("ThreatDialog/ThreatDialogBox").add_child(threat_portraits)
	run_mode.get_node("ThreatDialog/ThreatDialogBox").move_child(threat_portraits, 0)

# ---- Showing it or not ----

# Show the readout and what each side scores, or not: as the player last chose,
# or if they haven't, the readout only when there's `room`.
func show_info(room: bool) -> void:
	var choice := run_mode.profile.run_info
	run_build.visible = run != null and (choice == "show" or choice == "" and room)
	shapes_panel.visible = choice != "hide" if run != null else room
	info_button.text = "Hide info" if run_build.visible else "Show info"

func _on_info_pressed() -> void:
	run_mode.profile.run_info = "hide" if run_build.visible else "show"
	run_mode.profile.save()
	show_info(true)
	main.layout.queue_fit()

# ---- What's in force this round ----

# Everything bending the rules right now, as {"group", "name", "text", "icon"}:
# the rival, boss rule, relics, curses, who you are, and each kind of tile on the board. Gaps
# are left out: they're just the board's shape.
func rule_entries() -> Array:
	var out: Array = []
	if run == null:
		return out
	if run_mode.rival != "":
		out.append(_rule_entry("Rival", run_mode.rival, RunState.RIVALS[run_mode.rival]))
	if run_mode.boss_rule != "":
		out.append(_rule_entry("Boss rule", run_mode.boss_rule, RunState.BOSS_RULES[run_mode.boss_rule]))
	for id in run.relics:
		out.append(_rule_entry("Relic", id, RunState.RELICS[id]))
	for id in run.curses:
		out.append(_rule_entry("Curse", id, RunState.CURSES[id]))
	if run.character != "novice":
		out.append(_rule_entry("Character", run.character, RunState.CHARACTERS[run.character]))
	out.append_array(_tile_entries())
	return out

# One entry for each kind of tile on the board.
func _tile_entries() -> Array:
	var out: Array = []
	var seen: Array = []
	for t in main.tiles:
		var kind := String(t)
		if kind != "" and kind != GameLogic.TILE_VOID and not seen.has(kind):
			seen.append(kind)
			out.append({"group": "Tile", "name": GameLogic.TILE_NAMES[kind], "text": GameLogic.TILE_TEXT[kind]})
	return out

func _rule_entry(group: String, id: String, info: Dictionary) -> Dictionary:
	return {"group": group, "name": info["name"], "text": info["text"], "icon": id}

# One small button per rule in force: hover it or press it to see what it does.
func _fill_chips() -> void:
	if run_chips == null:
		return
	_clear(run_chips)
	for entry in rule_entries():
		var chip := _make_chip(entry)
		chip.pressed.connect(_show_rule.bind(entry))
		run_chips.add_child(chip)

func _make_chip(entry: Dictionary) -> Button:
	var color: Color = RULE_COLORS[entry["group"]]
	var chip := Button.new()
	chip.text = entry["name"]
	chip.tooltip_text = Lang.t("%s: %s", [entry["group"], entry["text"]])
	if entry.has("icon"):
		RunIcon.put_on(chip, entry["icon"], 24)
	chip.focus_mode = Control.FOCUS_NONE
	chip.add_theme_font_size_override("font_size", main.layout.text_px(16) if main.layout != null else 16)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		chip.add_theme_color_override(state, color)
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(color, 0.22 if state != "normal" else 0.08)
		style.border_color = Color(color, 0.6)
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(5)
		style.content_margin_left = 10
		style.content_margin_right = 10
		chip.add_theme_stylebox_override(state, style)
	return chip

func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()

# Just the one rule, from its chip.
func _show_rule(entry: Dictionary) -> void:
	_clear(rules_box)
	rules_dialog.title = Lang.t("%s: %s", [entry["group"], entry["name"]])
	if entry.has("icon"):
		rules_box.add_child(RunIcon.make(entry["icon"], 88))
	_add_rules_text(entry["text"], 19)
	main.layout.popup(rules_dialog)

# Everything about the round: how it's won, what each side scores, and what
# every rule in force does.
func _show_rules() -> void:
	if run == null:
		_show_free_rules()
		return
	_clear(rules_box)
	rules_dialog.title = "Rules this round"
	var spec: Dictionary = run.current_round()
	var goal := "The first shape completed wins." if run_mode.boss_rule == "sudden_death" else Lang.t("%s.", RunState.target_text(spec))
	_add_rules_text(Lang.t("%s A line is %d in a row.", [goal, main.win_length]), 18)
	for side in [
			["You score", run.player_shape_config(spec), false],
			["The computer scores", run.computer_shape_config(spec), true]]:
		_add_rules_text(side[0], 19, Main.CellScript.color_o if side[2] else Main.CellScript.color_x)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 18)
		flow.add_theme_constant_override("v_separation", 8)
		rules_box.add_child(flow)
		_fill_shapes(flow, _shape_points(side[1]), 36, 17, side[2])
	_add_paid_shapes()
	for entry in rule_entries():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		rules_box.add_child(line)
		if entry.has("icon"):
			line.add_child(RunIcon.make(entry["icon"], 44))
		var pair := VBoxContainer.new()
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair.add_theme_constant_override("separation", 0)
		line.add_child(pair)
		_add_rules_text(Lang.t("%s: %s", [entry["group"], entry["name"]]), 18, RULE_COLORS[entry["group"]], pair)
		_add_rules_text(entry["text"], 17, Color.WHITE, pair)
	_add_rules_text(run_mode.run_seed_label.text, 16, Color(0.74, 0.74, 0.82))
	main.layout.popup(rules_dialog)

# The same for a free-play game: how it's won, its shapes by name, and what its
# tiles and always-on powers do.
func _show_free_rules() -> void:
	_clear(rules_box)
	rules_dialog.title = "Rules of this game"
	var scored: bool = main.win_mode == Main.WinMode.POINTS
	_add_rules_text(Lang.t(NOTAKTO_RULES) + (Lang.t(NOTAKTO_ARROW_RULES) if main.has_arrows() else "") if main.is_notakto()
		else Lang.t("First to %d points wins. Both players score these:", main.points_target) if scored
		else "The first player to make any of these wins:", 18)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 8)
	rules_box.add_child(flow)
	var points := _free_points()
	_fill_shapes(flow, points, 36, 17, false)
	_name_free_shapes(flow, points, scored, true)
	_add_paid_shapes()
	var entries := _tile_entries()
	for id in main.powers:
		if RunState.RELICS.has(id):
			entries.append({"group": "Relic", "name": RunState.RELICS[id]["name"], "text": RunItems.power_text(id)})
	for entry in entries:
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		rules_box.add_child(pair)
		_add_rules_text(entry["name"], 18, RULE_COLORS[entry["group"]], pair)
		_add_rules_text(entry["text"], 17, Color.WHITE, pair)
	main.layout.popup(rules_dialog)

# In Rules: each shape that has paid this round, on a little board where it was
# made.
func _add_paid_shapes() -> void:
	if main.win_mode != Main.WinMode.POINTS:
		return
	for player in [1, 2]:
		var paid: Array = main.paid_shapes.filter(func(shape): return int(shape["player"]) == player)
		if paid.is_empty():
			continue
		_add_rules_text(Lang.t("%s: %d points so far, from", [main.player_name(player), main.round_points[player]]), 18,
			Main.CellScript.color_x if player == 1 else Main.CellScript.color_o)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 18)
		flow.add_theme_constant_override("v_separation", 8)
		rules_box.add_child(flow)
		for shape in paid:
			var entry := HBoxContainer.new()
			entry.add_theme_constant_override("separation", 8)
			var board := Control.new()
			board.set_script(RunController.PatternIconScript)
			board.custom_minimum_size = Vector2(60, 60)
			board.for_cpu = player == 2
			entry.add_child(board)
			board.setup(main.grid_cols, main.grid_rows, shape["at"])
			var label := Label.new()
			label.text = Lang.t("%s\n+%d", [shape["name"], shape["points"]])
			label.add_theme_font_size_override("font_size", main.layout.text_px(16))
			entry.add_child(label)
			flow.add_child(entry)

# The ? button: how the game works, in short.
func show_help() -> void:
	_clear(rules_box)
	rules_dialog.title = "How to play"
	if main.tutorial.can_start():
		var play := Button.new()
		play.name = "TutorialButton"
		play.text = "Play the tutorial"
		play.custom_minimum_size.y = ScreenLayout.TOUCH_HEIGHT
		play.pressed.connect(func():
			rules_dialog.hide()
			main.tutorial.start())
		rules_box.add_child(play)
	for part in HELP:
		if part[0] == "Keyboard" and main.layout.compact:
			continue
		if part[0] == "Gamepad" and main.layout.compact and Input.get_connected_joypads().is_empty():
			continue
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		rules_box.add_child(pair)
		_add_rules_text(part[0], 19, Main.CellScript.color_x, pair)
		_add_rules_text(part[1], 17, Color.WHITE, pair)
	main.layout.popup(rules_dialog)

func _add_rules_text(text: String, px: int, color: Color = Color.WHITE, into: Container = rules_box) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 460 if main.layout.compact else 560
	if into != rules_box:
		# Beside its picture.
		label.custom_minimum_size.x -= 56
	label.add_theme_font_size_override("font_size", main.layout.text_px(px))
	label.add_theme_color_override("font_color", color)
	into.add_child(label)

# ---- What each side scores ----

func _update_shapes_panel() -> void:
	if run != null:
		var spec: Dictionary = run.current_round()
		var yours := _shape_points(run.player_shape_config(spec))
		var theirs := _shape_points(run.computer_shape_config(spec))
		_set_shapes_caption("You", Main.CellScript.color_x)
		cpu_shapes.get_parent().visible = true
		_free_shown = ""
		_lay_out_shapes(func(icon_px: int, text_px: int):
			_fill_shapes(you_shapes, yours, icon_px, text_px, false, false)
			_fill_shapes(cpu_shapes, theirs, icon_px, text_px, true, false))
	else:
		update_free_shapes()
	show_info(main.layout == null or not main.layout.build_folded)

# The same panel in free play: one row, since both sides score the same shapes.
# When the first shape made wins, what they're worth makes no difference, so
# it gives their names instead.
func update_free_shapes() -> void:
	if run != null or shapes_panel == null:
		return
	var points := _free_points()
	var compact: bool = main.layout != null and main.layout.compact
	var shown := str([points, main.win_mode, main.win_length, compact])
	if shown == _free_shown:
		return
	_free_shown = shown
	_set_shapes_caption("Avoid" if main.is_notakto() else "Shapes", Color(0.75, 0.75, 0.82))
	cpu_shapes.get_parent().visible = false
	var scored: bool = main.win_mode == Main.WinMode.POINTS
	_lay_out_shapes(func(icon_px: int, text_px: int):
		_fill_shapes(you_shapes, points, icon_px, text_px, false, false)
		_name_free_shapes(you_shapes, points, scored, not scored and points.size() <= FREE_NAMES_MAX))
	if main.layout != null:
		main.layout.queue_fit()

# Draw the panel's shapes with `fill` (which takes the diagrams' size and the
# text's), as large as gets them all on one line, a run's two sides next to each
# other. When even the smallest doesn't, each side has a line of its own, and one
# too long for that wraps.
func _lay_out_shapes(fill: Callable) -> void:
	var compact: bool = main.layout != null and main.layout.compact
	var style := shapes_panel.get_theme_stylebox("panel")
	style.set_content_margin_all(4 if compact else 8)
	var room: float = (ScreenLayout.COMPACT_SIZE.x - 2 * ScreenLayout.MARGIN if compact else ScreenLayout.SIDE_WIDTH) \
		- style.get_minimum_size().x
	var sides: BoxContainer = you_shapes.get_parent().get_parent()
	var flows := [you_shapes, cpu_shapes].filter(func(flow): return flow.get_parent().visible)
	var sizes := SHAPE_SIZES.slice(1) if compact else SHAPE_SIZES.slice(0, 4)
	for apart in [false, true] if flows.size() > 1 else [false]:
		sides.vertical = apart
		sides.add_theme_constant_override("separation", 4 if apart else SIDES_GAP)
		for size in sizes:
			var widths := _size_shapes(fill, size, flows, apart)
			var longest: float = widths.max() if apart else widths.reduce(func(a, b): return a + b) + SIDES_GAP * (flows.size() - 1)
			if longest <= room:
				_center_shapes(flows, room, apart)
				return
	sides.vertical = true
	_size_shapes(fill, sizes[-1], flows, true)
	_center_shapes(flows, room, true)

# Draw the shapes at one of SHAPE_SIZES. Returns how wide each side then is on
# one line, its caption included.
func _size_shapes(fill: Callable, size: Array, flows: Array, apart: bool) -> Array:
	fill.call(size[0], size[1])
	var widths: Array = []
	for flow in flows:
		flow.add_theme_constant_override("h_separation", size[2])
		var caption: Label = flow.get_parent().get_node("Caption")
		caption.visible = size[3]
		caption.custom_minimum_size.x = CAPTION_WIDTH if apart else 0
		var width: float = size[2] * maxi(0, flow.get_child_count() - 1)
		for entry in flow.get_children():
			width += entry.get_combined_minimum_size().x
		widths.append(width + _caption_width(flow))
	return widths

func _caption_width(flow: Control) -> float:
	var caption: Label = flow.get_parent().get_node("Caption")
	if not caption.visible:
		return 0.0
	return caption.get_combined_minimum_size().x + flow.get_parent().get_theme_constant("separation")

# Center the panel's lines, captions included. When the sides are on lines of
# their own (`apart`) both get the width the longer needs, so they still line up.
func _center_shapes(flows: Array, room: float, apart: bool) -> void:
	var needed: Array = []
	for flow in flows:
		# The longest line there will be, wrapping as the row does.
		var longest := 0.0
		var line := 0.0
		for entry in flow.get_children():
			var width: float = entry.get_combined_minimum_size().x
			var longer: float = line + flow.get_theme_constant("h_separation") + width if line > 0.0 else width
			line = longer if longer <= room - _caption_width(flow) else width
			longest = maxf(longest, line)
		needed.append(ceilf(longest))
	for i in range(flows.size()):
		flows[i].get_parent().alignment = BoxContainer.ALIGNMENT_CENTER
		flows[i].size_flags_horizontal = Control.SIZE_FILL
		flows[i].custom_minimum_size.x = needed.max() if apart else needed[i]
	(you_shapes.get_parent().get_parent() as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER

# Put free play's words on the shapes _fill_shapes has laid out in `into`: what
# each pays if that counts (`scored`), and its name if there's room (`names`).
func _name_free_shapes(into: Container, points: Dictionary, scored: bool, names: bool) -> void:
	var kinds: Array = points.keys()
	for i in range(kinds.size()):
		var title := Lang.t("%d in a row", main.win_length) if kinds[i] == GameLogic.KIND_LINE \
			else Lang.t(GameLogic.KIND_NAMES[kinds[i]])
		var worth := "+%d" % int(points[kinds[i]]) if scored else ""
		var entry := into.get_child(i)
		entry.tooltip_text = "%s %s" % [title, worth] if scored else title
		var label: Label = entry.get_child(1)
		label.text = ("%s %s" % [title if names else "", worth]).strip_edges()
		label.visible = label.text != ""

# The shapes that count in the free-play game and can be made on its board.
func _free_points() -> Dictionary:
	var on: Dictionary = {}
	for pattern in main.win_patterns:
		var kind := String(pattern["kind"])
		if not on.has(kind) and main.pattern_config.has(kind):
			on[kind] = main.pattern_config[kind]
	return _shape_points(on)

func _set_shapes_caption(text: String, color: Color) -> void:
	var caption: Label = you_shapes.get_parent().get_node("Caption")
	caption.text = text
	caption.visible = true
	caption.add_theme_color_override("font_color", color)

# A side's shape config as kind -> points, always in the same order, so your
# shapes and the computer's are easy to compare.
func _shape_points(config: Dictionary) -> Dictionary:
	var points: Dictionary = {}
	for kind in Main.PATTERN_DIAGRAMS:
		if config.has(kind):
			points[kind] = int(config[kind]["points"])
	return points

func _on_shapes_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_show_rules()

# One diagram, name and value per shape in `shapes` (kind -> points), in the
# computer's color or yours. Without `names` there's just the diagram and
# value; `notes` adds a line under each saying whose shape it is.
func _fill_shapes(into: Container, shapes: Dictionary, icon_px: int, text_size: int, cpu: bool, names: bool = true, notes: bool = false) -> void:
	for child in into.get_children():
		into.remove_child(child)
		child.queue_free()
	var copied: String = run.copied_shape(run.current_round()) if run != null else ""
	for kind in shapes:
		var entry := HBoxContainer.new()
		entry.add_theme_constant_override("separation", 8 if names else 5)
		entry.tooltip_text = Lang.t("%s: %d", [GameLogic.KIND_NAMES[kind], int(shapes[kind])])
		var icon := Control.new()
		icon.set_script(RunController.PatternIconScript)
		icon.custom_minimum_size = Vector2(icon_px, icon_px)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.for_cpu = cpu
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_child(icon)
		icon.setup(3, 3, Main.PATTERN_DIAGRAMS[kind])
		var label := Label.new()
		label.text = Lang.t("%s +%d", [GameLogic.KIND_NAMES[kind], int(shapes[kind])]) if names else "+%d" % int(shapes[kind])
		if notes:
			label.text += Lang.t("\nCopied from you") if kind == copied else Lang.t("\nOnly the computer")
		label.add_theme_font_size_override("font_size", main.layout.text_px(text_size) if main.layout != null else text_size)
		entry.add_child(label)
		into.add_child(entry)

# The announcement as a round starts: the computer's extra ways to score, and
# its rival's twist or the boss rule. Nothing to say when it has none.
func _show_threats() -> void:
	var spec: Dictionary = run.current_round()
	var extra: Dictionary = run.computer_extra_shapes(spec)
	var twists: Array = rule_entries().filter(func(entry): return entry["group"] in ["Rival", "Boss rule"])
	if extra.is_empty() and twists.is_empty() and RunState.computer_target(spec) == int(spec["target"]):
		return
	threat_dialog.title = String(spec["name"]) if run.in_elite else run.round_title(run.next_round())
	var goal := "Sudden Death: the first shape completed wins!" if run_mode.boss_rule == "sudden_death" \
		else Lang.t("%s.", RunState.target_text(spec))
	if not extra.is_empty():
		goal = Lang.t("Watch out! The computer has %s to score this round.\n%s", [
			"an extra way" if extra.size() == 1 else Lang.t("%d extra ways", extra.size()), goal])
	if RunState.head_marks_text(spec) != "":
		goal += "\n" + RunState.head_marks_text(spec)
	threat_dialog_text.text = goal
	# A long list goes two to a line on a phone, without the notes.
	var many := extra.size() > 2
	_fill_shapes(threat_dialog_shapes, extra, 52 if many else 72, 18, true, true, not many)
	threat_dialog_shapes.visible = not extra.is_empty()
	_show_portraits(spec, twists)
	var lines: Array = []
	for entry in twists:
		lines.append(Lang.t("%s: %s\n%s", [entry["group"], entry["name"], entry["text"]]))
	threat_dialog_rule.text = "\n\n".join(lines)
	threat_dialog_rule.visible = not lines.is_empty()
	main.layout.popup(threat_dialog)

# Who you're up against, at the top of the announcement: the rival, or the boss
# and the rule it brings.
func _show_portraits(spec: Dictionary, twists: Array) -> void:
	_clear(threat_portraits)
	if spec.has("icon"):
		threat_portraits.add_child(RunIcon.make(spec["icon"], 104))
	for entry in twists:
		threat_portraits.add_child(RunIcon.make(entry["icon"], 104 if entry["group"] == "Rival" else 60))
	threat_portraits.visible = threat_portraits.get_child_count() > 0
