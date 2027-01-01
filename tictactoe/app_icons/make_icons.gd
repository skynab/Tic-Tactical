extends SceneTree

# Draws the app icons in this folder from icon.svg: for a phone's home screen,
# which cuts its own corners, and for a Mac, which wants them cut, with a margin.
# Run it after changing icon.svg. From the repo root:
#
#   godot --headless --path tictactoe --script res://app_icons/make_icons.gd
#
# Only the exports use these, so a .gdignore keeps them out of the game itself.

const CORNERS := " rx=\"16\""

func _initialize() -> void:
	var svg := FileAccess.get_file_as_string("res://icon.svg")
	if not svg.contains(CORNERS):
		printerr("icon.svg's background isn't as this expects")
		quit(1)
		return
	# Android may cut it to a circle, so the drawing keeps to the middle.
	for size in [144, 180, 512]:
		_save(_draw(svg.replace(CORNERS, ""), size, 0.8), "phone_%d" % size, Color("1e1e28"))
	_save(_draw(svg.replace(CORNERS, " rx=\"28\""), 1024, 0.805), "mac_1024", Color.TRANSPARENT)
	quit()

# The drawing at `share` of a `size` square, and the space around it clear.
func _draw(svg: String, size: int, share: float) -> Image:
	var image := Image.new()
	image.load_svg_from_string(svg, roundi(size * share) / 128.0)
	image.convert(Image.FORMAT_RGBA8)
	var out := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	out.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), (out.get_size() - image.get_size()) / 2)
	return out

func _save(image: Image, file: String, behind: Color) -> void:
	var out := Image.create_empty(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
	out.fill(behind)
	out.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
	out.save_png("res://app_icons/%s.png" % file)
