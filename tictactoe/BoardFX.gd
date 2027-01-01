class_name BoardFX
extends Control

# The board's animations, the arrow preview and the board's sounds: a layer
# drawn over the board (it sits on the Main scene, above the board and below
# the run's map) that shows what the rules just did.
#
# It is purely visual. By the time anything here is asked to play, the game has
# already changed the board, the cells and the turn, synchronously; nothing in
# the game waits on an animation, and nothing here changes the game. That's
# what lets the tests call _on_cell_pressed or _on_shift and check the board on
# the next line, and lets the computer's thinking delay run alongside.
#
# How it shows a change that has already happened: every change is a *beat*
# that knows the board from just before it. While beats are playing, each cell
# that holds a mark is covered (Cell.set_covered: a patch of the cell's own
# look over its text) and the pieces are drawn here instead, as ghosts, from
# the playing beat's board, moving as the beat says. When the last beat ends
# the covers come off and the cells, which were right all along, show through.
# Beats play one after another, so an arrow press followed by a Quake reads as
# two moves; if they pile up (fast hot-seat play), they play faster.
#
# Positions are in cell units, Vector2(column, row), so a piece can be drawn
# off the board's edge or partway between cells.

const CellScript = preload("res://Cell.gd")

# ---- Timing, in seconds ----
const SLIDE_TIME := 0.22      # a one-cell slide
const SLIDE_EXTRA := 0.075    # each further cell of an ice slide
const SINK_TIME := 0.24       # a piece dropping into a pit or gap
const QUAKE_JOLT := 0.18      # the board shaking before a Quake's slide
const PLACE_TIME := 0.14      # a mark stamped onto its cell
const DROP_TIME := 0.09       # a Gravity drop, plus DROP_EXTRA a cell
const DROP_EXTRA := 0.05
const LAND_TIME := 0.12       # the squash when a dropped mark lands
const ERASE_TIME := 0.34
const IGNITE_TIME := 0.5     # the ground catching fire
const BURN_TIME := 0.7       # a piece going up in flames
const FLIP_TIME := 0.3        # Convert and the Thief's steal
const WALL_TIME := 0.45       # a Closing In wall rising
const ROTATE_TIME := 0.45
const SWAP_TIME := 0.42       # the Swap item's two marks trading places
const PIN_TIME := 0.2         # a bolt going down under a mark (Pin, Anchor)
const SCORE_TIME := 1.5       # a scored shape staying lit
const SCORE_EACH := 0.9       # ...or this long each, when several score together
const RECAP_EACH := 1.5       # each scored shape's turn, once the round is over
const SCORE_HOLD := 0.6       # ...and holding up the next move, so it's seen in place
const COLOR_BOLT := Color(0.72, 0.76, 0.82)
# Queued animation past this many seconds plays faster to catch up, and the
# queue never holds more than MAX_QUEUE beats (the oldest waiting ones go).
const MAX_BACKLOG := 0.7
const MAX_QUEUE := 10

const ARROWS := {"up": "▲", "down": "▼", "left": "◀", "right": "▶"}
const COLOR_UNPAID := Color(0.62, 0.62, 0.68)  # a shape that wouldn't pay
# What the arrow preview leaves behind: old places and trails.
const COLOR_GONE := Color(0.7, 0.7, 0.75)
const GONE_ALPHA := 0.3
const COLOR_LOST := Color(1.0, 0.38, 0.38)
const COLOR_ICE := Color(0.72, 0.9, 1.0)
const COLOR_TRAP := Color(0.95, 0.3, 0.35)
const COLOR_DUST := Color(0.7, 0.66, 0.58)

# The sounds, each a list of voices mixed together (see make_sound).
const SOUNDS := {
	"place": [
		{"wave": "sine", "f0": 520.0, "f1": 430.0, "dur": 0.11, "vol": 0.5},
		{"wave": "noise", "dur": 0.025, "vol": 0.25, "smooth": 0.4}],
	"slide": [
		{"wave": "noise", "dur": 0.2, "vol": 0.55, "smooth": 0.85, "attack": 0.05},
		{"wave": "sine", "f0": 240.0, "f1": 170.0, "dur": 0.17, "vol": 0.16, "attack": 0.03}],
	"ice": [
		{"wave": "noise", "dur": 0.34, "vol": 0.3, "smooth": 0.5, "attack": 0.06},
		{"wave": "sine", "f0": 1300.0, "f1": 1750.0, "dur": 0.32, "vol": 0.07, "attack": 0.06}],
	"fall": [{"wave": "sine", "f0": 620.0, "f1": 140.0, "dur": 0.26, "vol": 0.38}],
	"off": [
		{"wave": "noise", "dur": 0.15, "vol": 0.4, "smooth": 0.7},
		{"wave": "sine", "f0": 420.0, "f1": 250.0, "dur": 0.13, "vol": 0.16}],
	"quake": [
		{"wave": "sine", "f0": 58.0, "f1": 44.0, "dur": 0.55, "vol": 0.6, "attack": 0.03},
		{"wave": "noise", "dur": 0.5, "vol": 0.9, "smooth": 0.96, "attack": 0.02}],
	"wall": [
		{"wave": "sine", "f0": 110.0, "f1": 52.0, "dur": 0.34, "vol": 0.6},
		{"wave": "noise", "dur": 0.26, "vol": 0.7, "smooth": 0.93}],
	"erase": [{"wave": "noise", "dur": 0.3, "vol": 0.45, "smooth": 0.6, "wobble": 16.0}],
	"burn": [
		{"wave": "noise", "dur": 0.65, "vol": 0.5, "smooth": 0.75, "attack": 0.08, "wobble": 23.0},
		{"wave": "sine", "f0": 190.0, "f1": 70.0, "dur": 0.5, "vol": 0.2, "attack": 0.05}],
	"flip": [
		{"wave": "sine", "f0": 500.0, "f1": 520.0, "dur": 0.07, "vol": 0.32},
		{"wave": "sine", "f0": 760.0, "f1": 790.0, "dur": 0.09, "vol": 0.32, "delay": 0.11}],
	"trap": [{"wave": "square", "f0": 190.0, "f1": 140.0, "dur": 0.2, "vol": 0.16}],
	"score": [
		{"wave": "sine", "f0": 660.0, "f1": 660.0, "dur": 0.12, "vol": 0.3},
		{"wave": "sine", "f0": 990.0, "f1": 990.0, "dur": 0.2, "vol": 0.3, "delay": 0.1}],
	"pin": [
		{"wave": "square", "f0": 1250.0, "f1": 1180.0, "dur": 0.05, "vol": 0.1},
		{"wave": "sine", "f0": 1900.0, "f1": 1850.0, "dur": 0.12, "vol": 0.22, "delay": 0.03}],
}
# How long a phone buzzes, in milliseconds, for the sounds it buzzes along
# with. "place" is only for marks of your own.
const BUZZES := {
	"place": 12, "score": 35, "off": 25, "fall": 25, "flip": 25, "erase": 25, "burn": 50, "trap": 70, "wall": 60, "quake": 180,
}
const SOUND_RATE := 22050
const SOUND_VOLUME_DB := -9.0

var main: Main
# Whether the effects are on (see Main.apply_sound). Nothing plays in a headless run (the tests)
# whatever it says.
var sound_on := true
var _can_play := true
# From the Settings screen (see SettingsDialog): how loud, 0 to 1, and how fast
# the animations play, where 0 leaves out the movement.
var volume := 1.0
# Whether this device can buzz, and whether the player lets it.
var can_vibrate := false
var vibration := true
var last_buzz := ""
var pace := 1.0

# The beats still to play; the first is playing (see _start_beat).
var _queue: Array = []
var _beat_t := 0.0
# Sounds the playing beat has yet to make: [seconds into it, name, pitch].
var _sounds_due: Array = []
# Short effects that run alongside the beats (ripples, dust, flashes, a
# floating "+1"), each {"kind", "t", "dur", ...}; "t" starts below 0 for one
# that waits.
var _effects: Array = []
# The shapes being gone through now the round is over (see play_recap), which
# one is lit, and for how long it has been.
var _recap: Array = []
var _recap_at := 0
var _recap_t := 0.0
# The arrow preview while one is up, else {} (see show_preview).
var _preview: Dictionary = {}
# What the move being looked at would score, else {} (see show_forecast).
var _forecast: Dictionary = {}
# Cells this layer has covered, by index.
var _covered: Dictionary = {}
var _players: Array = []
var _next_player := 0
static var _sound_cache: Dictionary = {}

func setup(board_owner: Main) -> void:
	main = board_owner
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_can_play = DisplayServer.get_name() != "headless"
	can_vibrate = OS.has_feature("mobile") or OS.has_feature("web") \
		and bool(JavaScriptBridge.eval("'vibrate' in navigator && matchMedia('(pointer: coarse)').matches", true))
	set_process(false)
	# The strikes through dead boards stay put, so they have to follow the board.
	main.grid_container.sort_children.connect(queue_redraw)
	main.grid_container.item_rect_changed.connect(queue_redraw)

# ---------------------------------------------------------------------------
# What the game asks for
# ---------------------------------------------------------------------------

# True while beats are queued or playing.
func is_playing() -> bool:
	return not _queue.is_empty()

# The kinds of the beats queued, playing one first ("shift", "quake", "place",
# "drop", "fail_drop", "trap", "erase", "flip", "wall", "rotate").
func queued_kinds() -> Array:
	return _queue.map(func(beat): return String(beat["kind"]))

func has_preview() -> bool:
	return not _preview.is_empty()

# The board the arrow preview shows (where every piece would end up), or []
# when no preview is up.
func preview_board() -> Array:
	return _preview.get("after", [])

# Drop everything: the queue, the effects, the preview, the covers. For a new
# board, whose cells may not be the ones the beats were about.
func clear() -> void:
	_queue.clear()
	_effects.clear()
	_sounds_due.clear()
	_preview = {}
	_forecast = {}
	_recap = []
	_beat_t = 0.0
	_sync_covers()
	_covered.clear()
	queue_redraw()
	set_process(false)

# The board shifted `direction` (an arrow press, or a Quake when `quake`).
# `before` is the board just before it, `trips` the pieces' trips from
# BoardMotion.shift_moves with the same arguments.
func play_shift(before: Array, trips: Array, direction: String, quake: bool = false) -> void:
	var step := Vector2(BoardMotion.STEPS.get(direction, Vector2i.ZERO))
	var t0 := QUAKE_JOLT if quake else 0.0
	var beat := _beat("quake" if quake else "shift", before, BoardMotion.board_after(trips, before.size()))
	beat["t0"] = t0
	beat["step"] = step
	var cols: int = main.grid_cols
	var end := t0
	var slid := false
	var iced := false
	var bolted: Dictionary = {}
	for trip in trips:
		var from := int(trip["from"])
		var fate := String(trip["fate"])
		if fate == BoardMotion.FATE_STAY:
			# Bolted down, or off the line a Nudge slides: not pushed at all,
			# so not nudged either.
			if trip.get("held", false) or GameLogic.tile_at(main.tiles, from) == GameLogic.TILE_BOLT:
				bolted[from] = true
			continue
		beat["moving"][from] = true
		var cells_moved: int = trip["path"].size()
		var a := _cell_vec(from, cols)
		var track := _track(int(trip["piece"]), from, int(trip["to"]), a, a, t0)
		match fate:
			BoardMotion.FATE_MOVE:
				track["to"] = _cell_vec(int(trip["to"]), cols)
			BoardMotion.FATE_FELL:
				track["to"] = _cell_vec(int(trip["path"][-1]), cols)
				track["sink"] = SINK_TIME
			BoardMotion.FATE_OFF, BoardMotion.FATE_WRAP:
				# Out past the edge, fading as it crosses the last cell.
				cells_moved += 1
				track["to"] = Vector2(BoardMotion.beyond(int(trip["exit"]), cols, direction))
				track["to_cell"] = -1
				track["fade_from"] = float(cells_moved - 1) / float(cells_moved)
		track["dur"] = SLIDE_TIME + SLIDE_EXTRA * (cells_moved - 1)
		if cells_moved > 1:
			# A longer slide (ice) glides to a stop instead of snapping.
			track["trans"] = Tween.TRANS_SINE
			track["ice"] = true
			iced = true
		beat["tracks"].append(track)
		slid = true
		var arrive: float = t0 + float(track["dur"])
		end = maxf(end, arrive + float(track["sink"]))
		if fate == BoardMotion.FATE_FELL or fate == BoardMotion.FATE_OFF:
			# A lost piece makes a sound as it drops in or crosses the edge,
			# tagged with its track: only the first one that's drawn plays
			# (see _start_beat), so the fog's hidden marks stay silent.
			var lost_time := arrive if fate == BoardMotion.FATE_FELL else arrive - SLIDE_TIME * 0.5
			beat["sounds"].append([maxf(lost_time, t0), "fall" if fate == BoardMotion.FATE_FELL else "off",
				1.0, beat["tracks"].size() - 1])
		if fate == BoardMotion.FATE_WRAP:
			# ...and back in on the far edge as it goes out, as if the board
			# went round.
			var far := _cell_vec(int(trip["to"]), cols)
			var entry := _track(int(trip["piece"]), -1, int(trip["to"]), far - step, far, arrive - SLIDE_TIME)
			entry["dur"] = SLIDE_TIME
			entry["fade_in"] = true
			beat["tracks"].append(entry)
	beat["bolted"] = bolted
	beat["nudge"] = step
	if quake:
		beat["effects"].append({"kind": "banner", "text": ARROWS.get(direction, ""), "dur": t0 + SLIDE_TIME + 0.15})
		beat["sounds"].append([0.0, "quake", 1.0])
	# Even a press that moves nothing nudges the pieces, so it shows.
	end = maxf(end, t0 + SLIDE_TIME)
	if slid:
		beat["sounds"].append([t0, "ice" if iced else "slide", 1.0])
	beat["dur"] = end
	_queue_beat(beat)

# A mark went down: `piece` clicked onto `clicked` and came to rest on
# `landed` (the same cell, unless Gravity dropped it). `before` is the board
# without it.
# `player` is who placed it, where the mark itself doesn't say (Notakto).
func play_place(before: Array, clicked: int, landed: int, piece: int, player: int = piece) -> void:
	var after: Array = before.duplicate()
	if landed >= 0 and landed < after.size():
		after[landed] = piece
	var pitch := 1.12 if player == 1 else 0.9
	if not main._is_ai_turn() and not main.applying_remote:
		buzz("place")
	if clicked == landed:
		var beat := _beat("place", before, after)
		beat["index"] = landed
		beat["piece"] = piece
		beat["dur"] = PLACE_TIME
		beat["effects"].append(_ripple(landed, player, 0.0))
		beat["sounds"].append([0.0, "place", pitch])
		_queue_beat(beat)
		return
	# Gravity: it appears where it was clicked and falls down the column.
	var cols: int = main.grid_cols
	var beat := _beat("drop", before, after)
	var cells_fallen := absi(landed / cols - clicked / cols)
	var track := _track(piece, clicked, landed, _cell_vec(clicked, cols), _cell_vec(landed, cols), 0.0)
	track["dur"] = DROP_TIME + DROP_EXTRA * cells_fallen
	track["trans"] = Tween.TRANS_QUAD
	track["ease"] = Tween.EASE_IN
	track["fade_in"] = true
	track["squash"] = LAND_TIME
	track["column"] = true
	beat["tracks"].append(track)
	beat["focus"] = [landed, piece]
	beat["dur"] = float(track["dur"]) + LAND_TIME
	beat["effects"].append(_ripple(landed, piece, float(track["dur"])))
	beat["sounds"].append([float(track["dur"]), "place", pitch])
	_queue_beat(beat)

# A Gravity placement on `clicked` that was refused because the mark would
# fall into a hole: show it falling in, so it's clear why. `path` is
# BoardMotion.drop_path's, ending in the hole. Nothing on the board changed.
func play_failed_drop(before: Array, clicked: int, path: Array, piece: int) -> void:
	if path.is_empty():
		return
	var cols: int = main.grid_cols
	var hole := int(path[-1])
	var beat := _beat("fail_drop", before, before)
	var track := _track(piece, clicked, -1, _cell_vec(clicked, cols), _cell_vec(hole, cols), 0.0)
	track["dur"] = DROP_TIME + DROP_EXTRA * path.size()
	track["trans"] = Tween.TRANS_QUAD
	track["ease"] = Tween.EASE_IN
	track["fade_in"] = true
	track["sink"] = SINK_TIME
	track["column"] = true
	track["alpha"] = 0.7
	beat["tracks"].append(track)
	beat["dur"] = float(track["dur"]) + SINK_TIME
	beat["sounds"].append([float(track["dur"]), "fall", 1.0])
	_queue_beat(beat)

# A trap on `index` went off, handing `gainer` a point.
func play_trap(index: int, gainer: int) -> void:
	var beat := _beat("trap", main.board.duplicate(), main.board.duplicate())
	beat["effects"].append({"kind": "flash", "cell": index, "color": COLOR_TRAP, "dur": 0.4})
	beat["effects"].append({"kind": "float", "cell": index, "text": "+1",
		"color": CellScript.color_x if gainer == 1 else CellScript.color_o, "dur": 0.8})
	beat["sounds"].append([0.0, "trap", 1.0])
	_queue_beat(beat)

# `piece` scored a shape on `shape_cells` for `points`: its cells light up and
# the points float off the middle of it. The next move waits SCORE_HOLD to be
# drawn, or the board could slide out from under the lit cells right away;
# shapes scored together take turns, so it's clear which cells made which.
func play_score(shape_cells: Array, piece: int, points: int, title: String = "") -> void:
	var color: Color = CellScript.color_x if piece == 1 else CellScript.color_o
	var beat := _beat("score", main.board.duplicate(), main.board.duplicate())
	beat["piece"] = piece
	for index in shape_cells:
		beat["effects"].append({"kind": "score", "cell": int(index), "color": color, "dur": SCORE_TIME})
	beat["effects"].append({"kind": "float", "cell": int(shape_cells[shape_cells.size() / 2]),
		"text": ("%s +%d" % [Lang.t(title) if title != "" else "", points]).strip_edges(), "color": Color.WHITE, "size": 34 if title == "" else 26, "dur": SCORE_TIME})
	beat["sounds"].append([0.0, "score", 1.0])
	beat["dur"] = SCORE_HOLD
	if not _queue.is_empty() and String(_queue[-1]["kind"]) == "score":
		_queue[-1]["dur"] = SCORE_EACH
		for e in _queue[-1]["effects"]:
			e["dur"] = minf(float(e["dur"]), SCORE_EACH)
	_queue_beat(beat)

# The round is over: light up the shapes that paid, one after another, over and
# over until the board is cleared. `shapes` is Main.standing_shapes.
func play_recap(shapes: Array) -> void:
	_recap = shapes
	_recap_at = 0
	_recap_t = 0.0
	set_process(not shapes.is_empty() or is_processing())
	queue_redraw()

func recap_shape() -> Dictionary:
	return _recap[_recap_at] if not _recap.is_empty() else {}

# The mark on `index` was rubbed out (the Eraser). `before` still has it.
func play_erase(before: Array, index: int) -> void:
	var after: Array = before.duplicate()
	after[index] = 0
	var beat := _beat("erase", before, after)
	beat["index"] = index
	beat["piece"] = int(before[index])
	beat["moving"][index] = true
	beat["dur"] = ERASE_TIME
	beat["effects"].append({"kind": "puff", "cell": index, "dur": 0.4, "t": -ERASE_TIME * 0.45})
	beat["sounds"].append([0.0, "erase", 1.0])
	_queue_beat(beat)

# The mark on `index` burned up on its fire tile. `before` still has it.
func play_burn(before: Array, index: int) -> void:
	var after: Array = before.duplicate()
	after[index] = 0
	var beat := _beat("burn", before, after)
	beat["index"] = index
	beat["piece"] = int(before[index])
	beat["moving"][index] = true
	beat["dur"] = BURN_TIME
	beat["effects"].append({"kind": "flames", "cell": index, "dur": BURN_TIME})
	beat["effects"].append({"kind": "puff", "cell": index, "dur": 0.4, "t": -BURN_TIME * 0.7})
	beat["sounds"].append([0.0, "burn", 1.0])
	_queue_beat(beat)

# The mark on `index` turned from `from_piece` to `to_piece` (Convert, or the
# Thief's steal). `before` has the old mark.
func play_flip(before: Array, index: int, from_piece: int, to_piece: int) -> void:
	var after: Array = before.duplicate()
	after[index] = to_piece
	var beat := _beat("flip", before, after)
	beat["index"] = index
	beat["piece"] = from_piece
	beat["to_piece"] = to_piece
	beat["moving"][index] = true
	beat["dur"] = FLIP_TIME
	beat["effects"].append(_ripple(index, to_piece, FLIP_TIME * 0.5))
	beat["sounds"].append([0.0, "flip", 1.0 if to_piece == 1 else 0.85])
	_queue_beat(beat)

# One of your marks and one of O's traded places (the Swap item): each
# slides straight to the other's cell, so they cross in the middle. (A curved
# path would pass over other marks, or off the board for far-apart cells.)
# `before` still has them where they started.
func play_swap(before: Array, a: int, b: int) -> void:
	var cols: int = main.grid_cols
	var after: Array = before.duplicate()
	after[a] = before[b]
	after[b] = before[a]
	var beat := _beat("swap", before, after)
	var va := _cell_vec(a, cols)
	var vb := _cell_vec(b, cols)
	for leg in [[a, b, va, vb], [b, a, vb, va]]:
		var track := _track(int(before[leg[0]]), leg[0], leg[1], leg[2], leg[3], 0.0)
		track["dur"] = SWAP_TIME
		track["trans"] = Tween.TRANS_SINE
		track["ease"] = Tween.EASE_IN_OUT
		beat["tracks"].append(track)
		beat["moving"][leg[0]] = true
	beat["dur"] = SWAP_TIME
	beat["effects"].append(_ripple(a, int(after[a]), SWAP_TIME))
	beat["effects"].append(_ripple(b, int(after[b]), SWAP_TIME))
	beat["sounds"].append([0.0, "slide", 1.25])
	_queue_beat(beat)

# A bolt went down under the mark on `index` (the Pin item, the Anchor relic).
func play_pin(index: int) -> void:
	var beat := _beat("pin", main.board.duplicate(), main.board.duplicate())
	beat["dur"] = PIN_TIME
	beat["effects"].append({"kind": "flash", "cell": index, "color": COLOR_BOLT, "dur": 0.35})
	beat["sounds"].append([0.0, "pin", 1.0])
	_queue_beat(beat)

# A wall rose on `index` (Closing In), which was `old_tile` ground before.
func play_wall(index: int, old_tile: String) -> void:
	var beat := _beat("wall", main.board.duplicate(), main.board.duplicate())
	beat["index"] = index
	beat["old_tile"] = old_tile
	beat["dur"] = WALL_TIME
	beat["effects"].append(_dust(index, WALL_TIME * 0.55))
	beat["sounds"].append([0.0, "wall", 1.0])
	_queue_beat(beat)

# The ground at `index` caught fire (the Wildfire boss rule).
func play_ignite(index: int) -> void:
	var beat := _beat("ignite", main.board.duplicate(), main.board.duplicate())
	beat["dur"] = IGNITE_TIME
	beat["effects"].append({"kind": "flames", "cell": index, "dur": IGNITE_TIME})
	beat["sounds"].append([0.0, "burn", 1.4])
	_queue_beat(beat)

# The board turned a quarter clockwise (the Rotate item). `trips` from
# BoardMotion.rotate_moves.
func play_rotate(before: Array, trips: Array, size: int) -> void:
	var beat := _beat("rotate", before, BoardMotion.board_after(trips, before.size()))
	var pivot := Vector2(size - 1, size - 1) * 0.5
	var lost := false
	for trip in trips:
		var from := int(trip["from"])
		if String(trip["fate"]) == BoardMotion.FATE_STAY:
			continue
		beat["moving"][from] = true
		var track := _track(int(trip["piece"]), from, int(trip["to"]), _cell_vec(from, size), _cell_vec(int(trip["path"][0]), size), 0.0)
		track["dur"] = ROTATE_TIME
		track["trans"] = Tween.TRANS_SINE
		track["ease"] = Tween.EASE_IN_OUT
		track["arc"] = PI * 0.5
		track["pivot"] = pivot
		if String(trip["fate"]) == BoardMotion.FATE_FELL:
			track["sink"] = SINK_TIME
			lost = true
		beat["tracks"].append(track)
	beat["dur"] = ROTATE_TIME + (SINK_TIME if lost else 0.0)
	beat["sounds"].append([0.0, "slide", 0.8])
	if lost:
		beat["sounds"].append([ROTATE_TIME, "fall", 1.0])
	_queue_beat(beat)

# Show where every piece would end up if the board shifted `direction`:
# `after` is GameLogic.shift_board's answer, which is what's drawn as the end
# state; `trips` (BoardMotion.shift_moves on the same board) only add the
# trails and the marks on pieces that would be lost. `before` is the board as
# the player can see it. Shown while no beat is playing.
func show_preview(before: Array, after: Array, trips: Array, direction: String) -> void:
	_preview = {"before": before, "after": after, "trips": trips, "dir": direction}
	set_process(true)
	_sync_covers()
	queue_redraw()

func hide_preview() -> void:
	if _preview.is_empty():
		return
	_preview = {}
	_sync_covers()
	queue_redraw()

# What the arrow or cell being looked at would score (Main._forecast), or {}
# for nothing. Shown while no beat is playing.
func show_forecast(forecast: Dictionary) -> void:
	if forecast.is_empty() and _forecast.is_empty():
		return
	_forecast = forecast
	queue_redraw()

func forecast() -> Dictionary:
	return _forecast

# ---------------------------------------------------------------------------
# Beats
# ---------------------------------------------------------------------------

func _beat(kind: String, before: Array, after: Array) -> Dictionary:
	return {
		"kind": kind,
		"before": before.duplicate(),
		"after": after,
		"dur": 0.0,
		"tracks": [],
		"moving": {},     # cells of `before` whose piece a track (or the beat) draws
		"effects": [],
		"sounds": [],
	}

# A piece moving from `a` to `b` (cell units), leaving cell `from` and ending
# on cell `to` (-1: lost, or not on the board). Fields beyond these are
# filled in by the caller.
func _track(piece: int, from: int, to: int, a: Vector2, b: Vector2, start: float) -> Dictionary:
	return {
		"piece": piece, "from_cell": from, "to_cell": to,
		"from": a, "to": b, "start": start, "dur": SLIDE_TIME,
		"trans": Tween.TRANS_QUAD, "ease": Tween.EASE_OUT,
		"fade_in": false, "fade_from": 1.0, "sink": 0.0, "squash": 0.0,
		"arc": 0.0, "pivot": Vector2.ZERO, "ice": false, "column": false, "alpha": 1.0,
		"visible": true,
	}

func _queue_beat(beat: Dictionary) -> void:
	if main == null:
		return
	# Without movement the board just changes. What scored still lights up, and
	# a refused drop still shows why.
	if pace <= 0.0 and String(beat["kind"]) != "fail_drop":
		beat["dur"] = 0.0
		beat["effects"] = beat["effects"].filter(func(e): return String(e["kind"]) in ["score", "float"])
	beat["sounds"].sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	_queue.append(beat)
	# Too far behind: drop the oldest beats still waiting. Each beat carries
	# its own board, so the ones after still play right.
	while _queue.size() > MAX_QUEUE:
		_queue.remove_at(1)
	if _queue.size() == 1:
		_start_beat()
	set_process(true)
	_sync_covers()
	queue_redraw()

# The head of the queue starts: its effects go out, its sounds line up, and
# which pieces may be drawn is settled. Under Fog a ghost is drawn only where
# the cell would show the mark, at both ends of its trip, so an animation never
# gives away a hidden mark.
func _start_beat() -> void:
	var beat: Dictionary = _queue[0]
	_beat_t = 0.0
	var before: Array = beat["before"]
	var after: Array = beat["after"]
	var shown: Dictionary = {}
	for i in range(before.size()):
		if int(before[i]) != 0:
			shown[i] = not _hidden(before, i, int(before[i]))
	beat["shown"] = shown
	for track in beat["tracks"]:
		var visible := true
		if int(track["from_cell"]) >= 0 and int(before[track["from_cell"]]) != 0:
			visible = not _hidden(before, int(track["from_cell"]), int(track["piece"]))
		if visible and int(track["to_cell"]) >= 0 and int(track["to_cell"]) < after.size():
			visible = not _hidden(after, int(track["to_cell"]), int(track["piece"]))
		track["visible"] = visible
	match String(beat["kind"]):
		"place":
			if _hidden(after, int(beat["index"]), int(beat["piece"])):
				beat["dur"] = 0.0
				beat["effects"] = []
		"score":
			# Don't point out marks the Fog is hiding.
			beat["effects"] = beat["effects"].filter(
				func(e): return not _hidden(after, int(e["cell"]), int(beat["piece"])))
		"flip":
			beat["to_hidden"] = _hidden(after, int(beat["index"]), int(beat["to_piece"]))
			if bool(beat["to_hidden"]):
				beat["effects"] = []
	for effect in beat["effects"]:
		var e: Dictionary = effect.duplicate()
		e["t"] = float(e.get("t", 0.0))
		_effects.append(e)
	# A sound tagged with a track (a piece being lost) plays only for a track
	# that's drawn, and only the first of them.
	_sounds_due = []
	var tagged := false
	for sound in beat["sounds"]:
		if sound.size() > 3:
			if tagged or not bool(beat["tracks"][int(sound[3])]["visible"]):
				continue
			tagged = true
		_sounds_due.append(sound)

func _hidden(board: Array, index: int, piece: int) -> bool:
	if piece == 1 or main == null or main.run_mode == null:
		return false
	return main.run_mode.fog_hides(board, index)

func _process(delta: float) -> void:
	if main == null:
		set_process(false)
		return
	if _queue.is_empty() and _effects.is_empty() and _preview.is_empty() and not _recap.is_empty():
		# Nothing changes between one shape and the next.
		_recap_t += delta
		if _recap_t >= RECAP_EACH:
			_recap_t = 0.0
			_recap_at = (_recap_at + 1) % _recap.size()
			queue_redraw()
		return
	var dt := delta * _speed()
	if not _queue.is_empty():
		_beat_t += dt
		_play_due_sounds(false)
		while not _queue.is_empty() and _beat_t >= float(_queue[0]["dur"]):
			var spill := _beat_t - float(_queue[0]["dur"])
			_play_due_sounds(true)
			_queue.pop_front()
			if not _queue.is_empty():
				_start_beat()
				_beat_t = spill
				_play_due_sounds(false)
	for e in _effects:
		e["t"] = float(e["t"]) + dt
	_effects = _effects.filter(func(e): return float(e["t"]) < float(e["dur"]))
	_sync_covers()
	queue_redraw()
	if _queue.is_empty() and _effects.is_empty() and _preview.is_empty() and _recap.is_empty():
		set_process(false)

# How much faster than real time to play: the chosen pace, and more when the queue has
# fallen behind.
func _speed() -> float:
	var backlog := -_beat_t
	for beat in _queue:
		backlog += float(beat["dur"])
	return clampf(backlog / MAX_BACKLOG, 1.0, 4.0) * (pace if pace > 0.0 else 1.0)

# Cover the mark of every cell that has one while something is drawn over the
# board; uncover them all once nothing is. A cell's cover is redrawn every
# frame so it follows the cell's look (hover, a win highlight).
func _sync_covers() -> void:
	if main == null:
		return
	var active := not _queue.is_empty() or not _preview.is_empty()
	var cells: Array = main.cells
	for i in _covered.keys():
		if i >= cells.size() or not is_instance_valid(cells[i]):
			_covered.erase(i)
	for i in range(cells.size()):
		var cell: Variant = cells[i]
		if not is_instance_valid(cell):
			continue
		var want: bool = active and String(cell.text) != "" and not _is_still(i)
		if want:
			cell.set_covered(true)
			_covered[i] = true
		elif _covered.has(i):
			cell.set_covered(false)
			_covered.erase(i)

# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	if main == null:
		return
	var geo := _geometry()
	if geo.is_empty():
		return
	if not _queue.is_empty():
		_draw_beat(_queue[0], _beat_t, geo)
	else:
		_draw_forecast_cells(geo)
		if not _preview.is_empty():
			_draw_preview(geo)
		_draw_forecast_captions(geo)
	# Dead Notakto boards, once the mark that did it has landed.
	if not _is_placing():
		for line in main.dead_lines():
			_draw_strike(geo, line)
	if _queue.is_empty() and _effects.is_empty() and _preview.is_empty() and not _recap.is_empty():
		_draw_recap(geo)
	for e in _effects:
		if float(e["t"]) >= 0.0:
			_draw_effect(e, geo)

func _is_placing() -> bool:
	return _queue.any(func(beat): return String(beat["kind"]) == "place")

# True for a cell on a dead Notakto board, which shows its own mark throughout.
func _is_still(index: int) -> bool:
	return main.is_dead_cell(index) and not _is_placing()

# The shape whose turn it is: its cells lit, and what it is and paid above them.
func _draw_recap(geo: Dictionary) -> void:
	var shape: Dictionary = _recap[_recap_at]
	var color: Color = main.mark_color(int(shape["player"]))
	_light_cells(geo, shape["cells"], color)
	var around := _around(geo, shape["cells"])
	_draw_caption(geo, "%s +%d" % [Lang.t(shape["name"]), shape["points"]], Vector2(around.get_center().x, around.position.y), color)

func _light_cells(geo: Dictionary, shape_cells: Array, color: Color) -> void:
	for index in shape_cells:
		var box := _box(Color(color, 0.38), color.lightened(0.35))
		box.set_border_width_all(4)
		draw_style_box(box, _cell_rect(geo, int(index)))

func _around(geo: Dictionary, shape_cells: Array) -> Rect2:
	var around := _cell_rect(geo, int(shape_cells[0]))
	for index in shape_cells:
		around = around.merge(_cell_rect(geo, int(index)))
	return around

# What the move being looked at would score: the shapes that pay are lit in
# their side's color, one that doesn't is grey.
func _draw_forecast_cells(geo: Dictionary) -> void:
	var unpaid: Dictionary = _forecast.get("unpaid", {})
	if not unpaid.is_empty():
		_light_cells(geo, unpaid["cells"], COLOR_UNPAID)
	for shape in _forecast.get("paid", []):
		_light_cells(geo, shape["cells"], main.mark_color(int(shape["player"])))

# And over them, a line for each side that scores and one for why a shape
# doesn't, each below the last where they'd touch.
func _draw_forecast_captions(geo: Dictionary) -> void:
	var lines: Array = []
	for player in [1, 2]:
		var shapes: Array = _forecast.get("paid", []).filter(func(shape): return int(shape["player"]) == player)
		if not shapes.is_empty():
			lines.append([", ".join(shapes.map(func(shape): return "%s +%d" % [Lang.t(shape["name"]), shape["points"]])),
				shapes[0]["cells"], main.mark_color(player)])
	var unpaid: Dictionary = _forecast.get("unpaid", {})
	if not unpaid.is_empty():
		lines.append([unpaid["why"], unpaid["cells"], COLOR_UNPAID])
	var taken: Array = []
	for line in lines:
		var around := _around(geo, line[1])
		taken.append(_draw_caption(geo, line[0], Vector2(around.get_center().x, around.position.y), line[2], taken))

# `text` in a small dark box centered on `at`, kept over the board, smaller if
# it's too long for it, and below any of the boxes `taken`. Returns its box.
func _draw_caption(geo: Dictionary, text: String, at: Vector2, color: Color, taken: Array = []) -> Rect2:
	var font: Font = geo["font"]
	var fs := 22
	var room := _cell_rect(geo, 0).merge(_cell_rect(geo, main.cells.size() - 1)).size.x - 20.0
	while fs > 12 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	var size := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 20.0, font.get_height(fs) + 6.0)
	var board := _cell_rect(geo, 0).merge(_cell_rect(geo, main.cells.size() - 1))
	var corner := at - size / 2
	corner.x = clampf(corner.x, board.position.x, maxf(board.position.x, board.end.x - size.x))
	for box in taken:
		if box.intersects(Rect2(corner, size)):
			corner.y = box.end.y + 2.0
	draw_style_box(_box(Color(0.1, 0.1, 0.14, 0.94), color), Rect2(corner, size))
	draw_string(font, corner + Vector2(10.0, 3.0 + font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	return Rect2(corner, size)

# A bar through a line of three, end to end.
func _draw_strike(geo: Dictionary, line: Array) -> void:
	var a := _cell_rect(geo, int(line[0])).get_center()
	var b := _cell_rect(geo, int(line[-1])).get_center()
	var size: Vector2 = geo["size"]
	var reach := (b - a).normalized() * size.x * 0.3
	draw_line(a - reach, b + reach, Color(CellScript.COLOR_DEAD, 0.85), maxf(4.0, size.x * 0.08), true)

# Where the board is: the first cell's center, the distance from one cell to
# the next, a cell's size, and the font the marks are drawn in.
func _geometry() -> Dictionary:
	var cells: Array = main.cells
	var cols: int = main.grid_cols
	var rows: int = main.grid_rows
	if cells.is_empty() or cells.size() != cols * rows:
		return {}
	var first: Control = cells[0]
	if not is_instance_valid(first) or not first.is_inside_tree():
		return {}
	var inv := get_global_transform().affine_inverse()
	var corner: Vector2 = inv * first.global_position
	var pitch := first.size + Vector2(8, 8)
	if cols > 1 and is_instance_valid(cells[1]):
		pitch.x = (inv * (cells[1] as Control).global_position).x - corner.x
	if rows > 1 and is_instance_valid(cells[cols]):
		pitch.y = (inv * (cells[cols] as Control).global_position).y - corner.y
	return {
		"origin": corner + first.size * 0.5,
		"pitch": pitch,
		"size": first.size,
		"font": first.get_theme_font("font"),
		"fs": int(first.get("mark_font_size")) if first.get("mark_font_size") != null else CellScript.MAX_MARK_FONT_SIZE,
		"cols": cols,
		"inv": inv,
	}

func _cell_vec(index: int, cols: int) -> Vector2:
	return Vector2(index % cols, index / cols)

# Cell units to this layer's pixels: a cell's center.
func _px(geo: Dictionary, cell_pos: Vector2) -> Vector2:
	# The gaps between Notakto's boards are narrower than its cells, so measure
	# across from the nearest column to the left.
	if main.is_notakto():
		var last := int(geo["cols"]) - 1
		var col := clampi(floori(cell_pos.x), 0, last)
		var pitch: Vector2 = geo["pitch"]
		var x := _column_x(geo, col)
		var step := _column_x(geo, col + 1) - x if col < last and cell_pos.x > 0.0 else pitch.x
		return Vector2(x + (cell_pos.x - col) * step, geo["origin"].y + cell_pos.y * pitch.y)
	return geo["origin"] + cell_pos * (geo["pitch"] as Vector2)

func _column_x(geo: Dictionary, col: int) -> float:
	var cell: Control = main.cells[col]
	return ((geo["inv"] as Transform2D) * cell.global_position).x + cell.size.x * 0.5

func _cell_rect(geo: Dictionary, index: int) -> Rect2:
	var size: Vector2 = geo["size"]
	return Rect2(_px(geo, _cell_vec(index, int(geo["cols"]))) - size * 0.5, size)

# One mark, drawn the way a cell draws its text: centered, in the player's
# color (or `tint`), at `alpha`, scaled and turned about its center.
func _draw_mark(geo: Dictionary, piece: int, center: Vector2, alpha: float,
		scale: Vector2 = Vector2.ONE, rot: float = 0.0, tint: Variant = null) -> void:
	if alpha <= 0.01 or piece == 0:
		return
	var text := "X" if piece == 1 else "O"
	var color: Color = main.mark_color(piece) if tint == null else tint
	color.a = clampf(alpha, 0.0, 1.0)
	var font: Font = geo["font"]
	var fs: int = geo["fs"]
	var cell_size: Vector2 = geo["size"]
	var text_size := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x,
		font.get_ascent(fs) + font.get_descent(fs))
	# Where a cell puts its text, measured from the cell's center, so a ghost
	# resting on a cell lines up with the cell's own mark to the pixel. A
	# button centers its text across on a whole pixel but not down.
	var offset := Vector2(
		floorf((cell_size.x - text_size.x) * 0.5) - cell_size.x * 0.5,
		font.get_ascent(fs) - text_size.y * 0.5)
	draw_set_transform(center, rot, scale)
	draw_string(font, offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_beat(beat: Dictionary, t: float, geo: Dictionary) -> void:
	var cols := int(geo["cols"])
	var before: Array = beat["before"]
	var moving: Dictionary = beat["moving"]
	var shown: Dictionary = beat.get("shown", {})
	var kind := String(beat["kind"])
	# A Quake shakes everything first; a shift nudges the pieces that can't
	# move, so it's clear they were pushed and stayed.
	var jolt := Vector2.ZERO
	if kind == "quake" and t < QUAKE_JOLT:
		var k := 1.0 - t / QUAKE_JOLT
		jolt = Vector2(sin(t * 95.0), cos(t * 71.0)) * 4.0 * k
	var nudge := Vector2.ZERO
	if beat.has("nudge"):
		var u := clampf((t - float(beat["t0"])) / SLIDE_TIME, 0.0, 1.0)
		nudge = (beat["nudge"] as Vector2) * sin(u * PI) * 0.06
	var bolted: Dictionary = beat.get("bolted", {})
	if kind == "wall":
		_draw_wall(beat, t, geo)
	for i in range(before.size()):
		var piece := int(before[i])
		if piece == 0 or moving.has(i) or not bool(shown.get(i, false)) or _is_still(i):
			continue
		var at := _cell_vec(i, cols) + (Vector2.ZERO if bolted.has(i) else nudge)
		_draw_mark(geo, piece, _px(geo, at) + jolt, 1.0)
	for track in beat["tracks"]:
		if bool(track["visible"]):
			_draw_track(track, t, geo, jolt)
	match kind:
		"place":
			var u := clampf(t / PLACE_TIME, 0.0, 1.0)
			var grow := Tween.interpolate_value(1.5, -0.5, u, 1.0, Tween.TRANS_CUBIC, Tween.EASE_OUT) as float
			_draw_mark(geo, int(beat["piece"]), _px(geo, _cell_vec(int(beat["index"]), cols)),
				clampf(u / 0.5, 0.0, 1.0), Vector2.ONE * grow)
		"erase":
			var u := clampf(t / ERASE_TIME, 0.0, 1.0)
			var wobble := sin(u * TAU * 2.0) * 0.35 * (1.0 - u)
			_draw_mark(geo, int(beat["piece"]), _px(geo, _cell_vec(int(beat["index"]), cols)),
				1.0 - u * u, Vector2.ONE * (1.0 - 0.65 * u), wobble)
		"burn":
			# It chars and crumples as the flames take it.
			var u := clampf(t / BURN_TIME, 0.0, 1.0)
			_draw_mark(geo, int(beat["piece"]), _px(geo, _cell_vec(int(beat["index"]), cols)) + Vector2(0, u * u * 10.0),
				1.0 - u * u, Vector2(1.0 - 0.2 * u, 1.0 - 0.55 * u * u))
		"flip":
			var u := clampf(t / FLIP_TIME, 0.0, 1.0)
			var center := _px(geo, _cell_vec(int(beat["index"]), cols))
			if u < 0.5:
				_draw_mark(geo, int(beat["piece"]), center, 1.0, Vector2(maxf(cos(u * PI), 0.02), 1.0))
			elif not bool(beat.get("to_hidden", false)):
				_draw_mark(geo, int(beat["to_piece"]), center, 1.0, Vector2(maxf(-cos(u * PI), 0.02), 1.0))

# A piece on its way: where it is `t` seconds into the beat, how faded, and
# how it lands (squashed, or sinking into a hole).
func _draw_track(track: Dictionary, t: float, geo: Dictionary, jolt: Vector2) -> void:
	var start := float(track["start"])
	var dur := float(track["dur"])
	if bool(track["fade_in"]) and t < start:
		return
	var u := clampf((t - start) / dur, 0.0, 1.0) if dur > 0.0 else 1.0
	var d := Tween.interpolate_value(0.0, 1.0, u, 1.0, int(track["trans"]), int(track["ease"])) as float
	var a: Vector2 = track["from"]
	var b: Vector2 = track["to"]
	var pos: Vector2
	if float(track["arc"]) != 0.0:
		var pivot: Vector2 = track["pivot"]
		pos = pivot + (a - pivot).rotated(float(track["arc"]) * d)
	else:
		pos = a.lerp(b, d)
	var alpha := float(track["alpha"])
	if bool(track["fade_in"]):
		alpha *= clampf(d / 0.6, 0.0, 1.0) if not bool(track["column"]) else clampf(u / 0.3, 0.35, 1.0)
	var fade_from := float(track["fade_from"])
	if fade_from < 1.0:
		alpha *= 1.0 - clampf((d - fade_from) / (1.0 - fade_from), 0.0, 1.0)
	var scale := Vector2.ONE
	var rot := 0.0
	var after := t - start - dur
	if after > 0.0 and float(track["sink"]) > 0.0:
		var s := clampf(after / float(track["sink"]), 0.0, 1.0)
		scale = Vector2.ONE * lerpf(1.0, 0.15, s)
		alpha *= 1.0 - s
		rot = s * 1.4
	elif after > 0.0 and float(track["squash"]) > 0.0:
		var s := clampf(after / float(track["squash"]), 0.0, 1.0)
		var k := sin(s * PI) * 0.18
		scale = Vector2(1.0 + k, 1.0 - k)
	var color: Color = CellScript.color_x if int(track["piece"]) == 1 else CellScript.color_o
	if bool(track["ice"]) and u < 1.0:
		# A frost streak behind a piece gliding over ice.
		var tail := COLOR_ICE
		tail.a = 0.35 * (1.0 - u) * alpha
		draw_line(_px(geo, a) + jolt, _px(geo, pos) + jolt, tail, (geo["size"] as Vector2).y * 0.12, true)
	if bool(track["column"]) and u < 1.0:
		# A Gravity drop: a faint streak down the column it falls through.
		var streak := color
		streak.a = 0.25 * (1.0 - u)
		draw_line(_px(geo, a), _px(geo, pos), streak, 4.0, true)
	_draw_mark(geo, int(track["piece"]), _px(geo, pos) + jolt, alpha, scale, rot)

# A Closing In wall coming up out of the ground: the cell's old look, with
# the wall rising over it from the bottom, shaking as it comes.
func _draw_wall(beat: Dictionary, t: float, geo: Dictionary) -> void:
	var rect := _cell_rect(geo, int(beat["index"]))
	var looks: Dictionary = CellScript.TILE_LOOKS
	var old := String(beat["old_tile"])
	var old_look: Dictionary = looks.get(old, {"bg": CellScript.COLOR_BG, "border": Color(0.3, 0.3, 0.4)})
	draw_style_box(_box(old_look["bg"], old_look["border"]), rect)
	var u := clampf(t / WALL_TIME, 0.0, 1.0)
	var rise := Tween.interpolate_value(0.0, 1.0, u, 1.0, Tween.TRANS_CUBIC, Tween.EASE_OUT) as float
	var height := maxf(rect.size.y * rise, 1.0)
	var shake := Vector2(sin(t * 80.0) * 2.5 * (1.0 - u), 0.0)
	var wall: Dictionary = looks["wall"]
	draw_style_box(_box(wall["bg"], wall["border"]),
		Rect2(Vector2(rect.position.x, rect.end.y - height) + shake, Vector2(rect.size.x, height)))

func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(10)
	return box

# The arrow preview: every piece where it would end up (from shift_board), in
# its own color. Where each came from and the way it goes are only a faint
# grey, so the board to come stands out; a red skull is a piece lost.
func _draw_preview(geo: Dictionary) -> void:
	var cols := int(geo["cols"])
	var after: Array = _preview["after"]
	var step := Vector2(BoardMotion.STEPS.get(String(_preview["dir"]), Vector2i.ZERO))
	var cell_size: Vector2 = geo["size"]
	for trip in _preview["trips"]:
		var fate := String(trip["fate"])
		if fate == BoardMotion.FATE_STAY:
			continue
		var piece := int(trip["piece"])
		var from := _cell_vec(int(trip["from"]), cols)
		# A faint copy where it is now, unless another piece lands there.
		if int(after[int(trip["from"])]) == 0:
			_draw_mark(geo, piece, _px(geo, from), GONE_ALPHA, Vector2.ONE, 0.0, COLOR_GONE)
		match fate:
			BoardMotion.FATE_MOVE:
				_draw_trail(geo, from, _cell_vec(int(trip["to"]), cols), true)
			BoardMotion.FATE_FELL:
				# Lost: a skull where it goes.
				var hole := _cell_vec(int(trip["path"][-1]), cols)
				_draw_trail(geo, from, hole, false)
				_draw_skull(_px(geo, hole), cell_size.y * 0.27)
			BoardMotion.FATE_OFF:
				var edge := _cell_vec(int(trip["exit"]), cols) + step * 0.62
				_draw_trail(geo, from, edge, false)
				_draw_skull(_px(geo, edge), cell_size.y * 0.2)
			BoardMotion.FATE_WRAP:
				var far := _cell_vec(int(trip["to"]), cols)
				_draw_trail(geo, from, _cell_vec(int(trip["exit"]), cols) + step * 0.6, false)
				_draw_trail(geo, far - step * 0.6, far, true, true)
	for i in range(after.size()):
		var piece := int(after[i])
		if piece != 0 and not _is_still(i):
			_draw_mark(geo, piece, _px(geo, _cell_vec(i, cols)), 1.0)

# A trail from `a` to `b` (cell units), kept clear of the marks at each end,
# with an arrowhead at `b` when `head`; `entering` starts it right at `a`
# (it comes in from off the board).
func _draw_trail(geo: Dictionary, a: Vector2, b: Vector2, head: bool, entering: bool = false) -> void:
	var pa := _px(geo, a)
	var pb := _px(geo, b)
	var span := pa.distance_to(pb)
	if span < 1.0:
		return
	var dir := (pb - pa) / span
	var gap := (geo["size"] as Vector2).y * 0.3
	var start := pa + dir * (0.0 if entering else gap)
	var end := pb - dir * (gap if head else 0.0)
	if start.distance_to(end) < 4.0 or (end - start).dot(dir) <= 0.0:
		return
	var c := Color(COLOR_GONE, GONE_ALPHA)
	draw_line(start, end, c, 3.0, true)
	if head:
		var side := dir.orthogonal() * 6.0
		draw_line(end, end - dir * 9.0 + side, c, 3.0, true)
		draw_line(end, end - dir * 9.0 - side, c, 3.0, true)

# A piece is lost here. (Not a cross: that looks like one of the marks.)
func _draw_skull(center: Vector2, half: float) -> void:
	half = clampf(half, 10.0, 24.0)
	draw_circle(center, half * 1.3, Color(0.1, 0.1, 0.14, 0.85), true, -1.0, true)
	draw_texture_rect(RunIcon.texture_of("sudden_death"), Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0),
		false, COLOR_LOST)

# ---------------------------------------------------------------------------
# Effects
# ---------------------------------------------------------------------------

func _ripple(index: int, piece: int, delay: float) -> Dictionary:
	return {"kind": "ripple", "cell": index, "dur": 0.32, "t": -delay,
		"color": CellScript.color_x if piece == 1 else CellScript.color_o}

func _dust(index: int, dur: float) -> Dictionary:
	var specks: Array = []
	for k in range(10):
		var side := -1.0 if k % 2 == 0 else 1.0
		specks.append({"v": Vector2(side * (0.25 + 0.05 * k), -0.08 - 0.03 * (k % 4)), "r": 2.0 + float(k % 3)})
	return {"kind": "dust", "cell": index, "dur": dur, "specks": specks}

func _draw_effect(e: Dictionary, geo: Dictionary) -> void:
	var u := clampf(float(e["t"]) / float(e["dur"]), 0.0, 1.0)
	var cell_size: Vector2 = geo["size"]
	var kind := String(e["kind"])
	if kind == "banner":
		_draw_banner(e, u, geo)
		return
	var rect := _cell_rect(geo, int(e["cell"]))
	var center := rect.get_center()
	match kind:
		"ripple":
			var c: Color = e["color"]
			c.a = 0.6 * (1.0 - u)
			var r := cell_size.y * lerpf(0.28, 0.62, Tween.interpolate_value(0.0, 1.0, u, 1.0, Tween.TRANS_CUBIC, Tween.EASE_OUT) as float)
			draw_arc(center, r, 0.0, TAU, 48, c, 3.0, true)
		"flash":
			var c: Color = e["color"]
			c.a = 0.55 * (1.0 - u)
			var box := _box(c, Color(0, 0, 0, 0))
			box.set_border_width_all(0)
			draw_style_box(box, rect)
		"flames":
			var up := sin(minf(u * 1.4, 1.0) * PI * 0.5) * (1.0 - clampf((u - 0.65) / 0.35, 0.0, 1.0))
			for layer in [[Color(0.95, 0.3, 0.08, 0.85), 1.0], [Color(1.0, 0.62, 0.12, 0.9), 0.68], [Color(1.0, 0.92, 0.5, 0.95), 0.36]]:
				for k in range(3):
					var sway := sin(float(e["t"]) * 17.0 + k * 2.1)
					var tall: float = cell_size.y * (0.78 if k == 1 else 0.55) * layer[1] * up * (1.0 + 0.12 * sway)
					var wide: float = cell_size.x * 0.17 * layer[1]
					var foot := Vector2(center.x + (k - 1) * cell_size.x * 0.2, rect.end.y - cell_size.y * 0.1)
					if tall < 2.0:
						continue
					draw_colored_polygon(PackedVector2Array([
						foot + Vector2(-wide * 0.7, 0), foot + Vector2(-wide, -tall * 0.3),
						foot + Vector2(-wide * 0.45, -tall * 0.62), foot + Vector2(sway * wide * 0.5, -tall),
						foot + Vector2(wide * 0.55, -tall * 0.58), foot + Vector2(wide, -tall * 0.28),
						foot + Vector2(wide * 0.7, 0)]), layer[0])
		"score":
			var c: Color = e["color"]
			var edge := c
			edge.a = 1.0 - u * u
			c.a = 0.4 * (1.0 - u)
			draw_style_box(_box(c, edge), rect)
		"float":
			var c: Color = e["color"]
			c.a = 1.0 - u * u
			var fs := int(e.get("size", 24))
			var font: Font = geo["font"]
			var text := String(e["text"])
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			# A long one stays over the board, and readable over the marks.
			var board := _cell_rect(geo, 0).merge(_cell_rect(geo, main.cells.size() - 1))
			var left := clampf(center.x - width * 0.5, board.position.x, maxf(board.position.x, board.end.x - width))
			var spot := Vector2(left, center.y - u * cell_size.y * 0.6)
			draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.08, 0.08, 0.12, c.a))
			draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
		"dust":
			var c := COLOR_DUST
			c.a = 0.7 * (1.0 - u)
			var base := Vector2(center.x, rect.end.y - 4.0)
			for speck in e["specks"]:
				draw_circle(base + (speck["v"] as Vector2) * cell_size * u, float(speck["r"]) * (1.0 - 0.5 * u), c)
		"puff":
			var c := Color(0.82, 0.82, 0.88, 0.55 * (1.0 - u))
			for k in range(8):
				var dir := Vector2.RIGHT.rotated(TAU * k / 8.0)
				draw_circle(center + dir * cell_size.y * lerpf(0.12, 0.45, u), 3.5 * (1.0 - 0.6 * u), c)

# A Quake's direction, big and faint across the board.
func _draw_banner(e: Dictionary, u: float, geo: Dictionary) -> void:
	var cols := int(geo["cols"])
	var rows: int = main.grid_rows
	var center := _px(geo, Vector2(cols - 1, rows - 1) * 0.5)
	var font: Font = geo["font"]
	var fs := int((geo["size"] as Vector2).y * 1.4)
	var text := String(e["text"])
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var c := Color(1.0, 0.92, 0.75, 0.3 * sin(u * PI))
	draw_string(font, center + Vector2(-width * 0.5, (font.get_ascent(fs) - font.get_descent(fs)) * 0.5),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)

# ---------------------------------------------------------------------------
# Sounds
# ---------------------------------------------------------------------------

func _play_due_sounds(all: bool) -> void:
	while not _sounds_due.is_empty() and (all or float(_sounds_due[0][0]) <= _beat_t):
		var due: Array = _sounds_due.pop_front()
		play_sound(String(due[1]), float(due[2]))
		if String(due[1]) != "place":
			buzz(String(due[1]))

# Buzz the phone for one of BUZZES.
func buzz(sound: String) -> void:
	if vibration and can_vibrate and BUZZES.has(sound):
		last_buzz = sound
		Input.vibrate_handheld(BUZZES[sound])

# Play one of SOUNDS at `pitch`, unless sound is off or there's no audio.
func play_sound(sound: String, pitch: float = 1.0) -> void:
	if not sound_on or volume <= 0.0 or not _can_play or not SOUNDS.has(sound):
		return
	if _players.is_empty():
		for k in range(4):
			var player := AudioStreamPlayer.new()
			add_child(player)
			_players.append(player)
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.volume_db = SOUND_VOLUME_DB + linear_to_db(volume)
	player.stream = make_sound(sound)
	player.pitch_scale = pitch
	player.play()

# One of SOUNDS, synthesized on first use (and kept): each voice is a sine,
# square or noise sweep from f0 to f1 Hz with a quick attack and a falling
# tail, optionally smoothed (noise only: higher is duller) or wobbling.
static func make_sound(sound: String) -> AudioStreamWAV:
	if _sound_cache.has(sound):
		return _sound_cache[sound]
	var voices: Array = SOUNDS.get(sound, [])
	var length := 0.0
	for v in voices:
		length = maxf(length, float(v.get("delay", 0.0)) + float(v["dur"]))
	var count := maxi(1, int(length * SOUND_RATE))
	var mix := PackedFloat32Array()
	mix.resize(count)
	var noise := RandomNumberGenerator.new()
	noise.seed = hash(sound)
	for v in voices:
		var wave := String(v["wave"])
		var f0 := float(v.get("f0", 0.0))
		var f1 := float(v.get("f1", f0))
		var dur := float(v["dur"])
		var vol := float(v["vol"])
		var attack := float(v.get("attack", 0.004))
		var smooth := float(v.get("smooth", 0.0))
		var wobble := float(v.get("wobble", 0.0))
		var first := int(float(v.get("delay", 0.0)) * SOUND_RATE)
		var n := int(dur * SOUND_RATE)
		var phase := 0.0
		var low := 0.0
		for k in range(n):
			var at := first + k
			if at >= count:
				break
			var time := float(k) / SOUND_RATE
			var x := time / dur
			var env := minf(1.0, time / attack) * pow(1.0 - x, 2.0)
			if wobble > 0.0:
				env *= 0.55 + 0.45 * sin(TAU * wobble * time)
			var s := 0.0
			match wave:
				"sine", "square":
					phase += TAU * lerpf(f0, f1, x) / SOUND_RATE
					s = sin(phase)
					if wave == "square":
						s = 1.0 if s >= 0.0 else -1.0
				_:
					low = low * smooth + noise.randf_range(-1.0, 1.0) * (1.0 - smooth)
					s = low * (1.0 + smooth * 3.0)
			mix[at] += s * env * vol
	var data := PackedByteArray()
	data.resize(count * 2)
	for k in range(count):
		data.encode_s16(k * 2, int(clampf(mix[k], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SOUND_RATE
	stream.stereo = false
	stream.data = data
	_sound_cache[sound] = stream
	return stream
