extends Button

@export var cell_index: int = 0

var mark: int = 0  # 0=empty, 1=X, 2=O

# The two sides' colors, and their winning cells': one of PALETTES, set by
# Main.show_palette. Profile.MARKS says what it takes to get each.
const PALETTES := {
	"classic": [Color(0.4, 0.8, 1.0), Color(1.0, 0.6, 0.4), Color(0.2, 0.5, 0.8), Color(0.7, 0.35, 0.15)],
	# High contrast: one light and one dark, so they differ by more than hue.
	"contrast": [Color(0.68, 0.91, 1.0), Color(0.93, 0.43, 0.04), Color(0.13, 0.4, 0.62), Color(0.42, 0.17, 0.0)],
	"meadow": [Color(0.56, 0.9, 0.47), Color(1.0, 0.56, 0.8), Color(0.22, 0.5, 0.2), Color(0.62, 0.24, 0.45)],
	"reef": [Color(0.28, 0.9, 0.82), Color(1.0, 0.5, 0.47), Color(0.1, 0.48, 0.45), Color(0.65, 0.23, 0.23)],
	"royal": [Color(0.74, 0.62, 1.0), Color(1.0, 0.77, 0.38), Color(0.4, 0.3, 0.7), Color(0.6, 0.42, 0.1)],
	"moonlight": [Color(0.91, 0.94, 0.99), Color(0.64, 0.56, 0.95), Color(0.43, 0.47, 0.56), Color(0.33, 0.25, 0.6)],
}
static var color_x: Color = PALETTES["classic"][0]
static var color_o: Color = PALETTES["classic"][1]
static var color_win_x: Color = PALETTES["classic"][2]
static var color_win_o: Color = PALETTES["classic"][3]

static func use_palette(id: String) -> void:
	color_x = PALETTES[id][0]
	color_o = PALETTES[id][1]
	color_win_x = PALETTES[id][2]
	color_win_o = PALETTES[id][3]

const COLOR_BG := Color(0.18, 0.18, 0.24)
const COLOR_HOVER := Color(0.22, 0.22, 0.30)
const COLOR_NEUTRAL := Color(0.88, 0.88, 0.94)  # Notakto's marks
const COLOR_DEAD := Color(0.95, 0.38, 0.4)
const COLOR_CURSOR := Color(1, 1, 1, 0.9)
const COLOR_BONUS := Color(1.0, 0.85, 0.2)
# The largest a mark is drawn. Marks scale with their cell (see
# `mark_font_for`), which ScreenLayout sizes to fill the screen.
const MAX_MARK_FONT_SIZE := 110
# This cell's mark size, set along with the cell's (set_size_px). BoardFX
# draws its moving pieces at the same size, so they land exactly on the
# cells' own marks.
var mark_font_size: int = MAX_MARK_FONT_SIZE

# The mark size for a `cell_px`-tall cell: about two thirds of the cell,
# never more than MAX_MARK_FONT_SIZE.
static func mark_font_for(cell_px: int) -> int:
	return mini(MAX_MARK_FONT_SIZE, int(cell_px * 0.66))

# Make this a `px` square, with its mark, ★ and tile tag to match. `width` is
# for the narrow gaps between Notakto's boards.
func set_size_px(px: int, width: float = px) -> void:
	custom_minimum_size = Vector2(width, px)
	mark_font_size = mark_font_for(px)
	add_theme_font_size_override("font_size", mark_font_size)
	_size_corners()

func _size_corners() -> void:
	var px := custom_minimum_size.y
	if bonus_icon != null:
		var star := clampi(int(px * 0.22), 14, 30)
		bonus_icon.add_theme_font_size_override("font_size", star)
		bonus_icon.offset_left = -star - 5.0
		bonus_icon.offset_bottom = star + 6.0
	if tile_label != null:
		var tag := clampi(int(px * 0.18), 12, 22)
		tile_label.add_theme_font_size_override("font_size", tag)
		tile_label.offset_top = -tag - 8.0

# A small yellow star shown in the top-right of the cell to mark a
# "bonus corner" — placing on one of these grants the current player +1
# arrow use. Managed by Main.gd via set_bonus().
var bonus_icon: Label = null

# The terrain tile under this cell (GameLogic.TILE_*), "" for plain ground.
# Set by Main.gd via set_tile(); every style below is drawn in the tile's
# colors, and closed tiles (wall, pit, gap) can't be clicked.
var tile: String = ""
# A small tag in the bottom-left naming the tile ("ice", "+1", ...).
var tile_label: Label = null

# How each tile looks: background, border, and its tag ("" for none).
const TILE_LOOKS := {
	"wall": {"bg": Color(0.36, 0.34, 0.31), "border": Color(0.52, 0.49, 0.44), "tag": ""},
	"pit": {"bg": Color(0.04, 0.04, 0.06), "border": Color(0.14, 0.14, 0.18), "tag": ""},
	"ice": {"bg": Color(0.19, 0.3, 0.4), "border": Color(0.55, 0.8, 0.95), "tag": "ice"},
	"gold": {"bg": Color(0.27, 0.23, 0.11), "border": Color(1.0, 0.8, 0.3), "tag": "+1"},
	"trap": {"bg": Color(0.31, 0.13, 0.15), "border": Color(0.86, 0.36, 0.4), "tag": "trap"},
	"bolt": {"bg": Color(0.23, 0.25, 0.29), "border": Color(0.72, 0.76, 0.82), "tag": "bolt"},
	"fire": {"bg": Color(0.33, 0.14, 0.05), "border": Color(1.0, 0.48, 0.12), "tag": "fire"},
}
const CLOSED_TILES := ["wall", "pit", "void"]

# True while the Fog boss rule hides this cell (see set_fog).
var fogged := false
const COLOR_FOG_BORDER := Color(0.4, 0.41, 0.48)

# While the board's animations (BoardFX) draw this cell's piece somewhere on
# its way, the cell's own mark is covered up: see set_covered.
var _cover: Control = null

func setup(_index: int) -> void:
	cell_index = _index
	apply_base_style()
	# The keyboard's cursor (see Keyboard.gd).
	var cursor := StyleBoxFlat.new()
	cursor.draw_center = false
	cursor.border_color = COLOR_CURSOR
	cursor.set_border_width_all(4)
	cursor.set_corner_radius_all(10)
	add_theme_stylebox_override("focus", cursor)
	flat = false
	clip_contents = true

func apply_base_style() -> void:
	var style_normal := StyleBoxFlat.new()
	style_normal.bg_color = _tile_bg()
	style_normal.border_width_left = 2
	style_normal.border_width_right = 2
	style_normal.border_width_top = 2
	style_normal.border_width_bottom = 2
	style_normal.border_color = _tile_border(Color(0.3, 0.3, 0.4))
	style_normal.corner_radius_top_left = 10
	style_normal.corner_radius_top_right = 10
	style_normal.corner_radius_bottom_left = 10
	style_normal.corner_radius_bottom_right = 10
	add_theme_stylebox_override("normal", style_normal)

	var style_hover := StyleBoxFlat.new()
	style_hover.bg_color = _tile_bg().lightened(0.08) if TILE_LOOKS.has(tile) else COLOR_HOVER
	style_hover.border_width_left = 2
	style_hover.border_width_right = 2
	style_hover.border_width_top = 2
	style_hover.border_width_bottom = 2
	style_hover.border_color = _tile_border(Color(0.5, 0.5, 0.65))
	style_hover.corner_radius_top_left = 10
	style_hover.corner_radius_top_right = 10
	style_hover.corner_radius_bottom_left = 10
	style_hover.corner_radius_bottom_right = 10
	add_theme_stylebox_override("hover", style_hover)

	var style_pressed := StyleBoxFlat.new()
	style_pressed.bg_color = Color(0.25, 0.25, 0.32)
	style_pressed.border_width_left = 2
	style_pressed.border_width_right = 2
	style_pressed.border_width_top = 2
	style_pressed.border_width_bottom = 2
	style_pressed.border_color = Color(0.5, 0.5, 0.65)
	style_pressed.corner_radius_top_left = 10
	style_pressed.corner_radius_top_right = 10
	style_pressed.corner_radius_bottom_left = 10
	style_pressed.corner_radius_bottom_right = 10
	add_theme_stylebox_override("pressed", style_pressed)

	# A closed tile is always disabled, so its disabled look is the tile.
	if is_closed():
		add_theme_stylebox_override("disabled", style_normal.duplicate())

# `color` is Main.mark_color's; left out, it's the player's own.
func set_mark(player: int, color: Color = color_x if player == 1 else color_o) -> void:
	mark = player
	text = "X" if player == 1 else "O"
	add_theme_color_override("font_color", color)
	# A placed mark disables the button, and a disabled button draws its text
	# in the theme's grey "disabled" color, so the mark needs its color there
	# too or every mark shows up grey.
	add_theme_color_override("font_disabled_color", color)
	add_theme_font_size_override("font_size", mark_font_size)
	disabled = true

	# Dim the disabled style so it looks the same
	var style_dis := StyleBoxFlat.new()
	style_dis.bg_color = _tile_bg()
	style_dis.border_width_left = 2
	style_dis.border_width_right = 2
	style_dis.border_width_top = 2
	style_dis.border_width_bottom = 2
	style_dis.border_color = _tile_border(Color(0.3, 0.3, 0.4))
	style_dis.corner_radius_top_left = 10
	style_dis.corner_radius_top_right = 10
	style_dis.corner_radius_bottom_left = 10
	style_dis.corner_radius_bottom_right = 10
	add_theme_stylebox_override("disabled", style_dis)

# Outline the cell as a target for an item (the run's Eraser, Convert, Pin
# and Swap), in the color of `player`, whose mark it is: O's marks you can
# pick stand out from your own. Passing false puts the base style back.
# Main.gd's _refresh_cells also resets it.
func set_target(on: bool, player: int = 2) -> void:
	if not on:
		apply_base_style()
		return
	for state in ["normal", "hover"]:
		var style := StyleBoxFlat.new()
		style.bg_color = COLOR_HOVER if state == "hover" else COLOR_BG
		style.set_border_width_all(3)
		style.border_color = color_x if player == 1 else color_o
		style.set_corner_radius_all(10)
		add_theme_stylebox_override(state, style)

func highlight_win(player: int) -> void:
	var bg = color_win_x if player == 1 else color_win_o
	var border = color_x if player == 1 else color_o

	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_width_left = 3
	style.border_width_right = 3
	style.border_width_top = 3
	style.border_width_bottom = 3
	style.border_color = border
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	add_theme_stylebox_override("disabled", style)

	var txt_color = color_x if player == 1 else color_o
	add_theme_color_override("font_disabled_color", txt_color)

# Close the cell: its Notakto board is dead. `on_line` is for the cells of the
# line that killed it. reset() undoes it.
func set_dead(on_line: bool) -> void:
	disabled = true
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_DEAD.darkened(0.75) if on_line else COLOR_BG.darkened(0.45)
	style.border_color = COLOR_DEAD.darkened(0.35) if on_line else COLOR_BG
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	add_theme_stylebox_override("disabled", style)
	add_theme_color_override("font_disabled_color", COLOR_DEAD if on_line else COLOR_NEUTRAL.darkened(0.6))

func reset() -> void:
	mark = 0
	fogged = false
	text = ""
	disabled = is_closed()
	remove_theme_color_override("font_color")
	remove_theme_color_override("font_disabled_color")
	remove_theme_stylebox_override("disabled")
	apply_base_style()

# Lay terrain under this cell: `kind` is a GameLogic.TILE_* value or "" for
# plain ground, `tooltip` what it does. Closed tiles (wall, pit, gap) are
# disabled for good; a gap isn't drawn at all, which is how odd-shaped
# boards get their shape.
func set_tile(kind: String, tooltip: String = "") -> void:
	tile = kind
	tooltip_text = tooltip
	var gap := kind == "void"
	modulate = Color(1, 1, 1, 0) if gap else Color(1, 1, 1, 1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if gap else Control.MOUSE_FILTER_STOP
	if is_closed():
		disabled = true
	elif mark == 0:
		disabled = false
	apply_base_style()
	var tag: String = TILE_LOOKS.get(kind, {}).get("tag", "")
	if tile_label == null:
		if tag == "":
			return
		tile_label = Label.new()
		tile_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Bottom-left corner, clear of the ★ in the top-right.
		tile_label.anchor_left = 0.0
		tile_label.anchor_right = 0.0
		tile_label.anchor_top = 1.0
		tile_label.anchor_bottom = 1.0
		tile_label.offset_left = 6.0
		tile_label.offset_right = 60.0
		tile_label.offset_top = -20.0
		tile_label.offset_bottom = -3.0
		add_child(tile_label)
		_size_corners()
	tile_label.text = tag
	tile_label.visible = tag != ""
	if tag != "":
		tile_label.add_theme_color_override("font_color", TILE_LOOKS[kind]["border"])

# Show how many turns the piece on this fire tile has left (only the number,
# which stays clear of the mark on a small cell), or 0 for none.
func set_fuse(turns: int) -> void:
	if tile_label == null or tile != "fire":
		return
	tile_label.text = "fire" if turns <= 0 else str(turns)
	tile_label.add_theme_color_override("font_color", TILE_LOOKS["fire"]["border"] if turns <= 0 else Color(1.0, 0.92, 0.4))

# Hide this cell under the Fog boss rule, or bring it back. A fogged cell
# shows a uniform grey whatever is on it (so the computer's marks there
# can't be seen), keeps its terrain tag so the ground stays readable, and
# takes clicks and hovers like an empty cell so it doesn't give a hidden
# mark away. Main.gd re-fogs after every move, so this re-applies each time.
func set_fog(on: bool) -> void:
	if is_closed():
		on = false
	if on:
		fogged = true
		text = ""
		for state in ["normal", "hover", "pressed", "disabled"]:
			var style := StyleBoxFlat.new()
			style.bg_color = _tile_bg().darkened(0.15).lerp(Color(0.33, 0.34, 0.4), 0.55)
			if state == "hover":
				style.bg_color = style.bg_color.lightened(0.08)
			style.set_border_width_all(2)
			style.border_color = COLOR_FOG_BORDER
			style.set_corner_radius_all(10)
			add_theme_stylebox_override(state, style)
		disabled = false
	elif fogged:
		fogged = false
		var held := mark
		remove_theme_stylebox_override("disabled")
		apply_base_style()
		if held != 0:
			set_mark(held)
		else:
			disabled = false

# Cover this cell's mark, or uncover it. The cover is a patch of the cell's
# own current look (whatever state it's drawn in) laid over its text, under
# the ★ and the tile tag, so the cell looks empty while BoardFX draws the
# piece moving. It changes nothing else: the text, colors, disabled state and
# clicks stay exactly as the game set them.
func set_covered(on: bool) -> void:
	if _cover == null:
		if not on:
			return
		_cover = Control.new()
		_cover.name = "Cover"
		_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_cover.draw.connect(_draw_cover)
		add_child(_cover)
		# First child, so the ★ and the tile tag still draw over it.
		move_child(_cover, 0)
	_cover.visible = on
	if on:
		_cover.queue_redraw()

func is_covered() -> bool:
	return _cover != null and _cover.visible

func _draw_cover() -> void:
	var state := "normal"
	match get_draw_mode():
		DRAW_DISABLED:
			state = "disabled"
		DRAW_HOVER:
			state = "hover"
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			state = "pressed"
	_cover.draw_style_box(get_theme_stylebox(state), Rect2(Vector2.ZERO, size))

# True for tiles no piece can sit on.
func is_closed() -> bool:
	return CLOSED_TILES.has(tile)

func _tile_bg() -> Color:
	return TILE_LOOKS[tile]["bg"] if TILE_LOOKS.has(tile) else COLOR_BG

func _tile_border(plain: Color) -> Color:
	return TILE_LOOKS[tile]["border"] if TILE_LOOKS.has(tile) else plain

# Show or hide the small yellow star that marks a "bonus corner". Called
# by Main.gd; it creates the Label lazily on first use and then toggles
# visibility. The star is rendered above the button text in the top-right.
func set_bonus(enabled: bool) -> void:
	if bonus_icon == null:
		if not enabled:
			return
		bonus_icon = Label.new()
		bonus_icon.text = "★"
		bonus_icon.add_theme_color_override("font_color", COLOR_BONUS)
		bonus_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Anchor the label to the button's top-right corner explicitly.
		bonus_icon.anchor_left = 1.0
		bonus_icon.anchor_right = 1.0
		bonus_icon.anchor_top = 0.0
		bonus_icon.anchor_bottom = 0.0
		bonus_icon.offset_left = -22.0
		bonus_icon.offset_right = -4.0
		bonus_icon.offset_top = 2.0
		bonus_icon.offset_bottom = 24.0
		bonus_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bonus_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(bonus_icon)
		_size_corners()
	bonus_icon.visible = enabled
