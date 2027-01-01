class_name ScreenLayout
extends Node

# Fits the game to the screen. There are two layouts:
#   wide    — the board on the right, and everything else (score, run readout,
#             items, online play, buttons) in a side panel on the left.
#   compact — one column, for phones and other tall windows.
#
# The stretch settings scale one design size to the window, so the closer a
# layout's shape is to the window's, the larger everything is drawn. A single
# tall column on a landscape screen comes out at half size with both sides
# empty, which is why there are two. Main owns one of these; RunController asks
# it about `compact` when it builds cards, shop rows and the map, and both open
# their dialogs through `popup`.

# The design size of the compact layout; project.godot has the wide one's.
const COMPACT_SIZE := Vector2i(520, 860)
# Windows narrower than this, as width over height, get the compact layout.
const COMPACT_ASPECT := 1.1
# The widest a dialog's contents can be in the compact layout.
const COMPACT_CONTENT := 480
# How much larger text of up to SMALL_TEXT gets there, since phones draw the
# layout at about three quarters size.
const COMPACT_TEXT := 1
const SMALL_TEXT := 19
# Buttons, dropdowns and number boxes, which don't set a size of their own.
const DEFAULT_TEXT := 18
# The wide layout's side panel, and the most width the panel and board spread
# over before the pair is centered instead.
const SIDE_WIDTH := 470
const WIDE_GROUP := 1240
const MARGIN := 8
const TOUCH_HEIGHT := 44
const GAP := 8
# Height a dialog needs besides its contents: title bar, buttons, margins.
const DIALOG_FRAME := 140
const NARROW := 0.25
# The size button gives the board everything it can: the score goes, the side
# arrows go under the board, and the squares close up to BIG_GAP apart. In the
# wide layout the turn and status join the side panel, which gets as narrow as
# its contents, down to BIG_SIDE. On a phone the online-play line takes the
# title's place.
const BIG_SIDE := 360
const BIG_GAP := 3
# The left and right arrows' width beside the board.
const SIDE_ARROW_WIDTH := 40
const MIN_CELL := 28
# Boards with more columns than this have their squares closer together.
const MANY_COLS := 9
const MANY_GAP := 4
const MAX_CELL := 170
# In the compact layout, a run's build readout starts out folded away rather
# than squeeze the cells below this, about the smallest that's easy to tap, or
# below this share of the size they'd have without it.
const MIN_TOUCH_CELL := 56
const MIN_CELL_SHARE := 0.95

var main: Main
var compact := false
var big := false
# True while there's no room for the run's build readout (see RunController's
# show_info, which the player can overrule).
var build_folded := false
var _fit_queued := false
# The wide layout's panel; the run's build readout scrolls inside it if a long
# one runs out of room.
var _side: VBoxContainer
var _side_scroll: ScrollContainer
# The column's rows in their scene order, to put back for the compact layout.
var _rows: Array[Node] = []
var _applied := false
# Dialogs on screen, the newest last, and what keeps the mouse off the game
# behind them.
var _open_dialogs: Array = []
var _shade: Control

func setup(owner_main: Main) -> void:
	main = owner_main
	var theme := Theme.new()
	theme.default_font_size = DEFAULT_TEXT
	main.theme = theme
	_rows = _vbox().get_children()
	_side = VBoxContainer.new()
	_side.name = "Side"
	_side.anchor_bottom = 1.0
	_side.offset_top = MARGIN
	_side.offset_bottom = -MARGIN
	_side.add_theme_constant_override("separation", 10)
	main.add_child(_side)
	main.move_child(_side, _vbox().get_index() + 1)
	_side_scroll = ScrollContainer.new()
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(_side_scroll)
	get_window().size_changed.connect(update)
	_vbox().minimum_size_changed.connect(_on_content_grew)
	main.points_row.visibility_changed.connect(_sync_points)
	_add_shade()
	update()

func _vbox() -> VBoxContainer:
	return main.get_node("VBox")

static func is_phone_shape(size: Vector2i) -> bool:
	return size.y > 0 and float(size.x) / float(size.y) < COMPACT_ASPECT

static func design_size() -> Vector2i:
	return Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))

# The window changed size (a phone turned round, a browser resized).
func update() -> void:
	var want := is_phone_shape(get_window().size)
	if want != compact or main.size_button.button_pressed != big or not _applied:
		_applied = true
		_apply(want)
	queue_fit()

# The size button was pressed.
func relayout() -> void:
	update()
	fit()

# A text size for the current layout, from the wide one's.
func text_px(px: int) -> int:
	return px + COMPACT_TEXT if compact and px <= SMALL_TEXT else px

# ---------------------------------------------------------------------------
# The two layouts
# ---------------------------------------------------------------------------

func _apply(on: bool) -> void:
	compact = on
	big = main.size_button.button_pressed
	main.size_button.tooltip_text = "Normal size" if big else "Bigger board"
	get_window().content_scale_size = COMPACT_SIZE if on else design_size()
	var vbox := _vbox()
	vbox.add_theme_constant_override("separation", 3 if on and big else 5)
	_place_rows()

	for control in main.find_children("*", "Control", true, false):
		_scale_text(control)
		_limit_width(control)

	# Arrows left and points sit either side of the turn boxes.
	var turn_row: HBoxContainer = main.get_node("%TurnIndicatorRow")
	turn_row.add_theme_constant_override("separation", 10 if on else 6 if big else 20)
	for side in ["X", "O"]:
		var column: VBoxContainer = turn_row.get_node_or_null("Stats" + side)
		if column == null:
			column = VBoxContainer.new()
			column.name = "Stats" + side
			column.alignment = BoxContainer.ALIGNMENT_CENTER
			column.add_theme_constant_override("separation", 0)
			turn_row.add_child(column)
			var arrows: Label = main.shift_remaining_x if side == "X" else main.shift_remaining_o
			var points: Label = main.points_label_x if side == "X" else main.points_label_o
			for label in [arrows, points]:
				label.reparent(column, false)
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if side == "X" else HORIZONTAL_ALIGNMENT_LEFT
		column.custom_minimum_size.x = 130 if on else 0 if big else 170
	turn_row.move_child(turn_row.get_node("StatsX"), 0)
	main.get_node("VBox/ShiftRemainingRow").visible = false
	_sync_points()
	main._refresh_turn_indicator()

	# Two lines are kept for the status, so a long one can wrap without
	# moving the board.
	var status: Label = main.status_label
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.size_flags_horizontal = Control.SIZE_FILL
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Until it's been given its width it wraps at every letter; don't let that
	# height squeeze the board.
	status.max_lines_visible = 3
	(main.get_node("%Title") as Label).add_theme_font_size_override("font_size", 28 if on else 40)

	# In the column, spare height goes above and below the board, which leaves
	# the buttons at the bottom, by your thumb.
	for spacer in ["Spacer2b", "Spacer3"]:
		main.get_node("VBox/" + spacer).size_flags_vertical = Control.SIZE_EXPAND_FILL
		main.get_node("VBox/" + spacer).visible = on
	for spacer in ["Spacer1", "Spacer1b", "Spacer2", "Spacer4", "Spacer5"]:
		main.get_node("VBox/" + spacer).visible = false

	# The buttons share the width in one line. The speaker goes in the bottom
	# right corner: the end of that line on a phone, or the screen's own corner.
	var row: GridContainer = main.get_node("%ButtonRow")
	_place_in_corner(main.sound_button, row if on else main, Control.PRESET_BOTTOM_RIGHT)
	# How to Play: the top left corner on a phone. In the wide layout the side
	# panel starts there, so it sits above the speaker instead.
	_place_in_corner(main.help_button, main, Control.PRESET_TOP_LEFT if on else Control.PRESET_BOTTOM_RIGHT)
	if not on:
		main.help_button.offset_top -= TOUCH_HEIGHT + MARGIN
		main.help_button.offset_bottom -= TOUCH_HEIGHT + MARGIN
	# Settings: beside the speaker on a phone, above the other two otherwise.
	_place_in_corner(main.settings_button, row if on else main, Control.PRESET_BOTTOM_RIGHT)
	if not on:
		main.settings_button.offset_top -= 2 * (TOUCH_HEIGHT + MARGIN)
		main.settings_button.offset_bottom -= 2 * (TOUCH_HEIGHT + MARGIN)
	_place_in_corner(main.size_button, row if on else main, Control.PRESET_BOTTOM_RIGHT)
	if not on:
		main.size_button.offset_top -= 3 * (TOUCH_HEIGHT + MARGIN)
		main.size_button.offset_bottom -= 3 * (TOUCH_HEIGHT + MARGIN)
	# Undo shares its corner with a run's map: a run has no undo.
	_place_in_corner(main.undo_button, main, Control.PRESET_TOP_RIGHT)
	row.columns = 6 if on else 3
	row.size_flags_horizontal = Control.SIZE_FILL
	row.add_theme_constant_override("h_separation", 4 if on else 10)
	row.add_theme_constant_override("v_separation", 10)
	for button in row.get_children():
		if button in [main.sound_button, main.settings_button, main.size_button]:
			continue
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 56 if on else 50)
		button.add_theme_font_size_override("font_size", 17 if on else 19)
	main.online.mp_lobby_edit.custom_minimum_size.x = 150 if on else 180
	main.online.mp_toggle.custom_minimum_size.y = TOUCH_HEIGHT if on else 36
	var box := main.get_node("ConfigDialog/ConfigScroll/ConfigBox/Columns")
	box.vertical = on
	# Tight enough that each number box stays on the line with its label.
	main.new_game.mnk_row.add_theme_constant_override("h_separation", 3 if on else 8)
	box.get_node("Left/WinRuleRow").add_theme_constant_override("h_separation", 3 if on else 10)
	main.new_game.win_mode_option.custom_minimum_size.x = 165 if on else 190
	box.get_node("Right/PatternGrid").add_theme_constant_override("h_separation", 4 if on else 12)
	# Two tiles to a line, or one in the compact layout.
	box.get_node("Left/TileGrid").columns = 4 if on else 8
	main.new_game.lay_out_powers(on)
	# The map is always in the top right corner. On a phone the run bar runs
	# along the top too, so it keeps clear of it.
	_place_in_corner(main.run_mode.between.run_map_button, main, Control.PRESET_TOP_RIGHT)
	var run_row: Control = main.run_mode.run_row
	run_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if on else Control.SIZE_FILL
	run_row.custom_minimum_size.x = COMPACT_SIZE.x - 2 * (2 * MARGIN + TOUCH_HEIGHT) if on else 0
	main.run_mode.run_row.add_theme_constant_override("h_separation", 10 if on else 18)
	# On a phone the seed is in the Rules screen instead.
	main.run_mode.run_seed_label.visible = not on
	sync_run()
	main.run_mode.relayout()

# Move an icon button into `parent`: a row places it itself, and on Main it's
# pinned to the screen's `corner`, under the map and dialogs.
func _place_in_corner(button: Button, parent: Node, corner: Control.LayoutPreset) -> void:
	if button.get_parent() != parent:
		button.reparent(parent, false)
	button.custom_minimum_size = Vector2(TOUCH_HEIGHT, TOUCH_HEIGHT)
	if parent == main:
		main.move_child(button, _side.get_index() + 1)
		button.set_anchors_preset(corner)
		var top := corner != Control.PRESET_BOTTOM_RIGHT
		button.offset_left = MARGIN if corner == Control.PRESET_TOP_LEFT else -MARGIN - TOUCH_HEIGHT
		button.offset_right = button.offset_left + TOUCH_HEIGHT
		button.offset_top = MARGIN if top else -MARGIN - TOUCH_HEIGHT
		button.offset_bottom = button.offset_top + TOUCH_HEIGHT
	else:
		button.size_flags_horizontal = Control.SIZE_FILL

# Everything but the board and what goes with it lives in the side panel in the
# wide layout, and in the column, in its scene order, in the compact one.
func _place_rows() -> void:
	var run: RunController = main.run_mode
	_side.visible = not compact
	for i in range(_rows.size()):
		if _rows[i].get_parent() != _vbox():
			_rows[i].reparent(_vbox(), false)
		_vbox().move_child(_rows[i], i)
	if compact:
		if big:
			var online := [main.online.mp_toggle, main.get_node("%MPRow"), main.online.mp_status_label]
			for i in range(online.size()):
				_vbox().move_child(online[i], i)
		return
	run.readout.run_build.reparent(_side_scroll, false)
	var above := [main.get_node("%Title"), main.get_node("%ScoreContainer"), run.run_row, run.readout.shapes_panel, run.item_bar.items_row]
	if big:
		above.insert(3, main.get_node("%TurnIndicatorRow"))
		above.insert(4, main.status_label)
	var below := [main.online.mp_toggle, main.get_node("%MPRow"), main.online.mp_status_label, main.get_node("%ButtonRow")]
	for node in above + below:
		node.reparent(_side, false)
	_side.move_child(_side_scroll, above.size())

# A run's own bar takes the place of the title and the tally of rounds won.
func sync_run() -> void:
	var show: bool = not main.run_mode.is_active()
	main.get_node("%Title").visible = show and not (big and compact)
	main.get_node("%ScoreContainer").visible = show and not big and not main.puzzle.active
	_make_room(compact and not show)

# On a phone a run gives the board more of the screen: Rules and Show info take
# the places of the buttons a run can't use, so the run bar is only text, and
# the status and the space round the board are smaller.
func _make_room(on: bool) -> void:
	var row: Control = main.get_node("%ButtonRow")
	var bar: Control = main.run_mode.run_row
	var moved := [main.run_mode.readout.rules_button, main.run_mode.readout.info_button]
	for i in range(moved.size()):
		var button: Button = moved[i]
		if button.get_parent() != (row if on else bar):
			button.reparent(row if on else bar, false)
			# First in the button row, or just before the rule in the run bar.
			button.get_parent().move_child(button, i if on else main.run_mode.run_rule_label.get_index())
			queue_fit()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
		button.custom_minimum_size = Vector2(0, 56) if on else Vector2(72 if i == 0 else 100, 40)
	main.get_node("%RestartButton").visible = not on
	main.get_node("%ResetScoresButton").visible = not on
	# Both leave room for two lines.
	main.status_label.add_theme_font_size_override("font_size", SMALL_TEXT if on else 22)
	main.status_label.custom_minimum_size.y = 54 if on else 64
	main.get_node("VBox/Spacer2b").custom_minimum_size.y = 4 if on else 10
	main.get_node("VBox/Spacer3").custom_minimum_size.y = 10 if on else 16

func _sync_points() -> void:
	for label in [main.points_label_x, main.points_label_o]:
		label.visible = main.win_mode == Main.WinMode.POINTS

func _scale_text(control: Control) -> void:
	if not control.has_theme_font_size_override("font_size"):
		return
	if not control.has_meta("text_px"):
		control.set_meta("text_px", control.get_theme_font_size("font_size"))
	var px := int(control.get_meta("text_px"))
	if px <= SMALL_TEXT:
		control.add_theme_font_size_override("font_size", text_px(px))

func _limit_width(control: Control) -> void:
	if not control.has_meta("wide_px"):
		if control.custom_minimum_size.x <= COMPACT_CONTENT:
			return
		control.set_meta("wide_px", control.custom_minimum_size.x)
	control.custom_minimum_size.x = COMPACT_CONTENT if compact else float(control.get_meta("wide_px"))

# ---------------------------------------------------------------------------
# Fitting the board
# ---------------------------------------------------------------------------

# Fit once the containers have settled. Wrapped text only knows its height
# after a frame at its new width, hence the second pass.
func queue_fit() -> void:
	if _fit_queued or not is_inside_tree():
		return
	_fit_queued = true
	for i in range(2):
		await get_tree().process_frame
		if not is_inside_tree():
			return
		fit()
	_fit_queued = false

# Something above or below the board grew. Only shrink the board if it no
# longer fits: resizing it for every change would have it jumping about
# mid-round.
func _on_content_grew() -> void:
	if _vbox().get_combined_minimum_size().y > _room().y:
		queue_fit()

# The screen, less the margin round the layout. Not the VBox's own size: that
# stretches past the screen when what's in it is too big.
func _room() -> Vector2:
	var room := main.get_viewport_rect().size - Vector2(2 * MARGIN, 2 * MARGIN)
	if not compact:
		room.x = minf(room.x, _group()) - _inset() - _side_width() - 2 * MARGIN
	return room

func _side_width() -> float:
	return clampf(_side.get_combined_minimum_size().x, BIG_SIDE, SIDE_WIDTH) if big else float(SIDE_WIDTH)

# The width of the panel and board together. A big board is only held back by
# the screen's height.
func _group() -> float:
	var height := main.get_viewport_rect().size.y - 2 * MARGIN
	return maxf(WIDE_GROUP, _side_width() + 2 * MARGIN + height) if big else float(WIDE_GROUP)

# The empty width either side of the pair, and what the buttons down the right
# edge need beyond it.
func _spare() -> float:
	return maxf(0.0, main.get_viewport_rect().size.x - 2 * MARGIN - _group()) / 2

func _inset() -> float:
	return maxf(0.0, TOUCH_HEIGHT + MARGIN - _spare())

# Put the side panel and the board next to each other, centered as a pair.
func _place_columns() -> void:
	var vbox := _vbox()
	if compact:
		vbox.offset_left = MARGIN
		vbox.offset_right = -MARGIN
		return
	var spare := _spare()
	_side.offset_left = MARGIN + spare
	_side.offset_right = _side.offset_left + _side_width()
	vbox.offset_left = _side.offset_right + 2 * MARGIN
	vbox.offset_right = -MARGIN - spare - _inset()

# Make the cells as large as the space around everything else allows.
func fit() -> void:
	if main.cells.is_empty():
		return
	var vbox := _vbox()
	var grid: GridContainer = main.grid_container
	_place_columns()
	_fold_build()
	# Notakto can go without arrows, and the gaps between its boards are narrow.
	var notakto := main.is_notakto()
	var gap := BIG_GAP if big else MANY_GAP if main.grid_cols > MANY_COLS and not notakto else GAP
	for way in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(way, gap)
	# Several boards fill a phone's width, so the side arrows go underneath.
	var under := big or compact and notakto and main.notakto_boards > 1
	_place_side_arrows(under)
	if not under:
		for button in [main.shift_left_button, main.shift_right_button]:
			button.custom_minimum_size.x = SIDE_ARROW_WIDTH
	var other := vbox.get_combined_minimum_size().y - grid.get_combined_minimum_size().y
	var beside := 0.0 if under or not main.has_arrows() else 2.0 * (main.shift_left_button.get_combined_minimum_size().x + GAP)
	var gaps := main.notakto_boards - 1 if notakto else 0
	var px := cell_size(_room() - Vector2(beside, other), main.grid_cols, main.grid_rows, gaps, gap)
	for i in range(main.cells.size()):
		var between := notakto and GameLogic.notakto_board_of(i, main.notakto_boards) < 0
		main.cells[i].set_size_px(px, px * NARROW if between else float(px))
	# Arrows as long as the board's sides: easy to hit with a thumb.
	var width := px * (main.grid_cols - gaps * (1.0 - NARROW)) + gap * (main.grid_cols - 1)
	main.shift_up_button.custom_minimum_size = Vector2(width, TOUCH_HEIGHT)
	main.shift_down_button.custom_minimum_size = Vector2(width / 3 if under else width, TOUCH_HEIGHT)
	if under:
		for button in [main.shift_left_button, main.shift_right_button]:
			button.custom_minimum_size.x = width / 3 - GAP

# Put the left and right arrows either side of the down arrow, or of the board.
func _place_side_arrows(under: bool) -> void:
	var row: Node = main.shift_down_button.get_parent() if under else main.grid_container.get_parent()
	if main.shift_left_button.get_parent() == row:
		return
	main.shift_left_button.reparent(row, false)
	row.move_child(main.shift_left_button, 0)
	main.shift_right_button.reparent(row, false)

# Fold the run's build readout away if the board needs its room, unless the
# player has said whether they want it.
func _fold_build() -> void:
	var run_mode: RunController = main.run_mode
	var build: Control = run_mode.readout.run_build
	build_folded = false
	if compact and run_mode.is_active() and run_mode.profile.run_info == "":
		var vbox := _vbox()
		var height := build.get_combined_minimum_size().y + vbox.get_theme_constant("separation")
		var other := vbox.get_combined_minimum_size().y - main.grid_container.get_combined_minimum_size().y
		if build.visible:
			other -= height
		var room := _room() - Vector2(0.0 if big else 2.0 * (SIDE_ARROW_WIDTH + GAP), other)
		var without := cell_size(room, main.grid_cols, main.grid_rows)
		var with := cell_size(room - Vector2(0, height), main.grid_cols, main.grid_rows)
		build_folded = with < maxf(MIN_TOUCH_CELL, without * MIN_CELL_SHARE)
	run_mode.readout.show_info(not build_folded)

# The largest square cell that fits a `cols` x `rows` board in `room`.
# `narrow` of the columns are only NARROW of a cell wide.
static func cell_size(room: Vector2, cols: int, rows: int, narrow: int = 0, gap: int = GAP) -> int:
	var across := (room.x - gap * (cols - 1)) / (cols - narrow * (1.0 - NARROW))
	var down := (room.y - gap * (rows - 1)) / rows
	return clampi(int(minf(across, down)), MIN_CELL, MAX_CELL)

# ---------------------------------------------------------------------------
# Dialogs
# ---------------------------------------------------------------------------

# Open `dialog` centered, no wider than the screen and as tall as it needs.
#
# Godot drops the window's close request (its X, Alt+F4) while an exclusive
# dialog is open, so ours aren't. What that would have done, holding the rest of
# the game off until the dialog is dealt with, is up to _on_dialog_toggled.
func popup(dialog: AcceptDialog) -> void:
	if not dialog.has_meta("wide_size"):
		dialog.set_meta("wide_size", dialog.size)
	# Its first time.
	if dialog.exclusive:
		dialog.exclusive = false
		dialog.visibility_changed.connect(_on_dialog_toggled.bind(dialog))
		dialog.focus_entered.connect(_focus_top_dialog)
	_size_dialog(dialog)
	dialog.popup_centered()
	refit(dialog)

func _add_shade() -> void:
	# Above everything in the game; the dialogs are windows, above any layer.
	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	_shade = Control.new()
	_shade.name = "DialogShade"
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	_shade.gui_input.connect(func(event: InputEvent):
		# A click beside the dialog mustn't take the keyboard away from it.
		if event is InputEventMouseButton:
			_focus_top_dialog())
	layer.add_child(_shade)

# Only the newest dialog takes input, and the game takes none while there's one.
func _on_dialog_toggled(dialog: AcceptDialog) -> void:
	_open_dialogs.erase(dialog)
	dialog.gui_disable_input = false
	if dialog.visible:
		_open_dialogs.append(dialog)
	for open in _open_dialogs:
		open.gui_disable_input = open != _open_dialogs.back()
	_shade.visible = not _open_dialogs.is_empty()

func top_dialog() -> AcceptDialog:
	return null if _open_dialogs.is_empty() else _open_dialogs.back()

func _focus_top_dialog() -> void:
	if not _open_dialogs.is_empty() and not _open_dialogs.back().has_focus():
		_open_dialogs.back().grab_focus()

# Size an open dialog to its contents again, after they've changed.
func refit(dialog: AcceptDialog) -> void:
	_size_dialog(dialog)
	dialog.move_to_center()
	# Wrapped text has its real height a frame later; close up around it.
	await get_tree().process_frame
	if is_instance_valid(dialog) and dialog.visible:
		_size_dialog(dialog)
		dialog.move_to_center()

func _size_dialog(dialog: AcceptDialog) -> void:
	# The dialog sizes its own buttons, from these. One can ask for larger.
	var tall: int = dialog.get_meta("buttons_height", 0)
	if compact or tall > 0:
		dialog.add_theme_constant_override("buttons_min_height", maxi(tall, TOUCH_HEIGHT))
		dialog.add_theme_constant_override("buttons_min_width", 190 if tall > 0 else 140)
	else:
		dialog.remove_theme_constant_override("buttons_min_height")
		dialog.remove_theme_constant_override("buttons_min_width")
	_fit_scroll(dialog)
	dialog.size = Vector2i(COMPACT_SIZE.x - 16, 0) if compact else dialog.get_meta("wide_size")

# Contents in a scroll box are shown whole if the screen has the room, and
# scroll if it doesn't (the New Game dialog on a phone).
func _fit_scroll(dialog: AcceptDialog) -> void:
	for scroll in dialog.find_children("*", "ScrollContainer", false, false):
		var room := main.get_viewport_rect().size.y - DIALOG_FRAME
		scroll.custom_minimum_size.y = minf(scroll.get_child(0).get_combined_minimum_size().y, room)
