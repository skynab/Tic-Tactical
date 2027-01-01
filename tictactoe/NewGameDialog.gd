class_name NewGameDialog
extends Node

# The New Game dialog: its controls, the presets that fill them in, and the
# warnings about settings that won't work. It starts as just a preset and an
# opponent, with the rest behind More options.
#
# The controls are the settings of the *next* game. Main reads them when one
# starts (Main._on_restart_pressed), and a run or an online host sets one up by
# filling them in (Main._apply_settings), so every game starts the same way.
# What's applied to the game on the board is kept in Main.

var main: Main

# The arrows the dialog had when Notakto was picked in it, or -1. Notakto starts
# from none.
var _arrows_aside := -1
var side_option: OptionButton
var starter_option: OptionButton
var opponent_option: OptionButton
var shift_limit_spin: SpinBox
var grid_size_option: OptionButton
var bonus_option: OptionButton
var arrows_end_turn_checkbox: CheckBox
var rebuilt_pays_checkbox: CheckBox
var win_mode_option: OptionButton
var points_target_spin: SpinBox
var points_target_label: Label
var notakto_boards_spin: SpinBox
var notakto_boards_label: Label
var pattern_warn_label: Label
# Per-pattern-kind dialog controls, keyed by GameLogic.KIND_*. Each entry is
# {"check": CheckBox, "points": SpinBox, "icon": PatternIcon} plus, for the
# edges kind, "count".
var pattern_controls: Dictionary = {}
# Tile kind -> the SpinBox for how many to scatter.
var tile_controls: Dictionary = {}
# The bonus power controls: item id -> SpinBox, relic id -> CheckBox.
var power_controls: Dictionary = {}
# Item or relic id -> the Label saying what it does.
var power_hints: Dictionary = {}
# Turns the New Game dialog to its page of powers and back.
var powers_button: Button
var preset_option: OptionButton
var preset_text: Label
# True while code is filling in the dialog, which then checks once at the end
# which preset it shows rather than at every control.
var _filling_dialog := false
var mnk_row: Container
var mnk_m_spin: SpinBox
var mnk_n_spin: SpinBox
var mnk_k_spin: SpinBox
# "New Game Settings" popup that holds all game-config controls. Opened by
# the New Game button; its OK button ("Start Game") confirms the settings
# and starts a fresh game via _on_restart_pressed.
var config_dialog: ConfirmationDialog
# How big the New Game dialog is on a wide screen: with every option showing,
# and with just the preset (which is as tall as it needs).
const CONFIG_SIZE := Vector2i(1160, 660)
const CONFIG_SIZE_PRESET := Vector2i(600, 0)
# The text and control height while it shows only the preset, and the space
# between the lines of its lists. The whole preset list still fits the screen.
const MENU_TEXT := 26
const MENU_HEIGHT := 60
const MENU_LIST_GAP := 14
var more_button: Button
var puzzles_button: Button

# A few words on each tile for the dialog; TILE_TEXT has the full version, on
# the tooltip.
const TILE_HINTS := {
	GameLogic.TILE_WALL: "stops slides",
	GameLogic.TILE_PIT: "swallows pieces",
	GameLogic.TILE_VOID: "no square",
	GameLogic.TILE_ICE: "slides go on",
	GameLogic.TILE_GOLD: "+1 per shape",
	GameLogic.TILE_TRAP: "costs a point",
	GameLogic.TILE_BOLT: "holds its piece",
	GameLogic.TILE_FIRE: "burns in 4 turns",
}
const MAX_TILES_EACH := 40
# The powers a run hands out as items and relics, offered here to both sides:
# how many of each item everyone starts with, and which relics are on.
const POWER_HINTS := {
	"eraser": "remove their mark",
	"double_move": "two marks at once",
	"rotate": "turn the board",
	"convert": "take their mark",
	"pin": "bolt your mark",
	"swap": "trade two marks",
	"nudge": "slide one line",
	"anchor": "bolts your 1st mark",
	"first_strike": "2 marks on turn 1",
	"momentum": "scoring arrows free",
	"star_seeker": "★ gives 2 arrows",
	"wraparound": "pieces wrap round",
}
const MAX_POWER_EACH := 9

const STAR_MODES := {"off": Main.BonusMode.OFF, "corners": Main.BonusMode.CORNERS, "random": Main.BonusMode.RANDOM}

# Wire up the dialog's controls, which are in Main.tscn. Main's _ready calls this.
func setup(board_owner: Main) -> void:
	main = board_owner
	# The New Game button opens the config dialog; pressing its OK button
	# ("Start Game") fires `confirmed`, which is what actually starts a
	# fresh game via Main._on_restart_pressed.
	main.get_node("VBox/ButtonRow/RestartButton").pressed.connect(_on_new_game_pressed)
	config_dialog = main.get_node("ConfigDialog")
	var box := config_dialog.get_node("ConfigScroll/ConfigBox")
	var left := box.get_node("Columns/Left")
	config_dialog.get_node("ConfigScroll").add_child(TouchScroll.new())
	config_dialog.confirmed.connect(_on_start_game_pressed)
	# If the user cancels (X button, Escape, or Cancel), re-sync the dialog's
	# controls to the currently-applied state so stray edits don't leak.
	config_dialog.canceled.connect(_sync_ui_to_applied_state)

	shift_limit_spin = left.get_node("ShiftLimitRow/ShiftLimitSpinBox")

	grid_size_option = left.get_node("GridSizeRow/GridSizeOption")
	grid_size_option.clear()
	grid_size_option.add_item("3x3", Main.GridMode.THREE)
	grid_size_option.add_item("4x4", Main.GridMode.FOUR)
	grid_size_option.add_item("MNK (custom)", Main.GridMode.MNK)
	# Default selection matches current grid_mode.
	grid_size_option.select(grid_size_option.get_item_index(main.grid_mode))
	grid_size_option.item_selected.connect(_on_grid_size_selected)

	mnk_row = left.get_node("MNKRow")
	mnk_m_spin = left.get_node("MNKRow/MSpin")
	mnk_n_spin = left.get_node("MNKRow/NSpin")
	mnk_k_spin = left.get_node("MNKRow/KSpin")
	_refresh_mnk_row_visibility()

	bonus_option = left.get_node("BonusRow/BonusOption")
	bonus_option.clear()
	bonus_option.add_item("Off", Main.BonusMode.OFF)
	bonus_option.add_item("Corners", Main.BonusMode.CORNERS)
	bonus_option.add_item("Random", Main.BonusMode.RANDOM)
	bonus_option.select(bonus_option.get_item_index(main.bonus_mode))

	arrows_end_turn_checkbox = left.get_node("ArrowsEndTurnRow/ArrowsEndTurnCheckBox")
	arrows_end_turn_checkbox.button_pressed = main.arrows_end_turn
	rebuilt_pays_checkbox = left.get_node("RebuiltPaysRow/RebuiltPaysCheckBox")
	rebuilt_pays_checkbox.button_pressed = main.rebuilt_pays

	opponent_option = box.get_node("TopRow/OpponentRow/OpponentOption")
	opponent_option.clear()
	opponent_option.add_item("Human (hot-seat)", Main.Opponent.HUMAN)
	opponent_option.add_item("Computer: Easy", Main.Opponent.EASY)
	opponent_option.add_item("Computer: Medium", Main.Opponent.MEDIUM)
	opponent_option.add_item("Computer: Hard", Main.Opponent.HARD)
	opponent_option.select(opponent_option.get_item_index(main.ai_level))
	side_option = left.get_node("SideRow/SideOption")
	starter_option = left.get_node("SideRow/StarterOption")
	for option in [side_option, starter_option]:
		option.clear()
		option.add_item("X", 1)
		option.add_item("O", 2)
	starter_option.add_item("Take turns", Main.TAKE_TURNS)
	side_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	starter_option.item_selected.connect(_on_pattern_control_changed.unbind(1))

	# Win-condition / scoring controls.
	win_mode_option = left.get_node("WinRuleRow/WinModeOption")
	win_mode_option.clear()
	win_mode_option.add_item("First win condition", Main.WinMode.FIRST)
	win_mode_option.add_item("Points target", Main.WinMode.POINTS)
	win_mode_option.add_item("Notakto", Main.WinMode.NOTAKTO)
	win_mode_option.select(win_mode_option.get_item_index(main.win_mode))
	win_mode_option.item_selected.connect(_on_win_mode_selected)
	points_target_label = left.get_node("WinRuleRow/PointsTargetLabel")
	points_target_spin = left.get_node("WinRuleRow/PointsTargetSpinBox")
	points_target_spin.value = float(main.points_target)
	notakto_boards_label = left.get_node("WinRuleRow/NotaktoBoardsLabel")
	notakto_boards_spin = left.get_node("WinRuleRow/NotaktoBoardsSpinBox")
	notakto_boards_spin.max_value = GameLogic.NOTAKTO_MAX_BOARDS
	pattern_warn_label = box.get_node("PatternWarnRow/PatternWarnLabel")

	var grid := box.get_node("Columns/Right/PatternGrid")
	pattern_controls = {
		GameLogic.KIND_LINE: {
			"check": grid.get_node("LineCheck"),
			"points": grid.get_node("LinePointsSpin"),
			"icon": grid.get_node("LineIcon"),
		},
		GameLogic.KIND_CORNERS: {
			"check": grid.get_node("CornersCheck"),
			"points": grid.get_node("CornersPointsSpin"),
			"icon": grid.get_node("CornersIcon"),
		},
		GameLogic.KIND_EDGES: {
			"check": grid.get_node("EdgesCheck"),
			"points": grid.get_node("EdgesPointsSpin"),
			"count": grid.get_node("EdgesExtra/EdgeCountSpin"),
			"icon": grid.get_node("EdgesIcon"),
		},
		GameLogic.KIND_SQUARE: {
			"check": grid.get_node("SquareCheck"),
			"points": grid.get_node("SquarePointsSpin"),
			"icon": grid.get_node("SquareIcon"),
		},
		GameLogic.KIND_DIAMOND: {
			"check": grid.get_node("DiamondCheck"),
			"points": grid.get_node("DiamondPointsSpin"),
			"icon": grid.get_node("DiamondIcon"),
		},
	}
	var reward_rows := {
		GameLogic.KIND_L: "L", GameLogic.KIND_T: "T", GameLogic.KIND_X: "X",
		GameLogic.KIND_RING: "Ring", GameLogic.KIND_KNIGHT: "Knight",
	}
	for kind in reward_rows:
		pattern_controls[kind] = {
			"check": grid.get_node(reward_rows[kind] + "Check"),
			"points": grid.get_node(reward_rows[kind] + "PointsSpin"),
			"icon": grid.get_node(reward_rows[kind] + "Icon"),
		}
	# Draw each condition's diagram once; the cells never change afterwards.
	for kind in pattern_controls:
		pattern_controls[kind]["icon"].setup(3, 3, Main.PATTERN_DIAGRAMS.get(kind, []))
	# Re-validate the dialog live so the warning line reacts as the user ticks
	# boxes, rather than only once they press Start Game.
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		controls["check"].toggled.connect(_on_pattern_control_changed.unbind(1))
		if controls.has("count"):
			controls["count"].value_changed.connect(_on_pattern_control_changed.unbind(1))
	_build_tile_controls()
	_build_power_controls()
	_setup_presets()
	_sync_ui_to_applied_state()

# ---------------------------------------------------------------------------
# Filling it in, and starting a game from it
# ---------------------------------------------------------------------------

# Start Game in the New Game dialog: play it, and remember it for next time.
# An online game isn't remembered, since it's never against the computer.
func _on_start_game_pressed() -> void:
	main._on_restart_pressed()
	if main.multiplayer_enabled or main.run_mode.is_active():
		return
	main.run_mode.profile.free_play = main._capture_settings()
	main.run_mode.profile.save()

# Show `settings` on the dialog's controls, without starting anything. The
# opponent, and who plays what, stay as they are if they don't say.
func _fill_dialog(settings: Dictionary) -> void:
	_filling_dialog = true
	_arrows_aside = -1
	grid_size_option.select(grid_size_option.get_item_index(int(settings["grid_mode"])))
	# M = rows, N = columns, as in _dialog_dims.
	mnk_m_spin.value = float(int(settings["rows"]))
	mnk_n_spin.value = float(int(settings["cols"]))
	mnk_k_spin.value = float(int(settings["k"]))
	shift_limit_spin.value = float(int(settings["max_shifts"]))
	bonus_option.select(bonus_option.get_item_index(int(settings["bonus_mode"])))
	arrows_end_turn_checkbox.button_pressed = bool(settings["arrows_end_turn"])
	# A run's rounds don't say: there, rebuilding always pays.
	rebuilt_pays_checkbox.button_pressed = bool(settings.get("rebuilt_pays", true))
	win_mode_option.select(win_mode_option.get_item_index(int(settings["win_mode"])))
	points_target_spin.value = float(int(settings["points_target"]))
	# Only free play's settings have this.
	notakto_boards_spin.value = float(int(settings.get("notakto_boards", 1)))
	_show_pattern_config(settings["pattern_config"])
	# A run's rounds don't list any: their terrain comes from the round.
	_show_tile_counts(settings.get("tiles", {}))
	# Nor powers: in a run those are yours to find.
	_show_powers(settings.get("powers", {}))
	if settings.has("ai_level"):
		opponent_option.select(opponent_option.get_item_index(int(settings["ai_level"])))
	if settings.has("your_side"):
		side_option.select(maxi(0, side_option.get_item_index(int(settings["your_side"]))))
	if settings.has("starter"):
		starter_option.select(maxi(0, starter_option.get_item_index(int(settings["starter"]))))
	_refresh_mnk_row_visibility()
	_filling_dialog = false
	_refresh_win_rule_visibility()

# ---------------------------------------------------------------------------
# What it's set to
# ---------------------------------------------------------------------------

# The board the dialog is set to, as (columns, rows, in a row).
func _dialog_dims() -> Vector3i:
	if _dialog_is_notakto():
		return Vector3i(GameLogic.notakto_cols(int(notakto_boards_spin.value)), 3, 3)
	match int(grid_size_option.get_selected_id()):
		Main.GridMode.THREE:
			return Vector3i(3, 3, 3)
		Main.GridMode.FOUR:
			return Vector3i(4, 4, 4)
	# M = rows, N = columns (matches the m,n,k-game convention on Wikipedia:
	# "played on an m-by-n board").
	var rows := int(mnk_m_spin.value)
	var cols := int(mnk_n_spin.value)
	# K can't exceed the longest dimension or there'd be no possible win.
	return Vector3i(cols, rows, mini(int(mnk_k_spin.value), maxi(cols, rows)))

func _dialog_is_notakto() -> bool:
	return win_mode_option != null and win_mode_option.get_selected_id() == Main.WinMode.NOTAKTO

# Notakto is played with lines alone. Clear whatever else the dialog asks for.
func _apply_notakto_limits() -> void:
	if not _dialog_is_notakto():
		return
	_filling_dialog = true
	bonus_option.select(bonus_option.get_item_index(Main.BonusMode.OFF))
	for kind in pattern_controls:
		pattern_controls[kind]["check"].button_pressed = kind == GameLogic.KIND_LINE
	_show_tile_counts({})
	_show_powers({})
	_filling_dialog = false

# ---------------------------------------------------------------------------
# Win-condition settings
# ---------------------------------------------------------------------------

# Push the applied pattern config back onto the dialog controls.
func _sync_pattern_controls_to_config() -> void:
	_show_pattern_config(main.pattern_config)

func _show_pattern_config(config: Dictionary) -> void:
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = config.get(kind, {})
		controls["check"].button_pressed = bool(entry.get("enabled", false))
		controls["points"].value = float(int(entry.get("points", 1)))
		if controls.has("count"):
			controls["count"].value = float(int(entry.get("count", 3)))
	_refresh_win_rule_visibility()

func _on_win_mode_selected(_index: int) -> void:
	# Leaving Notakto brings back the arrows, shapes and so on it cleared.
	if main.is_notakto() and not _dialog_is_notakto() and not main._before_notakto.is_empty():
		var settings := main._before_notakto.duplicate()
		settings["win_mode"] = win_mode_option.get_selected_id()
		settings.erase("ai_level")
		_fill_dialog(settings)
	elif _dialog_is_notakto() and _arrows_aside < 0 and not main.is_notakto():
		_arrows_aside = int(shift_limit_spin.value)
		shift_limit_spin.value = 0.0
	elif not _dialog_is_notakto() and _arrows_aside >= 0:
		shift_limit_spin.value = _arrows_aside
		_arrows_aside = -1
	_refresh_mnk_row_visibility()
	_refresh_win_rule_visibility()

func _on_pattern_control_changed() -> void:
	_refresh_win_rule_visibility()

# Grey out the points target when it doesn't apply, and surface any warning
# about the shapes the user has ticked. Runs live as the dialog is edited.
func _refresh_win_rule_visibility() -> void:
	if win_mode_option == null or _filling_dialog:
		return
	_refresh_preset()
	var points_active: bool = int(win_mode_option.get_selected_id()) == Main.WinMode.POINTS
	if points_target_spin != null:
		# Only editable when it applies, and never by a connected client —
		# rules belong to the host.
		points_target_spin.editable = points_active and not main._is_client_locked()
	if points_target_label != null:
		points_target_label.modulate = Color(1, 1, 1, 1.0 if points_active else 0.45)
	# Notakto has a number of boards where the others have a points target.
	var notakto := _dialog_is_notakto()
	points_target_label.visible = not notakto
	points_target_spin.visible = not notakto
	notakto_boards_label.visible = notakto
	notakto_boards_spin.visible = notakto
	# You only pick a side against the computer. In Notakto both sides play X.
	for option in [side_option, starter_option]:
		option.set_item_text(0, "Player 1" if notakto else "X")
		option.set_item_text(1, "Player 2" if notakto else "O")
	side_option.disabled = main.multiplayer_enabled or opponent_option.get_selected_id() == Main.Opponent.HUMAN
	starter_option.disabled = main.multiplayer_enabled
	_refresh_rule_locks()
	if pattern_warn_label != null:
		pattern_warn_label.text = _win_rule_warning()
	# Fade the diagram of any condition that isn't in play, so which shapes
	# actually count is readable from the diagrams alone.
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var on: bool = kind == GameLogic.KIND_LINE if notakto else bool(controls["check"].button_pressed)
		controls["icon"].modulate = Color(1, 1, 1, 1.0 if on else 0.3)

# Open the rule controls, or close them: all of them to a connected client,
# and those that Notakto has no use for.
func _refresh_rule_locks() -> void:
	var client_locked := main._is_client_locked()
	var locked := client_locked or _dialog_is_notakto()
	grid_size_option.disabled = locked
	shift_limit_spin.editable = not client_locked
	bonus_option.disabled = locked
	arrows_end_turn_checkbox.disabled = client_locked
	# Only a game for points can pay twice.
	rebuilt_pays_checkbox.disabled = client_locked or int(win_mode_option.get_selected_id()) != Main.WinMode.POINTS
	win_mode_option.disabled = client_locked
	notakto_boards_spin.editable = not client_locked
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		controls["check"].disabled = locked
		controls["points"].editable = not locked
		if controls.has("count"):
			controls["count"].editable = not locked
	for kind in tile_controls:
		tile_controls[kind].editable = not locked
	for id in power_controls:
		if power_controls[id] is SpinBox:
			power_controls[id].editable = not locked
		else:
			power_controls[id].disabled = locked

# A one-line note about a ticked shape that won't do anything on the board the
# user is about to start. Empty string when everything checks out.
func _win_rule_warning() -> String:
	if pattern_controls.is_empty():
		return ""
	if _dialog_is_notakto():
		# Solved, without arrows: with an even number of boards, going second wins.
		if int(shift_limit_spin.value) == 0 and int(notakto_boards_spin.value) == 2 and opponent_option.get_selected_id() == Main.Opponent.HARD \
				and starter_option.get_selected_id() == side_option.get_selected_id():
			return "On two boards whoever goes second can always win, and that's the computer. On Hard, it will."
		return ""
	# Warn against the dimensions the dialog will actually apply, not the
	# board currently on screen.
	var dims := _dialog_dims()
	var cols := dims.x
	var rows := dims.y

	var edges: Dictionary = pattern_controls[GameLogic.KIND_EDGES]
	if bool(edges["check"].button_pressed):
		var count := int(edges["count"].value)
		var available: int = GameLogic.edge_indices(cols, rows).size()
		if available < count:
			return Lang.t("Side squares: a %dx%d board has only %d non-corner edge cells, "
				+ "so \"any %d\" can never happen — that condition will be skipped.", [
					cols, rows, available, count])
		if not GameLogic.edge_patterns_available(cols, rows, count):
			return Lang.t("Side squares: \"any %d of %d\" edge cells is %d combinations, over the "
				+ "%d limit — that condition will be skipped. Lower the count or the board size.", [
					count, available, GameLogic.edge_combination_count(cols, rows, count),
					GameLogic.MAX_EDGE_COMBINATIONS])

	var any_ticked := false
	for kind in pattern_controls:
		if bool(pattern_controls[kind]["check"].button_pressed):
			any_ticked = true
			break
	if not any_ticked:
		return "No win condition ticked — \"K in a row\" will be turned back on so the round can be won."
	var tile_note := _tile_warning(cols * rows)
	return tile_note if tile_note != "" else _power_warning(cols, rows)

# ---------------------------------------------------------------------------
# Special tiles
# ---------------------------------------------------------------------------

# One swatch, name, count and hint per kind of tile.
func _build_tile_controls() -> void:
	var grid: GridContainer = config_dialog.get_node("ConfigScroll/ConfigBox/Columns/Left/TileGrid")
	for kind in GameLogic.TILE_NAMES:
		var swatch := Panel.new()
		swatch.custom_minimum_size = Vector2(22, 22)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Drawn like the board's cells. A gap has no look of its own.
		var look: Dictionary = Main.CellScript.TILE_LOOKS.get(kind, {})
		var style := StyleBoxFlat.new()
		style.bg_color = look.get("bg", Color.TRANSPARENT)
		style.border_color = look.get("border", Color(0.3, 0.3, 0.36))
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		swatch.add_theme_stylebox_override("panel", style)
		var name_label := Label.new()
		name_label.text = GameLogic.TILE_NAMES[kind]
		name_label.add_theme_font_size_override("font_size", 17)
		var spin := SpinBox.new()
		spin.name = String(GameLogic.TILE_NAMES[kind]) + "CountSpin"
		spin.max_value = MAX_TILES_EACH
		spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
		var hint := Label.new()
		hint.text = TILE_HINTS[kind]
		hint.custom_minimum_size.x = 118
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.74, 0.74, 0.82))
		for control in [swatch, name_label, spin, hint]:
			control.tooltip_text = GameLogic.TILE_TEXT[kind]
			if control != spin:
				control.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(control)
		tile_controls[kind] = spin

# The tiles the dialog asks for; kinds set to 0 are left out.
func _dialog_tile_counts() -> Dictionary:
	var counts: Dictionary = {}
	for kind in tile_controls:
		if int(tile_controls[kind].value) > 0:
			counts[kind] = int(tile_controls[kind].value)
	return counts

# `raw` may have come over the network, so anything odd in it counts as none.
func _show_tile_counts(raw: Variant) -> void:
	var counts: Dictionary = raw if raw is Dictionary else {}
	for kind in tile_controls:
		var n: Variant = counts.get(kind, 0)
		tile_controls[kind].value = float(n) if n is int or n is float else 0.0

# A note about special tiles that won't all fit on `total` cells, or won't do
# anything.
func _tile_warning(total: int) -> String:
	var counts := _dialog_tile_counts()
	var closed := 0
	var open := 0
	for kind in counts:
		if GameLogic.CLOSED_TILES.has(kind):
			closed += int(counts[kind])
		else:
			open += int(counts[kind])
	var room := GameLogic.max_closed_tiles(total)
	if closed > room:
		return Lang.t("Special tiles: this board has room for %d walls, pits and gaps, so some will be left out.", room)
	if closed + open > total:
		return Lang.t("Special tiles: that's more than the board's %d squares, so some will be left out.", total)
	if (int(win_mode_option.get_selected_id()) == Main.WinMode.FIRST
			and (counts.has(GameLogic.TILE_GOLD) or counts.has(GameLogic.TILE_TRAP))):
		return "Gold and traps only change points, so they need \"Ends on\" set to Points target."
	return ""

# One name, control and hint per power: a count for an item, a tick for a relic.
func _build_power_controls() -> void:
	var grid: GridContainer = config_dialog.get_node("ConfigScroll/ConfigBox/Powers/PowerGrid")
	for id in POWER_HINTS:
		var is_item: bool = RunState.ITEMS.has(id)
		var info: Dictionary = RunState.ITEMS[id] if is_item else RunState.RELICS[id]
		var name_label := Label.new()
		name_label.text = info["name"]
		name_label.add_theme_font_size_override("font_size", 17)
		var control: Control
		if is_item:
			var spin := SpinBox.new()
			spin.max_value = MAX_POWER_EACH
			spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
			control = spin
		else:
			var check := CheckBox.new()
			check.text = "On"
			check.toggled.connect(_on_pattern_control_changed.unbind(1))
			control = check
		control.name = String(info["name"]).replace(" ", "") + "Power"
		var hint := Label.new()
		hint.add_theme_font_size_override("font_size", 15)
		hint.add_theme_color_override("font_color", Color(0.74, 0.74, 0.82))
		for part in [name_label, control, hint]:
			part.tooltip_text = RunItems.power_text(id)
			if part != control:
				part.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(part)
		power_controls[id] = control
		power_hints[id] = hint
	powers_button = config_dialog.get_node("ConfigScroll/ConfigBox/MoreRow/PowersButton")
	powers_button.toggled.connect(_show_powers_page)
	more_button = config_dialog.get_node("ConfigScroll/ConfigBox/MoreRow/MoreButton")
	more_button.toggled.connect(_on_more_toggled)
	puzzles_button = Button.new()
	puzzles_button.name = "PuzzlesButton"
	puzzles_button.text = "Puzzles"
	puzzles_button.pressed.connect(func():
		config_dialog.hide()
		main.puzzle.open_list())
	more_button.add_sibling(puzzles_button)

# On a phone the powers are the end of one long list, with a few words on each.
# A wide screen has no room for them under the rules, so they get a page of
# their own, with the full descriptions.
func lay_out_powers(compact: bool) -> void:
	for id in power_hints:
		power_hints[id].text = POWER_HINTS[id] if compact else RunItems.power_text(id)
	_show_powers_page(false)

# The dialog opens on just the preset and opponent. More options brings out every setting.
func _show_more_options(on: bool) -> void:
	more_button.set_pressed_no_signal(on)
	more_button.text = "Fewer options" if on else "More options"
	puzzles_button.visible = not on
	_show_powers_page(false)

func _on_more_toggled(on: bool) -> void:
	_show_more_options(on)
	main.layout.refit(config_dialog)

func _show_powers_page(on: bool) -> void:
	powers_button.set_pressed_no_signal(on)
	var more := more_button.button_pressed
	powers_button.visible = more and not main.layout.compact
	var box := config_dialog.get_node("ConfigScroll/ConfigBox")
	box.get_node("Columns").visible = more and (main.layout.compact or not on)
	box.get_node("Powers").visible = more and (main.layout.compact or on)
	config_dialog.set_meta("wide_size", CONFIG_SIZE if more else CONFIG_SIZE_PRESET)
	_size_menu(not more)
	_label_powers_button()

# With only a few controls to show, the dialog and its lists are drawn large:
# easy to read, and to hit with a thumb. All the settings need the normal size.
func _size_menu(big: bool) -> void:
	var box := config_dialog.get_node("ConfigScroll/ConfigBox")
	box.add_theme_constant_override("separation", 14 if big else 4)
	box.get_node("TopRow").add_theme_constant_override("v_separation", 14 if big else 6)
	preset_text.add_theme_font_size_override("font_size", 21 if big else main.layout.text_px(16))
	for row in ["Preset", "Opponent"]:
		var label: Label = box.get_node("TopRow/%sRow/%sLabel" % [row, row])
		label.add_theme_font_size_override("font_size", MENU_TEXT if big else main.layout.text_px(17))
		label.custom_minimum_size.x = 135 if big else 0
	for option in [preset_option, opponent_option]:
		option.custom_minimum_size = Vector2(315, MENU_HEIGHT) if big else Vector2(190, 0)
		_size_button(option, big)
		var list: PopupMenu = option.get_popup()
		if big:
			list.add_theme_font_size_override("font_size", MENU_TEXT)
			list.add_theme_constant_override("v_separation", MENU_LIST_GAP)
		else:
			list.remove_theme_font_size_override("font_size")
			list.remove_theme_constant_override("v_separation")
	more_button.custom_minimum_size = Vector2(220, MENU_HEIGHT) if big else \
		Vector2(0, ScreenLayout.TOUCH_HEIGHT if main.layout.compact else 0)
	puzzles_button.custom_minimum_size = more_button.custom_minimum_size * Vector2(0.75, 1)
	for button in [more_button, puzzles_button, config_dialog.get_ok_button(), config_dialog.get_cancel_button()]:
		_size_button(button, big)
	config_dialog.set_meta("buttons_height", MENU_HEIGHT if big else 0)

func _size_button(button: Button, big: bool) -> void:
	if big:
		button.add_theme_font_size_override("font_size", MENU_TEXT)
	else:
		button.remove_theme_font_size_override("font_size")

# Says how many powers are on, since they're out of sight on the rules page.
func _label_powers_button() -> void:
	var n := _dialog_powers().size()
	powers_button.text = "Back to the rules" if powers_button.button_pressed else \
		Lang.t("Bonus powers") + (Lang.t(" (%d on)", n) if n > 0 else "")

# The powers the dialog asks for (id -> how many, 1 for a relic); those left
# at none aren't listed.
func _dialog_powers() -> Dictionary:
	var out: Dictionary = {}
	for id in power_controls:
		var control: Control = power_controls[id]
		var n := int(control.value) if control is SpinBox else int(control.button_pressed)
		if n > 0:
			out[id] = n
	return out

# `raw` may have come over the network, so anything odd in it counts as none.
func _show_powers(raw: Variant) -> void:
	var wanted: Dictionary = raw if raw is Dictionary else {}
	for id in power_controls:
		var n: Variant = wanted.get(id, 0)
		var count := int(n) if n is int or n is float else 0
		if power_controls[id] is SpinBox:
			power_controls[id].value = count
		else:
			power_controls[id].button_pressed = count > 0

# A note about powers that won't do anything in the game being set up.
func _power_warning(cols: int, rows: int) -> String:
	var wanted := _dialog_powers()
	if wanted.has("rotate") and cols != rows:
		return "Rotate only works on a square board."
	if wanted.has("star_seeker") and bonus_option.get_selected_id() == Main.BonusMode.OFF:
		return "Star Seeker needs ★ cells, and they're switched off."
	if wanted.has("momentum") and int(win_mode_option.get_selected_id()) == Main.WinMode.FIRST:
		return "Momentum only matters with \"Ends on\" set to Points target."
	return ""

# ---------------------------------------------------------------------------
# Presets
# ---------------------------------------------------------------------------

func _setup_presets() -> void:
	preset_option = config_dialog.get_node("ConfigScroll/ConfigBox/TopRow/PresetRow/PresetOption")
	preset_text = config_dialog.get_node("ConfigScroll/ConfigBox/PresetText")
	preset_option.clear()
	preset_option.add_item("Custom")
	for preset in GamePresets.LIST:
		preset_option.add_item(GamePresets.title(preset))
	preset_option.item_selected.connect(_on_preset_selected)
	# The pattern, tile, grid size and win rule controls already report in.
	for spin in [mnk_m_spin, mnk_n_spin, mnk_k_spin, shift_limit_spin, points_target_spin, notakto_boards_spin]:
		spin.value_changed.connect(_on_pattern_control_changed.unbind(1))
	for kind in pattern_controls:
		pattern_controls[kind]["points"].value_changed.connect(_on_pattern_control_changed.unbind(1))
	opponent_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	bonus_option.item_selected.connect(_on_pattern_control_changed.unbind(1))
	arrows_end_turn_checkbox.toggled.connect(_on_pattern_control_changed.unbind(1))
	rebuilt_pays_checkbox.toggled.connect(_on_pattern_control_changed.unbind(1))

# Item 0 is Custom, which leaves the controls as they are.
func _on_preset_selected(index: int) -> void:
	if index > 0:
		_fill_dialog(_preset_settings(GamePresets.LIST[index - 1]))
	else:
		_show_preset_text()
	# Some take two lines to describe.
	if config_dialog.visible and not more_button.button_pressed:
		main.layout.refit(config_dialog)

# A preset in the shape _fill_dialog takes, without an opponent.
func _preset_settings(preset: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	for kind in GameLogic.KIND_NAMES:
		config[kind] = {
			"enabled": preset["shapes"].has(kind),
			"points": int(preset["shapes"].get(kind, GameLogic.DEFAULT_POINTS[kind])),
		}
	config[GameLogic.KIND_EDGES]["count"] = 3
	var mode := Main.GridMode.MNK
	match [preset["rows"], preset["cols"], preset["k"]]:
		[3, 3, 3]:
			mode = Main.GridMode.THREE
		[4, 4, 4]:
			mode = Main.GridMode.FOUR
	var notakto := int(preset.get("notakto", 0))
	if notakto > 0:
		# Its boards set the grid's size, whatever this says.
		mode = Main.GridMode.THREE
	return {
		"grid_mode": mode,
		"rows": preset["rows"],
		"cols": preset["cols"],
		"k": preset["k"],
		"max_shifts": preset["arrows"],
		"bonus_mode": STAR_MODES[preset["stars"]],
		"arrows_end_turn": preset.get("arrows_end_turn", true),
		"rebuilt_pays": true,
		"win_mode": Main.WinMode.NOTAKTO if notakto > 0 else Main.WinMode.POINTS if preset["target"] > 0 else Main.WinMode.FIRST,
		"notakto_boards": maxi(notakto, 1),
		"points_target": preset["target"] if preset["target"] > 0 else 5,
		"pattern_config": config,
		"tiles": preset.get("tiles", {}),
		"powers": preset.get("powers", {}),
	}

# Point the dropdown at the preset the controls add up to, or Custom.
func _refresh_preset() -> void:
	if preset_option == null:
		return
	var at := 0
	for i in range(GamePresets.LIST.size()):
		if _dialog_matches(_preset_settings(GamePresets.LIST[i])):
			at = i + 1
			break
	preset_option.select(at)
	_label_powers_button()
	_show_preset_text()

func _show_preset_text() -> void:
	var at := preset_option.selected
	preset_text.text = GamePresets.LIST[at - 1]["text"] if at > 0 else "Your own mix of settings."

# True when starting from the dialog would play the game `settings` describes.
# Settings that make no difference to it (the target, or what shapes are
# worth, when the first one wins) don't count.
func _dialog_matches(settings: Dictionary) -> bool:
	# Notakto's boards and arrows are all there is to set.
	if _dialog_is_notakto() and settings["win_mode"] == Main.WinMode.NOTAKTO:
		return (int(notakto_boards_spin.value) == settings["notakto_boards"]
			and int(shift_limit_spin.value) == settings["max_shifts"])
	if _dialog_dims() != Vector3i(settings["cols"], settings["rows"], settings["k"]):
		return false
	if (int(shift_limit_spin.value) != settings["max_shifts"]
			or bonus_option.get_selected_id() != settings["bonus_mode"]
			or arrows_end_turn_checkbox.button_pressed != settings["arrows_end_turn"]
			or win_mode_option.get_selected_id() != settings["win_mode"]):
		return false
	var points: bool = settings["win_mode"] == Main.WinMode.POINTS
	if points and (int(points_target_spin.value) != settings["points_target"]
			or rebuilt_pays_checkbox.button_pressed != settings["rebuilt_pays"]):
		return false
	for kind in pattern_controls:
		var controls: Dictionary = pattern_controls[kind]
		var entry: Dictionary = settings["pattern_config"][kind]
		if controls["check"].button_pressed != entry["enabled"]:
			return false
		if not entry["enabled"]:
			continue
		if points and int(controls["points"].value) != entry["points"]:
			return false
		if controls.has("count") and int(controls["count"].value) != entry["count"]:
			return false
	return _dialog_tile_counts() == settings["tiles"] and _dialog_powers() == settings["powers"]

# Called when the user clicks the "New Game" button. Pre-fills the config
# dialog's controls with the currently-applied game settings, then shows
# the dialog. The actual reset happens when the user clicks "Start Game"
# (the dialog's OK button), which fires `confirmed` and calls
# `_on_start_game_pressed`.
func _on_new_game_pressed() -> void:
	# In a network game, only the host can change settings / start a new game.
	if main.multiplayer_enabled and not main.is_net_host:
		return
	# A run picks each round's settings itself.
	if main.run_mode.is_active():
		return
	_sync_ui_to_applied_state()
	_show_more_options(false)
	puzzles_button.disabled = not main.puzzle.can_start()
	main.layout.popup(config_dialog)

# Reset every dialog control so it shows the game's currently-applied state.
# Called on dialog open (so opening always reflects reality) and on cancel
# (so a discarded edit doesn't stick around for the next open).
func _sync_ui_to_applied_state() -> void:
	_fill_dialog(main._capture_settings())

func _on_grid_size_selected(_index: int) -> void:
	# The M/N/K spinboxes are always visible in the dialog, but we grey them
	# out (disabled) whenever the selected mode isn't MNK — a visual cue that
	# the values only take effect when MNK is chosen. The actual grid rebuild
	# happens when the user presses Start Game.
	_refresh_mnk_row_visibility()
	_apply_grid_mode_pattern_defaults(int(grid_size_option.get_selected_id()))
	_refresh_win_rule_visibility()

# Picking a grid size re-seeds the shape checkboxes to that preset's classic
# rule set: the 4x4 preset has always included 2x2 squares and diamonds, while
# 3x3 and MNK are strict k-in-a-row. The user is free to tick anything back on
# afterwards — this only fires when the dropdown actually changes.
func _apply_grid_mode_pattern_defaults(mode: int) -> void:
	if pattern_controls.is_empty():
		return
	var extras_on: bool = mode == Main.GridMode.FOUR
	pattern_controls[GameLogic.KIND_SQUARE]["check"].button_pressed = extras_on
	pattern_controls[GameLogic.KIND_DIAMOND]["check"].button_pressed = extras_on

# The M/N/K row is always visible in the popup so the settings are
# discoverable regardless of grid mode, but the spinboxes are editable only
# when MNK is the selected mode. In non-MNK modes the values are ignored.
func _refresh_mnk_row_visibility() -> void:
	if mnk_row == null or grid_size_option == null:
		return
	var mnk_active: bool = int(grid_size_option.get_selected_id()) == Main.GridMode.MNK and not _dialog_is_notakto()
	if mnk_m_spin != null:
		mnk_m_spin.editable = mnk_active
		mnk_n_spin.editable = mnk_active
		mnk_k_spin.editable = mnk_active
