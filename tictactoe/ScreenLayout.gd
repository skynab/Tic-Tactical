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
const MIN_CELL := 28
const MAX_CELL := 170
# In the compact layout, a run's build readout folds behind a Details button rather than
# squeeze the cells below this, about the smallest that's easy to tap.
const MIN_TOUCH_CELL := 56

var main: Main
var compact := false
# True while the run's build readout is folded behind the Details button.
var build_folded := false
var _fit_queued := false
var _details_button: Button
var _details_dialog: AcceptDialog
# The wide layout's panel; the run's build readout scrolls inside it if a long
# one runs out of room.
var _side: VBoxContainer
var _side_scroll: ScrollContainer
# The column's rows in their scene order, to put back for the compact layout.
var _rows: Array[Node] = []
var _applied := false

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
	_details_button = Button.new()
	_details_button.text = "Details"
	_details_button.visible = false
	_details_button.custom_minimum_size = Vector2(84, 40)
	_details_button.pressed.connect(_show_details)
	main.run_mode.run_row.add_child(_details_button)
	_details_dialog = AcceptDialog.new()
	_details_dialog.title = "This round"
	_details_dialog.dialog_autowrap = true
	add_child(_details_dialog)
	get_window().size_changed.connect(update)
	_vbox().minimum_size_changed.connect(_on_content_grew)
	main.points_row.visibility_changed.connect(_sync_points)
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
	if want != compact or not _applied:
		_applied = true
		_apply(want)
	queue_fit()

# A text size for the current layout, from the wide one's.
func text_px(px: int) -> int:
	return px + COMPACT_TEXT if compact and px <= SMALL_TEXT else px

# ---------------------------------------------------------------------------
# The two layouts
# ---------------------------------------------------------------------------

func _apply(on: bool) -> void:
	compact = on
	get_window().content_scale_size = COMPACT_SIZE if on else design_size()
	var vbox := _vbox()
	vbox.add_theme_constant_override("separation", 5)
	_place_rows()

	for control in main.find_children("*", "Control", true, false):
		_scale_text(control)
		_limit_width(control)

	# Arrows left and points sit either side of the turn boxes.
	var turn_row: HBoxContainer = main.get_node("VBox/TurnIndicatorRow")
	turn_row.add_theme_constant_override("separation", 10 if on else 20)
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
		column.custom_minimum_size.x = 130 if on else 170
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
	status.custom_minimum_size.y = 64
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

	# The buttons share the width: one line of four, or two of two.
	var row: GridContainer = main.get_node("%ButtonRow")
	row.columns = 4 if on else 2
	row.size_flags_horizontal = Control.SIZE_FILL
	row.add_theme_constant_override("h_separation", 6 if on else 10)
	row.add_theme_constant_override("v_separation", 10)
	for button in row.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 56 if on else 50)
		button.add_theme_font_size_override("font_size", 17 if on else 19)
	main.mp_lobby_edit.custom_minimum_size.x = 150 if on else 180
	main.mp_toggle.custom_minimum_size.y = TOUCH_HEIGHT if on else 36
	var box := main.get_node("ConfigDialog/ConfigScroll/ConfigBox/Columns")
	box.vertical = on
	# Tight enough that each number box stays on the line with its label.
	main.mnk_row.add_theme_constant_override("h_separation", 3 if on else 8)
	box.get_node("Left/WinRuleRow").add_theme_constant_override("h_separation", 3 if on else 10)
	main.win_mode_option.custom_minimum_size.x = 165 if on else 190
	box.get_node("Right/PatternGrid").add_theme_constant_override("h_separation", 4 if on else 12)
	# Two tiles to a line, or one in the compact layout.
	box.get_node("Left/TileGrid").columns = 4 if on else 8
	main.run_mode.run_map_button.custom_minimum_size = Vector2(72, 40)
	sync_run()
	main.run_mode.relayout()

# Everything but the board and what goes with it lives in the side panel in the
# wide layout, and in the column, in its scene order, in the compact one.
func _place_rows() -> void:
	var run: RunController = main.run_mode
	_side.visible = not compact
	if compact:
		for i in range(_rows.size()):
			if _rows[i].get_parent() != _vbox():
				_rows[i].reparent(_vbox(), false)
			_vbox().move_child(_rows[i], i)
		return
	run.run_build.reparent(_side_scroll, false)
	var above := [main.get_node("%Title"), main.get_node("%ScoreContainer"), run.run_row, run.threat_panel, run.items_row]
	var below := [main.mp_toggle, main.get_node("%MPRow"), main.mp_status_label, main.get_node("%ButtonRow")]
	for node in above + below:
		node.reparent(_side, false)
	_side.move_child(_side_scroll, above.size())

# A run's own bar takes the place of the title and the tally of rounds won.
func sync_run() -> void:
	var show: bool = not main.run_mode.is_active()
	main.get_node("%Title").visible = show
	main.get_node("%ScoreContainer").visible = show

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
		room.x = minf(room.x, WIDE_GROUP) - SIDE_WIDTH - 2 * MARGIN
	return room

# Put the side panel and the board next to each other, centered as a pair.
func _place_columns() -> void:
	var vbox := _vbox()
	if compact:
		vbox.offset_left = MARGIN
		vbox.offset_right = -MARGIN
		return
	var spare := maxf(0.0, main.get_viewport_rect().size.x - 2 * MARGIN - WIDE_GROUP) / 2
	_side.offset_left = MARGIN + spare
	_side.offset_right = _side.offset_left + SIDE_WIDTH
	vbox.offset_left = _side.offset_right + 2 * MARGIN
	vbox.offset_right = -MARGIN - spare

# Make the cells as large as the space around everything else allows.
func fit() -> void:
	if main.cells.is_empty():
		return
	var vbox := _vbox()
	var grid: GridContainer = main.grid_container
	_place_columns()
	_fold_build()
	var other := vbox.get_combined_minimum_size().y - grid.get_combined_minimum_size().y
	var px := cell_size(_room() - Vector2(2.0 * (main.shift_left_button.size.x + GAP), other),
		main.grid_cols, main.grid_rows)
	for cell in main.cells:
		cell.set_size_px(px)
	# Arrows as long as the board's sides: easy to hit with a thumb.
	var width := px * main.grid_cols + GAP * (main.grid_cols - 1)
	main.shift_up_button.custom_minimum_size = Vector2(width, TOUCH_HEIGHT)
	main.shift_down_button.custom_minimum_size = Vector2(width, TOUCH_HEIGHT)

# Fold the run's build readout away if the board needs its room.
func _fold_build() -> void:
	var build: Control = main.run_mode.run_build
	var active: bool = main.run_mode.is_active()
	build_folded = false
	if compact and active:
		var vbox := _vbox()
		var other := vbox.get_combined_minimum_size().y - main.grid_container.get_combined_minimum_size().y
		if not build.visible:
			other += build.get_combined_minimum_size().y + vbox.get_theme_constant("separation")
		build_folded = cell_size(Vector2(INF, _room().y - other), main.grid_cols, main.grid_rows) < MIN_TOUCH_CELL
	build.visible = active and not build_folded
	_details_button.visible = build_folded

func _show_details() -> void:
	var lines: Array[String] = []
	for label in main.run_mode.run_build.get_children():
		if label is Label and label.visible and label.text != "":
			lines.append(label.text)
	_details_dialog.dialog_text = "\n\n".join(lines)
	popup(_details_dialog)

# The largest square cell that fits a `cols` x `rows` board in `room`.
static func cell_size(room: Vector2, cols: int, rows: int) -> int:
	var across := (room.x - GAP * (cols - 1)) / cols
	var down := (room.y - GAP * (rows - 1)) / rows
	return clampi(int(minf(across, down)), MIN_CELL, MAX_CELL)

# ---------------------------------------------------------------------------
# Dialogs
# ---------------------------------------------------------------------------

# Open `dialog` centered, no wider than the screen and as tall as it needs.
func popup(dialog: AcceptDialog) -> void:
	if not dialog.has_meta("wide_size"):
		dialog.set_meta("wide_size", dialog.size)
	# The dialog sizes its own buttons, from these.
	if compact:
		dialog.add_theme_constant_override("buttons_min_height", TOUCH_HEIGHT)
		dialog.add_theme_constant_override("buttons_min_width", 140)
	else:
		dialog.remove_theme_constant_override("buttons_min_height")
		dialog.remove_theme_constant_override("buttons_min_width")
	var wide: Vector2i = dialog.get_meta("wide_size")
	_fit_scroll(dialog)
	dialog.size = Vector2i(COMPACT_SIZE.x - 16, 0) if compact else wide
	dialog.popup_centered()
	if not compact and dialog.find_children("*", "ScrollContainer", false, false).is_empty():
		return
	# Wrapped text has its real height now; close up around it.
	await get_tree().process_frame
	if is_instance_valid(dialog) and dialog.visible:
		_fit_scroll(dialog)
		dialog.size = Vector2i(COMPACT_SIZE.x - 16, 0) if compact else wide
		dialog.move_to_center()

# Contents in a scroll box are shown whole if the screen has the room, and
# scroll if it doesn't (the New Game dialog on a phone).
func _fit_scroll(dialog: AcceptDialog) -> void:
	for scroll in dialog.find_children("*", "ScrollContainer", false, false):
		var room := main.get_viewport_rect().size.y - DIALOG_FRAME
		scroll.custom_minimum_size.y = minf(scroll.get_child(0).get_combined_minimum_size().y, room)
