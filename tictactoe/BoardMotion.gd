class_name BoardMotion
extends RefCounted

# Where each piece goes when the board moves, for the board's animations and
# the arrow preview. GameLogic decides *what* the board looks like afterwards;
# this follows the same rules one piece at a time and records the trip, so a
# slide can be drawn cell by cell. Pure and static like GameLogic: nothing here
# touches the game, and the tests check that every trip ends where
# GameLogic.shift_board / drop_cell / rotate_board put the piece.
#
# A trip is a Dictionary:
#   "piece" — 1 (X) or 2 (O)
#   "from"  — the cell it starts on
#   "path"  — the cells it passes into, in order (empty when it stays put)
#   "fate"  — one of the FATE_* values below
#   "to"    — where it ends up on the board, -1 when it's lost
#   "exit"  — for FATE_OFF and FATE_WRAP: the edge cell it leaves the board from
#   "held"  — (only when true) it stayed because its row or column wasn't
#             the one shifting (the Nudge item), not because it was blocked
#
# Board cells are row-major (index = row * cols + col), as everywhere else.

const FATE_STAY := "stay"   # didn't move: blocked, or bolted down
const FATE_MOVE := "move"   # slid to another cell and stopped there
const FATE_FELL := "fell"   # slid into a pit or gap (the last cell of "path") and is gone
const FATE_OFF := "off"     # slid off the leading edge and is gone
const FATE_WRAP := "wrap"   # slid off the leading edge and came back in on the far edge

# One cell's step in each shift direction, as (column, row).
const STEPS := {
	"up": Vector2i(0, -1),
	"down": Vector2i(0, 1),
	"left": Vector2i(-1, 0),
	"right": Vector2i(1, 0),
}

# Every piece's trip when the board shifts `direction`, with the same
# arguments GameLogic.shift_board takes. One trip per piece on the board,
# pieces that don't move included.
static func shift_moves(
		board: Array, cols: int, rows: int, direction: String,
		wrap_players: Array = [], tiles: Array = [], only_cell: int = -1) -> Array:
	var trips: Array = []
	# The same lines GameLogic.shift_board walks, so the two can't drift apart.
	var lines := GameLogic.shift_lines(cols, rows, direction, only_cell)
	if only_cell >= 0 and not lines.is_empty():
		# A one-line shift: every piece off that line is held where it is.
		var walked: Dictionary = {}
		for line in lines:
			for cell in line:
				walked[cell] = true
		for i in range(board.size()):
			if int(board[i]) != 0 and not walked.has(i):
				var held := _trip(int(board[i]), i)
				held["held"] = true
				trips.append(held)
	if lines.is_empty():
		for i in range(board.size()):
			if int(board[i]) != 0:
				trips.append(_trip(int(board[i]), i))
		return trips
	# Walked the way GameLogic.shift_board walks it: line by line, from the
	# edge the pieces are heading for, each piece sliding as far as it goes
	# before the one behind it moves.
	var out: Array = board.duplicate()
	for line in lines:
		var wrapping: Array = []  # trips that left the edge with Wraparound
		for i in range(line.size()):
			var piece := int(out[line[i]])
			if piece == 0:
				continue
			var trip := _trip(piece, int(line[i]))
			trips.append(trip)
			if GameLogic.tile_at(tiles, line[i]) == GameLogic.TILE_BOLT:
				continue
			var pos := i
			while true:
				if pos == 0:
					out[line[0]] = 0
					trip["exit"] = int(line[0])
					trip["fate"] = FATE_OFF
					trip["to"] = -1
					if wrap_players.has(piece):
						wrapping.append(trip)
					break
				var ahead: int = line[pos - 1]
				var t := GameLogic.tile_at(tiles, ahead)
				if t == GameLogic.TILE_WALL or int(out[ahead]) != 0:
					break
				out[line[pos]] = 0
				trip["path"].append(ahead)
				if t == GameLogic.TILE_PIT or t == GameLogic.TILE_VOID:
					trip["fate"] = FATE_FELL
					trip["to"] = -1
					break
				out[ahead] = piece
				trip["fate"] = FATE_MOVE
				trip["to"] = ahead
				pos -= 1
				if t != GameLogic.TILE_ICE:
					break
		# Wrapping pieces come back in on the far edge, if there's room: the
		# first one takes the cell, any others are lost.
		var far: int = line[line.size() - 1]
		for trip in wrapping:
			if int(out[far]) == 0 and GameLogic.is_open(tiles, far):
				out[far] = trip["piece"]
				trip["fate"] = FATE_WRAP
				trip["to"] = far
	return trips

# Where `trips` took the marks that moved, as cell -> cell (-1 when lost), for
# GameLogic.carry_claims.
static func moved_cells(trips: Array) -> Dictionary:
	var moved: Dictionary = {}
	for trip in trips:
		if int(trip["to"]) != int(trip["from"]):
			moved[int(trip["from"])] = int(trip["to"])
	return moved

# The board after `trips` (from shift_moves or rotate_moves) on a board of
# `size` cells: each piece where its trip ends.
static func board_after(trips: Array, size: int) -> Array:
	var out: Array = []
	out.resize(size)
	out.fill(0)
	for trip in trips:
		if int(trip["to"]) >= 0:
			out[int(trip["to"])] = int(trip["piece"])
	return out

# A Gravity placement on `index`: {"path": cells it falls through after the
# one clicked, "to": where it comes to rest, -1 when it falls into a pit or
# gap (the last cell of "path")}. Mirrors GameLogic.drop_cell; returns {} when
# no mark can go on `index` at all (taken or closed).
static func drop_path(board: Array, cols: int, rows: int, index: int, tiles: Array = []) -> Dictionary:
	if index < 0 or index >= board.size() or int(board[index]) != 0 or not GameLogic.is_open(tiles, index):
		return {}
	var path: Array = []
	var pos := index
	while pos + cols < cols * rows:
		var below := pos + cols
		var t := GameLogic.tile_at(tiles, below)
		if int(board[below]) != 0 or t == GameLogic.TILE_WALL:
			break
		path.append(below)
		if t == GameLogic.TILE_PIT or t == GameLogic.TILE_VOID:
			return {"path": path, "to": -1}
		pos = below
	return {"path": path, "to": pos}

# Every piece's trip when a square `size` x `size` board turns a quarter turn
# clockwise (the Rotate item), as GameLogic.rotate_board turns it. "path" is
# just the cell it turns onto; a piece turned onto a closed cell is lost there
# (FATE_FELL).
static func rotate_moves(board: Array, size: int, tiles: Array = []) -> Array:
	var trips: Array = []
	for i in range(mini(board.size(), size * size)):
		var piece := int(board[i])
		if piece == 0:
			continue
		var r := i / size
		var c := i % size
		var target := c * size + (size - 1 - r)
		var trip := _trip(piece, i)
		trip["path"] = [target]
		if GameLogic.is_open(tiles, target):
			trip["fate"] = FATE_MOVE if target != i else FATE_STAY
			trip["to"] = target
		else:
			trip["fate"] = FATE_FELL
			trip["to"] = -1
		trips.append(trip)
	return trips

# The cell (as column, row) a piece leaving the board from `cell` would move
# onto if the board went on past the edge, one step `direction`. Off-board
# positions are fine: they're for drawing.
static func beyond(cell: int, cols: int, direction: String) -> Vector2i:
	return Vector2i(cell % cols, cell / cols) + STEPS.get(direction, Vector2i.ZERO)

# A trip that hasn't gone anywhere yet.
static func _trip(piece: int, from: int) -> Dictionary:
	return {"piece": piece, "from": from, "path": [], "fate": FATE_STAY, "to": from, "exit": -1}
