extends RefCounted
class_name GameLogic

# Pure, stateless helpers that drive the board math. These live apart from
# Main.gd so they can be exercised by the unit tests without having to
# instantiate the full Control scene tree. Every function here is static
# and takes everything it needs as parameters — no globals, no side effects.
#
# ---------------------------------------------------------------------------
# Scored win patterns
# ---------------------------------------------------------------------------
# A "pattern" is one win condition: a set of cell indices that, when all
# filled by the same player, is worth some number of points. Patterns are
# Dictionaries:
#
#   {"kind": "corners", "cells": [0, 2, 6, 8], "points": 2,
#    "id": "corners:0,2,6,8", "name": "Four corners"}
#
# `id` is stable for a given board size + pattern kind. What stops a shape
# from paying twice is the record of which marks have been spent on it (see
# `is_banked`).
#
# Several helpers below accept "patterns" that are either these
# Dictionaries or bare Arrays of indices (the older, point-free shape).
# `pattern_cells` / `pattern_points` normalize both, so `check_winner` still
# works when handed a plain list of index arrays.

# Pattern kind identifiers. These double as the keys of the config
# Dictionary passed to `build_patterns`.
const KIND_LINE := "line"
const KIND_CORNERS := "corners"
const KIND_EDGES := "edges"
const KIND_SQUARE := "square"
const KIND_DIAMOND := "diamond"
# Shapes earned as rewards in a run (see RunState). Each fits in a 3x3 area,
# and each pays for every separate copy a player makes in a round: one that
# shares no cells with a copy they've been paid for. So a second L scores, but
# a crowded board can't rack up dozens of overlapping ones, and sliding the
# same L along by one cell earns nothing.
const KIND_L := "l_shape"
const KIND_T := "t_shape"
const KIND_X := "x_cross"
const KIND_RING := "ring"
const KIND_KNIGHT := "knight"

# Human-readable names, shown in the status line when a pattern scores.
const KIND_NAMES := {
	KIND_LINE: "In a row",
	KIND_CORNERS: "Four corners",
	KIND_EDGES: "Edge squares",
	KIND_SQUARE: "2x2 square",
	KIND_DIAMOND: "Diamond",
	KIND_L: "L shape",
	KIND_T: "T shape",
	KIND_X: "X cross",
	KIND_RING: "Ring",
	KIND_KNIGHT: "Knight's move",
}

# Default point values for each pattern kind. A plain k-in-a-row is the
# baseline win, so it's worth the most; the optional shapes are cheaper.
const DEFAULT_POINTS := {
	KIND_LINE: 3,
	KIND_CORNERS: 2,
	KIND_EDGES: 1,
	KIND_SQUARE: 2,
	KIND_DIAMOND: 2,
	KIND_L: 2,
	KIND_T: 2,
	KIND_X: 3,
	KIND_RING: 4,
	# Three marks, but none of them helps build a line (an L, T or square
	# shares cells with one), so it pays like the X cross: at 2 points it
	# did no better in simulated runs than holding nothing extra.
	KIND_KNIGHT: 3,
}

# The cells of each reward shape in one orientation, as [row, col] offsets.
# Every rotation and mirror image counts (see `shape_cells`).
const SHAPE_OFFSETS := {
	KIND_L: [[0, 0], [1, 0], [2, 0], [2, 1]],
	KIND_T: [[0, 0], [0, 1], [0, 2], [1, 1]],
	KIND_X: [[0, 0], [0, 2], [1, 1], [2, 0], [2, 2]],
	KIND_RING: [[0, 0], [0, 1], [0, 2], [1, 0], [1, 2], [2, 0], [2, 1], [2, 2]],
	# Three marks, each a chess knight's jump from the last: two corners of
	# one side and the middle of the far side. Never the center.
	KIND_KNIGHT: [[0, 0], [1, 2], [2, 0]],
}

# ---------------------------------------------------------------------------
# Terrain tiles
# ---------------------------------------------------------------------------
# A run board can carry a terrain tile on each cell: a `tiles` Array parallel
# to the board, "" for plain ground. An empty `tiles` Array means the whole
# board is plain, and every function that takes `tiles` treats a missing entry
# as plain too. Free play can scatter them as well (see `scatter_tiles`).
const TILE_WALL := "wall"
const TILE_PIT := "pit"
const TILE_VOID := "void"
const TILE_ICE := "ice"
const TILE_GOLD := "gold"
const TILE_TRAP := "trap"
const TILE_BOLT := "bolt"
const TILE_FIRE := "fire"

# How many turns, either side's, a piece lasts on a fire tile.
const FIRE_TURNS := 4

# Tiles no piece can sit on. Shapes through them are never generated, and an
# empty closed cell doesn't stop the board counting as full.
const CLOSED_TILES := [TILE_WALL, TILE_PIT, TILE_VOID]

const TILE_NAMES := {
	TILE_WALL: "Wall",
	TILE_PIT: "Pit",
	TILE_VOID: "Gap",
	TILE_ICE: "Ice",
	TILE_GOLD: "Gold",
	TILE_TRAP: "Trap",
	TILE_BOLT: "Bolt",
	TILE_FIRE: "Fire",
}

# What each tile does, for tooltips and the run bar.
const TILE_TEXT := {
	TILE_WALL: "Can't be played on. Sliding pieces stop against it.",
	TILE_PIT: "Can't be played on. A piece that slides in is lost.",
	TILE_VOID: "Not part of the board: pieces that slide off here are lost, as at the edge.",
	TILE_ICE: "A piece slid onto ice keeps sliding.",
	TILE_GOLD: "Every shape through this cell is worth 1 more.",
	TILE_TRAP: "Placing a mark here gives your opponent 1 point (once).",
	TILE_BOLT: "A piece here never moves when the board shifts.",
	TILE_FIRE: "A piece left here for 4 turns burns up. Both players' turns count.",
}

# "Edge squares" asks for any `count` of the non-corner border cells, which
# is a combinatorial explosion on big boards (40 edge cells choose 5 is over
# half a million patterns). Generation bails out and returns nothing rather
# than freezing the game; `edge_patterns_available` lets the UI check first.
const MAX_EDGE_COMBINATIONS := 20000

# Build the list of winning lines for a cols x rows board where a win is
# `k` matching marks in a horizontal, vertical, or diagonal line. When
# `include_square_diamond` is true (only used for the 4x4 preset), also
# appends every 2x2 square and every 4-cell diamond (four matching marks
# in the cells directly above, below, left, and right of any single
# center cell — the center itself is not part of the line).
#
# Returns bare Arrays of indices (no point values). This is the legacy
# shape, kept because it's the simplest thing to assert against in tests
# and it's all `check_winner` needs. For scored play use `build_patterns`.
static func generate_win_lines(
		cols: int,
		rows: int,
		k: int,
		include_square_diamond: bool) -> Array:
	var lines: Array = []
	if k < 1:
		return lines

	# Horizontal k-in-a-row
	if cols >= k:
		for r in range(rows):
			for c in range(cols - k + 1):
				var line: Array = []
				for i in range(k):
					line.append(r * cols + c + i)
				lines.append(line)
	# Vertical k-in-a-row
	if rows >= k:
		for r in range(rows - k + 1):
			for c in range(cols):
				var line: Array = []
				for i in range(k):
					line.append((r + i) * cols + c)
				lines.append(line)
	# Diagonal top-left to bottom-right (slope down-right)
	if rows >= k and cols >= k:
		for r in range(rows - k + 1):
			for c in range(cols - k + 1):
				var line: Array = []
				for i in range(k):
					line.append((r + i) * cols + (c + i))
				lines.append(line)
	# Diagonal top-right to bottom-left (slope down-left)
	if rows >= k and cols >= k:
		for r in range(rows - k + 1):
			for c in range(k - 1, cols):
				var line: Array = []
				for i in range(k):
					line.append((r + i) * cols + (c - i))
				lines.append(line)

	# 4x4-preset-only extras: 2x2 squares and diamonds.
	if include_square_diamond and cols >= 2 and rows >= 2:
		for line_cells in square_cells(cols, rows):
			lines.append(line_cells)
		for line_cells in diamond_cells(cols, rows):
			lines.append(line_cells)

	return lines

# The four corner cell indices (top-left, top-right, bottom-left, bottom-right)
# of a cols x rows row-major board.
static func corner_indices(cols: int, rows: int) -> Array:
	return [0, cols - 1, (rows - 1) * cols, rows * cols - 1]

# The border cells that aren't corners — the "side" squares. On a 3x3 that's
# the four edge midpoints [1, 3, 5, 7]; on bigger boards it's every cell in
# the top/bottom row and left/right column except the four corners. Returned
# in ascending index order.
static func edge_indices(cols: int, rows: int) -> Array:
	var indices: Array = []
	if cols < 3 and rows < 3:
		return indices
	for r in range(rows):
		for c in range(cols):
			var on_border: bool = r == 0 or r == rows - 1 or c == 0 or c == cols - 1
			var is_corner: bool = (r == 0 or r == rows - 1) and (c == 0 or c == cols - 1)
			if on_border and not is_corner:
				indices.append(r * cols + c)
	return indices

# Every 2x2 block of cells on the board, as index arrays in
# top-left, top-right, bottom-left, bottom-right order.
static func square_cells(cols: int, rows: int) -> Array:
	var out: Array = []
	if cols < 2 or rows < 2:
		return out
	for r in range(rows - 1):
		for c in range(cols - 1):
			var tl := r * cols + c
			out.append([tl, tl + 1, tl + cols, tl + cols + 1])
	return out

# Every 4-cell diamond: the cells directly above, left, right, and below a
# single center cell. The center itself is not part of the pattern, so the
# center has to have a neighbor on all four sides — that means interior
# cells only, and no diamonds at all on a board narrower than 3.
static func diamond_cells(cols: int, rows: int) -> Array:
	var out: Array = []
	if cols < 3 or rows < 3:
		return out
	for r in range(1, rows - 1):
		for c in range(1, cols - 1):
			var center := r * cols + c
			out.append([center - cols, center - 1, center + 1, center + cols])
	return out

# ---------------------------------------------------------------------------
# Pattern construction
# ---------------------------------------------------------------------------

# Wrap a cell list into a scored pattern Dictionary. `cells` is copied and
# sorted so the generated `id` is order-independent — two callers building
# the same shape from different directions get the same id.
#
# `claim_key` is what the claim bookkeeping keys off (see `pattern_claim_key`).
# It defaults to the pattern's own id — "this exact shape pays once per
# player per round". Pass a shared key to make a whole family of patterns
# pay out only once between them, which is what the "any N side squares"
# condition needs: holding all four sides of a 3x3 completes four different
# 3-cell subsets, and that's one achievement, not four.
static func make_pattern(kind: String, cells: Array, points: int, claim_key: String = "") -> Dictionary:
	var sorted_cells: Array = cells.duplicate()
	sorted_cells.sort()
	var parts: Array = []
	for idx in sorted_cells:
		parts.append(str(idx))
	var id: String = "%s:%s" % [kind, ",".join(parts)]
	return {
		"kind": kind,
		"cells": sorted_cells,
		"points": points,
		"id": id,
		"claim": id if claim_key == "" else claim_key,
		"name": String(KIND_NAMES.get(kind, kind)),
	}

# k-in-a-row patterns (horizontal, vertical, both diagonals), each worth
# `points`. Reuses `generate_win_lines` with the extras switched off so
# there's exactly one implementation of the line math.
static func line_patterns(cols: int, rows: int, k: int, points: int) -> Array:
	var out: Array = []
	for cells in generate_win_lines(cols, rows, k, false):
		out.append(make_pattern(KIND_LINE, cells, points))
	return out

# The single "own all four corners" pattern. Returns an empty Array on a
# board too small to have four distinct corners.
static func corners_patterns(cols: int, rows: int, points: int) -> Array:
	if cols < 2 or rows < 2:
		return []
	return [make_pattern(KIND_CORNERS, corner_indices(cols, rows), points)]

# How many distinct "any `count` edge cells" patterns a board would produce.
# Used to decide whether generating them is affordable.
static func edge_combination_count(cols: int, rows: int, count: int) -> int:
	return combination_count(edge_indices(cols, rows).size(), count)

# True when `edge_patterns` will actually produce patterns for these
# arguments — i.e. the board has enough edge cells and the combination count
# is within MAX_EDGE_COMBINATIONS.
static func edge_patterns_available(cols: int, rows: int, count: int) -> bool:
	if count < 1:
		return false
	var available: int = edge_indices(cols, rows).size()
	if available < count:
		return false
	return edge_combination_count(cols, rows, count) <= MAX_EDGE_COMBINATIONS

# "Any `count` of the side squares" — every combination of `count` non-corner
# border cells, each worth `points`. On a 3x3 with count=3 that's the four
# ways to pick 3 of the cells [1, 3, 5, 7].
#
# Returns an empty Array when the request is out of range or would exceed
# MAX_EDGE_COMBINATIONS (see `edge_patterns_available`).
static func edge_patterns(cols: int, rows: int, count: int, points: int) -> Array:
	var out: Array = []
	if not edge_patterns_available(cols, rows, count):
		return out
	var pool: Array = edge_indices(cols, rows)
	for combo in combinations(pool, count):
		# All subsets share one claim key so the condition pays once per
		# player per round no matter which N sides they end up holding.
		out.append(make_pattern(KIND_EDGES, combo, points, KIND_EDGES))
	return out

# Every 2x2 square on the board, each worth `points`.
static func square_patterns(cols: int, rows: int, points: int) -> Array:
	var out: Array = []
	for cells in square_cells(cols, rows):
		out.append(make_pattern(KIND_SQUARE, cells, points))
	return out

# Every diamond on the board, each worth `points`.
static func diamond_patterns(cols: int, rows: int, points: int) -> Array:
	var out: Array = []
	for cells in diamond_cells(cols, rows):
		out.append(make_pattern(KIND_DIAMOND, cells, points))
	return out

# Drop the patterns that run through a closed tile, and nothing else (gold
# isn't re-applied). For terrain that changes mid-round, such as the Closing
# In boss rule's rising walls; pattern ids are untouched, so claims stay.
static func drop_blocked(patterns: Array, tiles: Array) -> Array:
	if tiles.is_empty():
		return patterns
	return patterns.filter(func(pattern):
		for idx in pattern_cells(pattern):
			if CLOSED_TILES.has(tile_at(tiles, int(idx))):
				return false
		return true)

# Every placement of the shape `offsets` ([row, col] pairs) on the board, in
# every rotation and mirror image, as index arrays. Orientations that come
# out identical (a ring looks the same every way up) are only listed once.
static func shape_cells(cols: int, rows: int, offsets: Array) -> Array:
	var orientations: Dictionary = {}
	var shape: Array = offsets.duplicate(true)
	for mirror in range(2):
		for turn in range(4):
			var norm := _normalize_offsets(shape)
			orientations[str(norm)] = norm
			# Rotate a quarter turn: (r, c) -> (c, -r).
			var rotated: Array = []
			for cell in shape:
				rotated.append([int(cell[1]), -int(cell[0])])
			shape = rotated
		# Mirror left-right for the second pass: (r, c) -> (r, -c).
		var mirrored: Array = []
		for cell in shape:
			mirrored.append([int(cell[0]), -int(cell[1])])
		shape = mirrored

	var out: Array = []
	for key in orientations:
		var norm: Array = orientations[key]
		var height := 0
		var width := 0
		for cell in norm:
			height = maxi(height, int(cell[0]) + 1)
			width = maxi(width, int(cell[1]) + 1)
		for r0 in range(rows - height + 1):
			for c0 in range(cols - width + 1):
				var cells: Array = []
				for cell in norm:
					cells.append((r0 + int(cell[0])) * cols + c0 + int(cell[1]))
				out.append(cells)
	return out

# Shift offsets so the smallest row and column are 0, and sort them, so two
# orientations that look the same compare equal.
static func _normalize_offsets(offsets: Array) -> Array:
	var min_r := 1 << 30
	var min_c := 1 << 30
	for cell in offsets:
		min_r = mini(min_r, int(cell[0]))
		min_c = mini(min_c, int(cell[1]))
	var out: Array = []
	for cell in offsets:
		out.append([int(cell[0]) - min_r, int(cell[1]) - min_c])
	out.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return out

# Every placement of a reward shape (one of SHAPE_OFFSETS' kinds),
# each worth `points`. They all share one claim key per kind, and are marked
# "separate": copies that don't overlap each pay (see `is_banked`).
static func reward_shape_patterns(kind: String, cols: int, rows: int, points: int) -> Array:
	var out: Array = []
	for cells in shape_cells(cols, rows, SHAPE_OFFSETS.get(kind, [])):
		var pattern := make_pattern(kind, cells, points, kind)
		pattern["separate"] = true
		out.append(pattern)
	return out

# Assemble the full pattern set for a board from a config Dictionary keyed by
# pattern kind:
#
#   {
#     "line":    {"enabled": true,  "points": 3},
#     "corners": {"enabled": true,  "points": 2},
#     "edges":   {"enabled": true,  "points": 1, "count": 3},
#     "square":  {"enabled": false, "points": 2},
#     "diamond": {"enabled": false, "points": 2},
#   }
#
# Missing keys are treated as disabled; a missing "points" falls back to
# DEFAULT_POINTS and a missing edge "count" to 3. Duplicate cell sets within
# the same kind are collapsed (the same shape can't be generated twice), but
# two different kinds covering the same cells stay separate patterns — the
# `kind` prefix in the id keeps them distinct, and each is worth its own
# points.
#
# The reward shapes (KIND_L, KIND_T, KIND_X, KIND_RING, KIND_KNIGHT) are
# configured the same way.
#
# `player` makes the whole set belong to one side: each pattern is tagged
# with it, and a tagged pattern only completes when that player fills it (see
# `pattern_owner`). Runs build each side's shapes this way, so you and the
# computer can score different things. 0, the default, means either player.
static func build_patterns(cols: int, rows: int, k: int, config: Dictionary, player: int = 0) -> Array:
	var out: Array = []
	var seen: Dictionary = {}

	var groups: Array = []
	if _kind_enabled(config, KIND_LINE):
		groups.append(line_patterns(cols, rows, k, _kind_points(config, KIND_LINE)))
	if _kind_enabled(config, KIND_CORNERS):
		groups.append(corners_patterns(cols, rows, _kind_points(config, KIND_CORNERS)))
	if _kind_enabled(config, KIND_EDGES):
		var count: int = _kind_count(config, KIND_EDGES)
		groups.append(edge_patterns(cols, rows, count, _kind_points(config, KIND_EDGES)))
	if _kind_enabled(config, KIND_SQUARE):
		groups.append(square_patterns(cols, rows, _kind_points(config, KIND_SQUARE)))
	if _kind_enabled(config, KIND_DIAMOND):
		groups.append(diamond_patterns(cols, rows, _kind_points(config, KIND_DIAMOND)))
	for kind in [KIND_L, KIND_T, KIND_X, KIND_RING, KIND_KNIGHT]:
		if _kind_enabled(config, kind):
			groups.append(reward_shape_patterns(kind, cols, rows, _kind_points(config, kind)))

	for group in groups:
		for pattern in group:
			var id: String = String(pattern.get("id", ""))
			if seen.has(id):
				continue
			seen[id] = true
			if player != 0:
				pattern["player"] = player
			out.append(pattern)
	return out

static func _kind_enabled(config: Dictionary, kind: String) -> bool:
	var entry: Variant = config.get(kind, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return false
	return bool(entry.get("enabled", false))

static func _kind_points(config: Dictionary, kind: String) -> int:
	var entry: Variant = config.get(kind, null)
	var fallback: int = int(DEFAULT_POINTS.get(kind, 1))
	if typeof(entry) != TYPE_DICTIONARY:
		return fallback
	return int(entry.get("points", fallback))

static func _kind_count(config: Dictionary, kind: String) -> int:
	var entry: Variant = config.get(kind, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return 3
	return int(entry.get("count", 3))

# ---------------------------------------------------------------------------
# Pattern accessors — tolerate both the Dictionary and bare-Array shapes.
# ---------------------------------------------------------------------------

static func pattern_cells(pattern: Variant) -> Array:
	if typeof(pattern) == TYPE_DICTIONARY:
		var cells: Variant = pattern.get("cells", [])
		return cells if cells is Array else []
	if pattern is Array:
		return pattern
	return []

static func pattern_points(pattern: Variant) -> int:
	if typeof(pattern) == TYPE_DICTIONARY:
		return int(pattern.get("points", 0))
	return 0

static func pattern_id(pattern: Variant) -> String:
	if typeof(pattern) == TYPE_DICTIONARY and pattern.has("id"):
		return String(pattern["id"])
	# Bare-Array patterns have no kind, so fall back to the cell list.
	var parts: Array = []
	for idx in pattern_cells(pattern):
		parts.append(str(idx))
	return ",".join(parts)

static func pattern_name(pattern: Variant) -> String:
	if typeof(pattern) == TYPE_DICTIONARY:
		return String(pattern.get("name", pattern.get("kind", "Pattern")))
	return "Line"

# The key the claim bookkeeping uses for this pattern. Patterns sharing a key
# pay out only once between them per player per round (or, for "separate"
# ones, once per copy that doesn't overlap); by default each pattern is its
# own key. See `make_pattern`.
static func pattern_claim_key(pattern: Variant) -> String:
	if typeof(pattern) == TYPE_DICTIONARY and pattern.has("claim"):
		return String(pattern["claim"])
	return pattern_id(pattern)

# Make every pattern pay a player at most once a round in the same squares, even
# if it's broken up and rebuilt there. Changes the patterns in place.
static func score_once(patterns: Array) -> void:
	for pattern in patterns:
		pattern["once"] = true

static func _is_once(pattern: Variant) -> bool:
	return typeof(pattern) == TYPE_DICTIONARY and bool(pattern.get("once", false))

static func _is_separate(pattern: Variant) -> bool:
	return typeof(pattern) == TYPE_DICTIONARY and bool(pattern.get("separate", false))

# A player's claim record says which of their marks have already been paid for:
#
#   {kind: {"marks": {cell: true}, "copies": [[cell, ...], ...], "places": {id: true}}}
#
# "marks" are the cells holding marks spent on a shape of that kind. "copies"
# lists the paid shapes still standing, for the kinds that share a claim key.
# When marks move the record moves with them (see `carry_claims`), so a shape
# can't be paid for again by sliding it somewhere new. "places" is only kept for
# patterns that pay once (see `score_once`): the ones that have, by id. It
# belongs to the squares, so it stays put whatever the marks do.

# True when `pattern`, completed, wouldn't pay a player whose claim record is
# `owned`. It needs at least one mark that hasn't been spent on its kind yet
# (an empty cell counts: it would take a new mark). Kinds that share a claim key
# also don't pay while a paid copy stands: any copy for the side squares, one
# it shares a cell with for the "separate" shapes.
static func is_banked(owned: Dictionary, pattern: Variant) -> bool:
	var record: Dictionary = owned.get(_claim_kind(pattern), {})
	if record.is_empty():
		return false
	if _is_once(pattern) and record.get("places", {}).has(pattern_id(pattern)):
		return true
	# Plain loops: the computer asks this for every shape on every move it weighs.
	var cells := pattern_cells(pattern)
	for copy in record.get("copies", []):
		if not _is_separate(pattern):
			return true
		for idx in cells:
			if copy.has(idx):
				return true
	var spent: Dictionary = record.get("marks", {})
	for idx in cells:
		if not spent.has(idx):
			return false
	return true

# True when the only thing stopping `pattern` from paying is that it has already
# paid in these same squares (see `score_once`), not a paid copy still standing.
static func has_paid_here(owned: Dictionary, pattern: Variant) -> bool:
	var record: Dictionary = owned.get(_claim_kind(pattern), {})
	if not _is_once(pattern) or not record.get("places", {}).has(pattern_id(pattern)):
		return false
	return not record.get("copies", []).any(func(copy):
		return not _is_separate(pattern) or pattern_cells(pattern).any(func(idx): return copy.has(idx)))

# True when `pattern` shares its claim with a paid copy still standing in other
# squares (an L touching one that has paid), rather than being that copy.
static func overlaps_paid_copy(owned: Dictionary, pattern: Variant) -> bool:
	var copies: Array = owned.get(_claim_kind(pattern), {}).get("copies", [])
	var cells := pattern_cells(pattern)
	return not copies.has(cells) and copies.any(func(copy):
		return not _is_separate(pattern) or cells.any(func(idx): return copy.has(idx)))

# Record in `owned` that `pattern` has paid.
static func bank(owned: Dictionary, pattern: Variant) -> void:
	var record: Dictionary = owned.get_or_add(_claim_kind(pattern), {})
	_spend(record, pattern)
	if _is_once(pattern):
		record.get_or_add("places", {})[pattern_id(pattern)] = true
	if _shares_claim(pattern):
		record.get_or_add("copies", []).append(pattern_cells(pattern).duplicate())

static func _spend(record: Dictionary, pattern: Variant) -> void:
	var spent: Dictionary = record.get_or_add("marks", {})
	for idx in pattern_cells(pattern):
		spent[int(idx)] = true

static func _claim_kind(pattern: Variant) -> String:
	return String(pattern.get("kind", KIND_LINE)) if typeof(pattern) == TYPE_DICTIONARY else KIND_LINE

static func _shares_claim(pattern: Variant) -> bool:
	return pattern_claim_key(pattern) != pattern_id(pattern)

# Bring the claim records up to date with the board: forget marks that are
# gone and copies that no longer stand. A finished shape that went unpaid (it
# overlapped a paid one) has its marks spent too, so it can't start paying by
# itself once the paid one is broken up. `completed` is what completed_patterns
# finds on `board`.
static func refresh_claims(claimed: Dictionary, board: Array, completed: Array) -> void:
	for player in claimed:
		for kind in claimed[player]:
			var spent: Dictionary = claimed[player][kind].get("marks", {})
			for idx in spent.keys():
				if int(board[idx]) != int(player):
					spent.erase(idx)
	var standing := {1: {}, 2: {}}
	for entry in completed:
		var pattern: Variant = entry["pattern"]
		var owner := int(entry["player"])
		var kind := _claim_kind(pattern)
		if not _shares_claim(pattern) or not claimed[owner].has(kind):
			continue
		_spend(claimed[owner][kind], pattern)
		# Holding all four sides is several of the side-squares patterns at
		# once. They paid as one, so none of them is left to pay later.
		if _is_once(pattern) and not _is_separate(pattern):
			claimed[owner][kind].get_or_add("places", {})[pattern_id(pattern)] = true
		standing[owner].get_or_add(kind, {})[pattern_cells(pattern)] = true
	for player in standing:
		for kind in claimed[player]:
			var record: Dictionary = claimed[player][kind]
			if record.has("copies"):
				var whole: Dictionary = standing[player].get(kind, {})
				record["copies"] = record["copies"].filter(func(copy): return whole.has(copy))

# The claim records after marks have moved: `moved` maps each cell whose mark
# left it to the cell it went to, or -1 when it was lost (see
# BoardMotion.moved_cells). Returns a new Dictionary.
static func carry_claims(claimed: Dictionary, moved: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for player in claimed:
		out[player] = {}
		for kind in claimed[player]:
			var record: Dictionary = claimed[player][kind]
			var spent: Dictionary = {}
			for idx in record.get("marks", {}):
				var to := int(moved.get(idx, idx))
				if to >= 0:
					spent[to] = true
			var copies: Array = []
			for copy in record.get("copies", []):
				var cells: Array = copy.map(func(idx): return int(moved.get(idx, idx)))
				if not cells.has(-1):
					cells.sort()
					copies.append(cells)
			out[player][kind] = {"marks": spent, "copies": copies}
			if record.has("places"):
				out[player][kind]["places"] = record["places"].duplicate()
	return out

# ---------------------------------------------------------------------------
# Board inspection
# ---------------------------------------------------------------------------

# The player a pattern belongs to (see `build_patterns`), or 0 when either
# player can complete it.
static func pattern_player(pattern: Variant) -> int:
	if typeof(pattern) == TYPE_DICTIONARY:
		return int(pattern.get("player", 0))
	return 0

# Which player, if any, owns every cell of `pattern`. Returns 1, 2, or 0
# for "nobody yet". A pattern that belongs to one player (see `build_patterns`)
# is never owned by the other, even if they fill every cell.
static func pattern_owner(board: Array, pattern: Variant) -> int:
	var cells: Array = pattern_cells(pattern)
	if cells.is_empty():
		return 0
	var first: int = int(board[cells[0]])
	if first == 0:
		return 0
	for idx in cells:
		if int(board[idx]) != first:
			return 0
	var only := pattern_player(pattern)
	if only != 0 and first != only:
		return 0
	return first

# True when no cell that can take a piece is empty. Closed tiles (walls,
# pits, gaps) are always empty and never count.
static func is_board_full(board: Array, tiles: Array = []) -> bool:
	if tiles.is_empty():
		return not 0 in board
	for i in range(board.size()):
		if int(board[i]) == 0 and is_open(tiles, i):
			return false
	return true

# The tile on cell `index`, or "" for plain ground.
static func tile_at(tiles: Array, index: int) -> String:
	if index < 0 or index >= tiles.size():
		return ""
	return String(tiles[index])

# True when a piece can sit on cell `index` (it isn't a wall, pit or gap).
static func is_open(tiles: Array, index: int) -> bool:
	return not CLOSED_TILES.has(tile_at(tiles, index))

# The most walls, pits and gaps `scatter_tiles` puts on a board of `total`
# cells, so there's always a game left to play.
static func max_closed_tiles(total: int) -> int:
	return total / 3

# A tiles Array for free play: `counts` (tile kind -> how many) scattered at
# random over `total` cells. What doesn't fit is left out. Empty when nothing
# is asked for, and then `rng` isn't touched.
static func scatter_tiles(total: int, counts: Dictionary, rng: RandomNumberGenerator) -> Array:
	var closed: Array = []
	var open: Array = []
	for kind in TILE_NAMES:
		for n in range(int(counts.get(kind, 0))):
			(closed if CLOSED_TILES.has(kind) else open).append(kind)
	if closed.is_empty() and open.is_empty():
		return []
	# Shuffled, so that whatever gets left out is left out evenly.
	_shuffle(closed, rng)
	_shuffle(open, rng)
	var tiles: Array = closed.slice(0, max_closed_tiles(total)) + open
	tiles.resize(total)
	for i in range(total):
		if tiles[i] == null:
			tiles[i] = ""
	_shuffle(tiles, rng)
	return tiles

static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = list[i]
		list[i] = list[j]
		list[j] = swap

# A turn has ended: move the fire tiles' countdowns on. `fires` maps each fire
# cell with a piece on it to [turns left, whose piece]; a piece that wasn't
# there a turn ago starts at FIRE_TURNS. Returns the new "fires", and the cells
# whose pieces have "burnt" (which the caller takes off the board).
static func tend_fires(board: Array, tiles: Array, fires: Dictionary) -> Dictionary:
	var next: Dictionary = {}
	var burnt: Array = []
	for i in range(mini(board.size(), tiles.size())):
		var piece := int(board[i])
		if piece == 0 or String(tiles[i]) != TILE_FIRE:
			continue
		var fire: Array = fires.get(i, [])
		if fire.is_empty() or int(fire[1]) != piece:
			next[i] = [FIRE_TURNS, piece]
		elif int(fire[0]) <= 1:
			burnt.append(i)
		else:
			next[i] = [int(fire[0]) - 1, piece]
	return {"fires": next, "burnt": burnt}

# The countdowns after marks have moved (`moved` as in carry_claims): a piece
# that has left its fire is safe, and the next one there starts afresh.
static func carry_fires(fires: Dictionary, moved: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for cell in fires:
		if not moved.has(cell):
			out[cell] = fires[cell]
	return out

# Fit a pattern set to the board's terrain: drop every pattern that runs
# through a closed tile (it could never be completed), and add 1 point for
# each gold tile a pattern covers. Returns a new Array; patterns that change
# are copied, so the input is left alone.
static func apply_tiles(patterns: Array, tiles: Array) -> Array:
	if tiles.is_empty():
		return patterns
	var out: Array = []
	for pattern in patterns:
		var gold := 0
		var blocked := false
		for idx in pattern_cells(pattern):
			var t := tile_at(tiles, int(idx))
			if CLOSED_TILES.has(t):
				blocked = true
				break
			if t == TILE_GOLD:
				gold += 1
		if blocked:
			continue
		if gold > 0 and typeof(pattern) == TYPE_DICTIONARY:
			var golden: Dictionary = pattern.duplicate()
			golden["points"] = int(golden.get("points", 0)) + gold
			out.append(golden)
		else:
			out.append(pattern)
	return out

# Inspect a board (row-major, 0 = empty, 1 = X, 2 = O) against a precomputed
# set of winning patterns (Dictionaries or bare index Arrays). Returns:
#   1 or 2 — the winning player's mark
#   -1     — draw (board full, no winner)
#    0     — game still in progress
#
# This is the "first completed pattern ends the round" rule; the points
# system doesn't come into it.
static func check_winner(board: Array, win_patterns: Array) -> int:
	for pattern in win_patterns:
		var owner := pattern_owner(board, pattern)
		if owner != 0:
			return owner
	if not is_board_full(board):
		return 0
	return -1

# Every pattern currently completed, as `{"player": int, "pattern": Variant}`
# entries in the order the patterns were generated.
static func completed_patterns(board: Array, win_patterns: Array) -> Array:
	var out: Array = []
	for pattern in win_patterns:
		# Most shapes aren't anywhere near complete. Passing over those here,
		# without calling a function for each, is what lets the computer weigh
		# up a board with thousands of them.
		var cells: Array = pattern["cells"] if pattern is Dictionary else pattern
		if cells.is_empty() or board[cells[0]] == 0 or board[cells[-1]] != board[cells[0]]:
			continue
		var owner := pattern_owner(board, pattern)
		if owner != 0:
			out.append({"player": owner, "pattern": pattern})
	return out

# Completed patterns that the owning player hasn't banked yet. `claimed` maps
# player mark -> that player's claim record (see `bank`), and is NOT modified
# here — the caller decides whether to bank what comes back (`resolve_round` does).
#
# This is what stops a player from farming the same pattern over and over by
# shifting it about: a shape only pays if it has a mark in it that hasn't been
# spent on that kind of shape already (see `is_banked`), and under `score_once`
# only if it hasn't paid in those squares before. The other player can still
# score it.
#
# Results are deduplicated by (player, claim key), so a family of patterns
# that share a key — the side-squares subsets — yields at most one entry even
# when several of them complete on the same move. Where several patterns share
# a key, the highest-value one is the one returned. "Separate" shapes yield an
# entry per copy that overlaps no other, the most valuable copies first.
static func collect_unclaimed(board: Array, win_patterns: Array, claimed: Dictionary) -> Array:
	return _unclaimed(completed_patterns(board, win_patterns), claimed)

static func _unclaimed(completed: Array, claimed: Dictionary) -> Array:
	var out: Array = []
	# Claim key -> index into `out`, so a later, better-paying pattern with the
	# same key replaces the one already collected.
	var seen: Dictionary = {}
	var copies: Array = []
	for entry in completed:
		var pattern: Variant = entry["pattern"]
		var owner := int(entry["player"])
		var key: String = pattern_claim_key(pattern)
		var owned: Variant = claimed.get(owner, {})
		if typeof(owned) == TYPE_DICTIONARY and is_banked(owned, pattern):
			continue
		if _is_separate(pattern):
			copies.append({"player": owner, "pattern": pattern, "order": copies.size()})
			continue
		var dedupe_key: String = "%d:%s" % [owner, key]
		if seen.has(dedupe_key):
			var at: int = seen[dedupe_key]
			if pattern_points(pattern) > pattern_points(out[at]["pattern"]):
				out[at] = {"player": owner, "pattern": pattern}
			continue
		seen[dedupe_key] = out.size()
		out.append({"player": owner, "pattern": pattern})
	copies.sort_custom(func(a, b):
		var pa := pattern_points(a["pattern"])
		var pb := pattern_points(b["pattern"])
		return pa > pb or (pa == pb and int(a["order"]) < int(b["order"])))
	var taken := {1: {}, 2: {}}
	for copy in copies:
		var player := int(copy["player"])
		if is_banked(taken[player], copy["pattern"]):
			continue
		bank(taken[player], copy["pattern"])
		out.append({"player": player, "pattern": copy["pattern"]})
	return out

# Total points a player would hold if every listed pattern were theirs.
static func total_points(entries: Array, player: int) -> int:
	var sum := 0
	for entry in entries:
		if int(entry.get("player", 0)) == player:
			sum += pattern_points(entry.get("pattern", null))
	return sum

# ---------------------------------------------------------------------------
# Round resolution
# ---------------------------------------------------------------------------

# Score `board` and decide whether the round is over, without touching any
# game state. This is the one rulebook for the round: Main.gd runs it after
# every real move, and AIPlayer runs it on every move it considers. Because
# both use it, the computer can't misjudge a position the game would score
# differently.
#
#   claimed      — player -> claim record (see `is_banked`), banked so far this
#                  round, and already moved along with the marks if this move
#                  slid any (see `carry_claims`)
#   round_points — player -> points banked so far this round
#                  (`target` can differ by player: see `target_of`)
#   points_mode  — true for "first to `target` points", false for the classic
#                  "first completed condition takes the round"
#   mover        — the player who just moved; wins exact ties
#   tiles        — the board's terrain, if any; only "is the board full?"
#                  needs it (closed tiles never fill up)
#   arrows       — what's needed to see who can still press an arrow on a full
#                  board (see `full_board_turn`), counted after the move. Left
#                  out, a full board ends the round. With "opening" set, a piece
#                  is about to burn up, so the board won't stay full.
#
# Returns a Dictionary:
#   "winner"  — 0 while the round goes on, 1 or 2 for a winner, -1 for a draw
#   "awarded" — the {"player", "pattern"} entries this resolution paid out,
#               most valuable first
#   "points"  — a fresh copy of round_points with those payouts added
#   "claimed" — a fresh copy of claimed with those payouts banked
#   "turn"    — on a full board that plays on, the side that has to press an
#               arrow next; otherwise 0
# The caller adopts "points" and "claimed" to apply the move; the AI just
# reads them and throws them away.
static func resolve_round(
		board: Array,
		patterns: Array,
		claimed: Dictionary,
		round_points: Dictionary,
		points_mode: bool,
		target: Variant,
		mover: int,
		tiles: Array = [],
		arrows: Dictionary = {}) -> Dictionary:
	var points := {1: int(round_points.get(1, 0)), 2: int(round_points.get(2, 0))}
	var new_claimed: Dictionary = claimed.duplicate(true)
	for p in [1, 2]:
		if typeof(new_claimed.get(p, null)) != TYPE_DICTIONARY:
			new_claimed[p] = {}

	var completed := completed_patterns(board, patterns)
	var awarded: Array = []
	var winner := 0
	if points_mode:
		# Bank every newly completed condition. A single shift can complete
		# several at once, and each one pays. Then see if anyone hit the target.
		awarded = _unclaimed(completed, new_claimed)
		awarded.sort_custom(func(a, b):
			return pattern_points(a["pattern"]) > pattern_points(b["pattern"]))
		for entry in awarded:
			var player := int(entry["player"])
			points[player] += pattern_points(entry["pattern"])
			bank(new_claimed[player], entry["pattern"])
		refresh_claims(new_claimed, board, completed)
		winner = points_leader(points, target, mover)
	else:
		# Classic rule: the first completed condition takes the round outright,
		# whatever it's worth. When one move completes several at once (quite
		# possible after a shift), the most valuable one is credited, with ties
		# going to the player who just moved.
		var best: Variant = null
		for entry in completed:
			if best == null or _outranks(entry, best, mover):
				best = entry
		if best != null:
			winner = int(best["player"])
			points[winner] += pattern_points(best["pattern"])
			awarded = [best]

	var turn := 0
	var full := is_board_full(board, tiles) and not bool(arrows.get("opening", false))
	if winner == 0 and full:
		turn = full_board_turn(board, points if points_mode else {}, tiles, arrows)
	if winner == 0 and turn == 0 and full:
		# Board full, no arrows to play on with, and nobody reached the
		# target. In points mode the round
		# still has a result: whoever banked more takes it, and dead even is a
		# draw. In classic mode a full board is simply a draw.
		if points_mode and points[1] != points[2]:
			winner = 1 if points[1] > points[2] else 2
		else:
			winner = -1

	return {"winner": winner, "awarded": awarded, "points": points, "claimed": new_claimed, "turn": turn}

# True when an arrow press by `player` leaves them on turn: the board is full,
# and the other side has no arrows to open it with. Running out has a price:
# they don't get first pick of the squares someone else had to clear.
static func arrow_keeps_turn(board: Array, tiles: Array, shifts_left: Dictionary, player: int) -> bool:
	return int(shifts_left.get(3 - player, 0)) <= 0 and is_board_full(board, tiles)

# Who plays on once the board is full: a side with an arrow that would move
# something, unless it's ahead (it would only be giving the lead away, so it
# waits for the other side to run out). 0 means nobody can, and the round is
# over. `arrows` holds:
#   shifts_left — player -> arrow uses left
#   cols, rows  — the board's size
#   next        — the side whose turn it would be, asked first
#   wrap        — (optional) players whose pieces wrap (see `shift_board`)
static func full_board_turn(board: Array, points: Dictionary, tiles: Array, arrows: Dictionary) -> int:
	if arrows.is_empty():
		return 0
	var movable := false
	for direction in SHIFT_DIRECTIONS:
		if shift_board(board, int(arrows["cols"]), int(arrows["rows"]), direction, arrows.get("wrap", []), tiles) != board:
			movable = true
			break
	if not movable:
		return 0
	var next := int(arrows["next"])
	for player in [next, 3 - next]:
		var ahead: bool = int(points.get(player, 0)) > int(points.get(3 - player, 0))
		if not ahead and int(arrows["shifts_left"].get(player, 0)) > 0:
			return player
	return 0

# The points `player` needs: `target` is a number for both sides, or
# {1: ..., 2: ...} when one side needs fewer.
static func target_of(target: Variant, player: int) -> int:
	return int(target[player]) if target is Dictionary else int(target)

# Which player, if any, has reached `target`. If both crossed it in the same
# resolution the higher total takes the round, and a dead-even tie goes to
# `mover`, the player who just moved.
static func points_leader(points: Dictionary, target: Variant, mover: int) -> int:
	var px: int = int(points.get(1, 0))
	var po: int = int(points.get(2, 0))
	var x_hit: bool = px >= target_of(target, 1)
	var o_hit: bool = po >= target_of(target, 2)
	if x_hit and o_hit:
		if px != po:
			return 1 if px > po else 2
		return mover
	if x_hit:
		return 1
	if o_hit:
		return 2
	return 0

# Tie-break between two completed patterns in classic mode: more points wins,
# and an exact tie goes to whichever belongs to the player who just moved.
static func _outranks(candidate: Dictionary, incumbent: Dictionary, mover: int) -> bool:
	var cp := pattern_points(candidate["pattern"])
	var ip := pattern_points(incumbent["pattern"])
	if cp != ip:
		return cp > ip
	return int(candidate["player"]) == mover and int(incumbent["player"]) != mover

# ---------------------------------------------------------------------------
# Notakto
# ---------------------------------------------------------------------------
# Tic-tac-toe where both players place X, on one or more 3x3 boards. Three in a
# row kills its board, and whoever kills the last board loses.
# https://en.wikipedia.org/wiki/Notakto
#
# The boards sit side by side in one grid with a column of gaps between them.
# Shapes never run through a gap (see `apply_tiles`), so each board's lines
# stay its own. Every mark is a 1, whoever placed it.
const NOTAKTO_MAX_BOARDS := 3

static func notakto_cols(boards: int) -> int:
	return 4 * boards - 1

# The terrain that parts the boards.
static func notakto_tiles(boards: int) -> Array:
	var tiles: Array = []
	for index in range(3 * notakto_cols(boards)):
		tiles.append(TILE_VOID if notakto_board_of(index, boards) < 0 else "")
	return tiles

# `tiles` with the `dead` boards bolted down, for shift_board: an arrow slides
# every live board, and marks pushed into a gap are lost as at the edge.
# A slide never finishes a line: a board's marks move together, and the row or
# column they leave behind is empty.
static func notakto_slide_tiles(tiles: Array, dead: Array, boards: int) -> Array:
	var out: Array = tiles.duplicate()
	for at in dead:
		for cell in range(9):
			out[notakto_cell(at, cell, boards)] = TILE_BOLT
	return out

# Which board the grid's cell `index` is on, from 0, or -1 for a gap.
static func notakto_board_of(index: int, boards: int) -> int:
	var col := index % notakto_cols(boards)
	return -1 if col % 4 == 3 else col / 4

# The grid index of cell `cell` (0 to 8) of board `at`.
static func notakto_cell(at: int, cell: int, boards: int) -> int:
	return cell / 3 * notakto_cols(boards) + at * 4 + cell % 3

# The dead boards: board -> the lines that killed it (one mark can finish
# several), as arrays of cells.
static func notakto_dead(board: Array, patterns: Array, boards: int) -> Dictionary:
	var dead: Dictionary = {}
	for entry in completed_patterns(board, patterns):
		var line := pattern_cells(entry["pattern"])
		dead.get_or_add(notakto_board_of(int(line[0]), boards), []).append(line)
	return dead

# `resolve_round` for Notakto: `mover` loses once every board is dead. There
# are no points and no draws; a full 3x3 board always has a line in it.
static func resolve_notakto(board: Array, patterns: Array, boards: int, mover: int) -> Dictionary:
	var over := notakto_dead(board, patterns, boards).size() >= boards
	return {"winner": 3 - mover if over else 0, "awarded": [], "points": {1: 0, 2: 0},
		"claimed": {1: {}, 2: {}}, "turn": 0}

# ---------------------------------------------------------------------------
# Shifting
# ---------------------------------------------------------------------------

const SHIFT_DIRECTIONS := ["up", "down", "left", "right"]

# The board after sliding every piece one cell in `direction` ("up", "down",
# "left" or "right"). Pieces pushed off the edge are removed, and the row or
# column left behind is empty. Returns a new array and leaves `board` alone.
# An unknown direction returns an unchanged copy.
#
# Pieces belonging to a player listed in `wrap_players` don't fall off the
# edge: they come back in on the opposite edge (the run's Wraparound relic),
# as long as that cell is free.
#
# `tiles` adds terrain (see the TILE_* constants):
#   wall — a piece won't move into it, and so neither will the pieces behind
#   pit, gap — a piece that moves into one is lost
#   ice  — a piece that lands on ice keeps going, one cell at a time
#   bolt — a piece on it doesn't move (and blocks the pieces behind it)
#
# Each row (or column) is worked from its leading edge backwards, so every
# piece sees where the ones ahead of it ended up. On a plain board that's the
# same as everything moving one step at once.
#
# `only_cell` (the run's Nudge item) shifts just the one row (for left and
# right) or column (for up and down) through that cell; the rest stay put.
static func shift_board(
		board: Array, cols: int, rows: int, direction: String,
		wrap_players: Array = [], tiles: Array = [], only_cell: int = -1) -> Array:
	var lines := shift_lines(cols, rows, direction, only_cell)
	if lines.is_empty():
		return board.duplicate()
	var out: Array = board.duplicate()
	for line in lines:
		var wrapped: Array = []
		for i in range(line.size()):
			var piece := int(out[line[i]])
			if piece == 0 or tile_at(tiles, line[i]) == TILE_BOLT:
				continue
			var pos := i
			while true:
				if pos == 0:
					# Off the leading edge.
					out[line[0]] = 0
					if wrap_players.has(piece):
						wrapped.append(piece)
					break
				var ahead: int = line[pos - 1]
				var t := tile_at(tiles, ahead)
				if t == TILE_WALL or int(out[ahead]) != 0:
					break  # blocked: the piece stays put
				out[line[pos]] = 0
				if t == TILE_PIT or t == TILE_VOID:
					break  # fell in
				out[ahead] = piece
				pos -= 1
				if t != TILE_ICE:
					break  # only ice keeps a piece sliding
		# Wrapping pieces come back in on the far edge, if there's room.
		var far: int = line[line.size() - 1]
		for piece in wrapped:
			if int(out[far]) == 0 and is_open(tiles, far):
				out[far] = piece
	return out

# The lines a shift walks: every row or column (see _shift_lines), or with
# `only_cell` just the one through that cell.
static func shift_lines(cols: int, rows: int, direction: String, only_cell: int = -1) -> Array:
	var lines := _shift_lines(cols, rows, direction)
	if only_cell < 0:
		return lines
	return lines.filter(func(line): return line.has(only_cell))

# The board's rows (for left/right) or columns (for up/down) as index lists,
# each ordered from the edge the pieces are moving toward.
static func _shift_lines(cols: int, rows: int, direction: String) -> Array:
	var lines: Array = []
	match direction:
		"left", "right":
			for r in range(rows):
				var line: Array = []
				for c in range(cols):
					line.append(r * cols + c)
				if direction == "right":
					line.reverse()
				lines.append(line)
		"up", "down":
			for c in range(cols):
				var line: Array = []
				for r in range(rows):
					line.append(r * cols + c)
				if direction == "down":
					line.reverse()
				lines.append(line)
	return lines

# ---------------------------------------------------------------------------
# Rival and boss-rule helpers (runs)
# ---------------------------------------------------------------------------

# The cell opposite `index` through the board's center (a half turn). The
# Mirror rival answers your placement here. The center cell of an odd board
# is its own mirror.
static func mirror_cell(index: int, cols: int, rows: int) -> int:
	return cols * rows - 1 - index

# Where a mark placed on `index` comes to rest under the Gravity boss rule:
# it falls straight down until the cell below is taken, a wall, or off the
# bottom. Returns -1 when the mark can't be placed there at all (the cell is
# taken or closed) or would fall into a pit or gap and be lost.
static func drop_cell(board: Array, cols: int, rows: int, index: int, tiles: Array = []) -> int:
	if index < 0 or index >= board.size() or int(board[index]) != 0 or not is_open(tiles, index):
		return -1
	var pos := index
	while pos + cols < cols * rows:
		var below := pos + cols
		var t := tile_at(tiles, below)
		if int(board[below]) != 0 or t == TILE_WALL:
			break
		if t == TILE_PIT or t == TILE_VOID:
			return -1
		pos = below
	return pos

# Every cell a Gravity placement can come to rest in right now: the cells
# whose drop ends where they are.
static func landing_cells(board: Array, cols: int, rows: int, tiles: Array = []) -> Array:
	var out: Array = []
	for i in range(board.size()):
		if drop_cell(board, cols, rows, i, tiles) == i:
			out.append(i)
	return out

# True for a k-in-a-row pattern that runs diagonally (the Crooked Lines curse
# stops yours scoring).
static func is_diagonal_line(pattern: Variant, cols: int) -> bool:
	if typeof(pattern) != TYPE_DICTIONARY or String(pattern.get("kind", "")) != KIND_LINE:
		return false
	var cells: Array = pattern_cells(pattern)
	if cells.size() < 2:
		return false
	var rows_seen: Dictionary = {}
	var cols_seen: Dictionary = {}
	for idx in cells:
		rows_seen[int(idx) / cols] = true
		cols_seen[int(idx) % cols] = true
	return rows_seen.size() > 1 and cols_seen.size() > 1

# A square `size` x `size` board turned a quarter turn clockwise: the top row
# becomes the right-hand column. Returns a new array. (The run's Rotate item.)
# Only the pieces turn; the terrain in `tiles` stays where it is, and a piece
# that lands on a closed tile (wall, pit, gap) is lost.
static func rotate_board(board: Array, size: int, tiles: Array = []) -> Array:
	var out: Array = []
	out.resize(size * size)
	for r in range(size):
		for c in range(size):
			out[r * size + c] = board[(size - 1 - c) * size + r]
	for i in range(out.size()):
		if int(out[i]) != 0 and not is_open(tiles, i):
			out[i] = 0
	return out

# ---------------------------------------------------------------------------
# Combinatorics
# ---------------------------------------------------------------------------

# n choose k, computed iteratively to keep the intermediate values small.
# Returns 0 for out-of-range k.
static func combination_count(n: int, k: int) -> int:
	if k < 0 or k > n:
		return 0
	if k == 0 or k == n:
		return 1
	var kk: int = mini(k, n - k)
	var result := 1
	for i in range(kk):
		result = result * (n - i) / (i + 1)
	return result

# All `k`-element subsets of `pool`, each in the pool's original order.
# Iterative (index-odometer) rather than recursive so deep k values don't
# grow the call stack.
static func combinations(pool: Array, k: int) -> Array:
	var out: Array = []
	var n: int = pool.size()
	if k < 0 or k > n:
		return out
	if k == 0:
		out.append([])
		return out

	var idx: Array = []
	for i in range(k):
		idx.append(i)
	while true:
		var combo: Array = []
		for i in idx:
			combo.append(pool[i])
		out.append(combo)
		# Advance the odometer: find the rightmost index with room to grow.
		var pos := k - 1
		while pos >= 0 and idx[pos] == n - k + pos:
			pos -= 1
		if pos < 0:
			break
		idx[pos] += 1
		for j in range(pos + 1, k):
			idx[j] = idx[j - 1] + 1
	return out
