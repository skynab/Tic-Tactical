extends RefCounted
class_name RunState

# One roguelike run: a ladder of rounds against the computer, a pool of
# hearts, your build (the shapes you score, relics, items), and the seed
# everything random in the run is rolled from.
#
# Pure bookkeeping, with no nodes and no UI. Main.gd owns one of these while a
# run is in progress, asks it which round to set up next, and reports each
# round's result back through `record_result`. That keeps the run rules
# testable on their own (see tests/test_run_state.gd).
#
# Rules
#   - Every round is played to a points target against the computer. You are
#     X and always move first; the computer is O.
#   - Win a round to move on to the next. Win the last one and the run is won.
#   - Lose a round and you lose a heart, then play that round again. Run out
#     of hearts and the run is over.
#   - A draw costs nothing; the round is simply replayed.
#
# Your build
#   - You start with one scoring shape, In a row. The computer scores the
#     shapes its round lists, so the two of you can score different things.
#   - After each round you win (except the last) you pick one of three
#     rewards: a new shape or +1 point on one you have, a relic (a rule that
#     bends in your favor for the rest of the run), or an item (a one-shot
#     move you can use on your turn), or a heart back if you've lost one.
#   - Everything you pick carries through the rest of the run.
#   - From the third reward screen on, the item slot is sometimes a cursed
#     bargain instead: two rewards at once, plus a curse that sticks.
#
# Rivals and bosses
#   - The middle rounds each pit you against a rival, a computer with its own
#     twist (see RIVALS), and the boss round brings a boss rule that changes
#     the round (see BOSS_RULES). Which ones each run gets is drawn from the
#     run seed, so runs differ but a seed always deals the same.
#
# Seeds
#   Each attempt at a round gets its own seed, derived from the run seed. A
#   retry therefore gets a fresh ★ layout and fresh computer play, while the
#   same run seed always sets up the same sequence of boards. The reward
#   offers are rolled from the run seed too.

const PLAYER := 1
const COMPUTER := 2
const STARTING_HEARTS := 3

# Outcomes returned by `record_result`.
const ROUND_WON := "round_won"
const ROUND_LOST := "round_lost"
const ROUND_DRAWN := "round_drawn"
const RUN_WON := "run_won"
const RUN_LOST := "run_lost"

# The shape every run starts with.
const STARTING_SHAPES := {GameLogic.KIND_LINE: 0}

# Shapes a reward can hand you. Side squares are left out: on the run's
# boards "any 3 edge cells" is close to free.
const SHAPE_REWARDS := [
	GameLogic.KIND_CORNERS, GameLogic.KIND_SQUARE, GameLogic.KIND_DIAMOND,
	GameLogic.KIND_L, GameLogic.KIND_T, GameLogic.KIND_X, GameLogic.KIND_RING,
]

# Relics: rules that bend your way for the rest of the run. Main.gd applies
# them; see `has_relic` call sites there. Each can be held once.
const RELICS := {
	"quiver": {"name": "Quiver", "text": "+1 arrow use every round."},
	"head_start": {"name": "Head Start", "text": "Start every round with 1 point already banked."},
	"momentum": {"name": "Momentum", "text": "When one of your arrow presses scores, you get that arrow back."},
	"wraparound": {"name": "Wraparound", "text": "When the board shifts, your pieces wrap to the far edge instead of falling off."},
	"star_seeker": {"name": "Star Seeker", "text": "★ cells give you 2 arrow uses instead of 1."},
	"first_strike": {"name": "First Strike", "text": "Place two marks on your first turn of every round."},
	"lucky_charm": {"name": "Lucky Charm", "text": "The next round you lose costs no heart. Used up when it saves you."},
}

# Items: one-shot moves, used on your turn from the item bar. Using one
# doesn't end your turn. "target" items need you to pick one of the
# computer's marks after pressing them. "weight" is how often each turns up
# in an offer, relative to the others.
const ITEMS := {
	"eraser": {"name": "Eraser", "text": "Remove one of the computer's marks.", "target": true, "weight": 3},
	"double_move": {"name": "Double Move", "text": "Place two marks this turn.", "target": false, "weight": 3},
	"rotate": {"name": "Rotate", "text": "Turn the whole board a quarter turn clockwise.", "target": false, "weight": 2},
	"convert": {"name": "Convert", "text": "Turn one of the computer's marks into yours.", "target": true, "weight": 1},
}

# How many rewards are offered after each round won.
const OFFER_COUNT := 3

# Rivals: a twist on how the computer plays. Rounds with "rival": "random"
# each get a different one, drawn per run. Main.gd carries them out.
const RIVALS := {
	"mirror": {"name": "The Mirror", "text": "Answers each mark you place with one on the opposite cell, when it's free."},
	"shifter": {"name": "The Shifter", "text": "Carries 8 arrows and is quick to use them."},
	"hoarder": {"name": "The Hoarder", "text": "Starts the round with 2 marks already on the board."},
	"thief": {"name": "The Thief", "text": "Once a round, steals one of your marks instead of placing."},
	"twins": {"name": "The Twins", "text": "Place two marks a turn, but their shapes pay half."},
}
const SHIFTER_ARROWS := 8
const SHIFTER_SHIFT_COST := 1.5
const HOARDER_MARKS := 2

# Boss rules: a rule that changes the whole round. A round with
# "boss_rule": "random" gets one, drawn per run.
const BOSS_RULES := {
	"quake": {"name": "Quake", "text": "Every 3 turns the board lurches one cell. The next direction is shown ahead of time."},
	"gravity": {"name": "Gravity", "text": "Marks fall straight down from where they're placed until they land on something."},
	"fog": {"name": "Fog", "text": "You can't see the computer's marks unless they're next to one of yours."},
}
const QUAKE_EVERY := 3

# Curses: the price of a cursed bargain. Each sticks for the rest of the run.
const CURSES := {
	"crooked": {"name": "Crooked Lines", "text": "Your diagonal lines don't score."},
	"rival_edge": {"name": "Rival's Edge", "text": "The computer starts every round with 1 point."},
	"short_quiver": {"name": "Short Quiver", "text": "1 fewer arrow use every round."},
	"brittle": {"name": "Brittle Heart", "text": "Your maximum hearts drop by 1 (it never takes your last one)."},
}
# Bargains turn up from this many rounds won on.
const BARGAIN_FROM_ROUND := 2

# Characters in a round's "map". "." is plain ground.
const MAP_LEGEND := {
	".": "",
	" ": GameLogic.TILE_VOID,
	"#": GameLogic.TILE_WALL,
	"o": GameLogic.TILE_PIT,
	"~": GameLogic.TILE_ICE,
	"$": GameLogic.TILE_GOLD,
	"!": GameLogic.TILE_TRAP,
	"+": GameLogic.TILE_BOLT,
}

# The ladder, easiest first. Each round:
#   name                  — shown in the run bar and result screens
#   cols, rows, k         — board size and how many in a row make a line
#   shapes                — the computer's scoring shapes this round, as kind
#                           -> points (GameLogic.KIND_*). The points also set
#                           what that shape is worth to you on this board if
#                           you have it; shapes not listed are worth their
#                           GameLogic.DEFAULT_POINTS to you.
#   target                — points needed to take the round
#   ai                    — AIPlayer.EASY / MEDIUM / HARD
#   player_arrows         — your arrow uses for the round
#   enemy_arrows          — the computer's arrow uses
#   bonus                 — where ★ cells go: "off", "corners" or "random"
#   map                   — (optional) fixed terrain, one string per row, one
#                           character per cell (see MAP_LEGEND); a space is a
#                           gap, which is how odd-shaped boards are made
#   terrain               — (optional) random terrain: tile kind -> how many,
#                           scattered over plain cells, fresh each attempt
#   rival                 — (optional) a RIVALS id, or "random" for one drawn
#                           per run (no two rounds share one)
#   boss_rule             — (optional) a BOSS_RULES id, or "random"
#
# Tuned against AI-vs-AI play, with a Medium AI standing in for a reasonable
# player as X. Moving first is a big edge on these boards, so later rounds
# lean on the Hard AI and on fewer arrows for you rather than on letting the
# computer start (which made rounds near-unwinnable).
#
# You start with lines only and pick up shapes, relics and items as you go,
# so the boss is the steepest step: it scores two of the reward shapes as
# well, on a board scattered with walls, traps and a bolt. In simulation
# (relics and items not modelled) a reasonable player with a good build
# (lines, L, T, 2x2 square) takes the boss a bit under half the time and a
# strong one about three times in four; a poor build does far worse. Rounds
# 1-2 are deliberately gentle while the build gets going.
#
# The terrain ramps up too: plain, then gold, ice with a pit, a board with a
# hole in the middle, and walls, traps and a bolt for the boss.
const ROUNDS := [
	{
		"name": "Warm-up",
		"cols": 3, "rows": 3, "k": 3,
		"shapes": {"line": 3, "corners": 2},
		"target": 3,
		"ai": AIPlayer.EASY,
		"player_arrows": 3, "enemy_arrows": 1,
		"bonus": "corners",
	},
	{
		"name": "Open Ground",
		"cols": 4, "rows": 4, "k": 3,
		"shapes": {"line": 3, "square": 2},
		"target": 6,
		"ai": AIPlayer.MEDIUM,
		"player_arrows": 3, "enemy_arrows": 2,
		"bonus": "random",
		"terrain": {"gold": 2},
		"rival": "random",
	},
	{
		"name": "Ice Rink",
		"cols": 4, "rows": 4, "k": 3,
		"shapes": {"line": 3, "square": 2, "diamond": 2},
		"target": 8,
		"ai": AIPlayer.HARD,
		"player_arrows": 3, "enemy_arrows": 3,
		"bonus": "random",
		"terrain": {"ice": 3, "pit": 1},
		"rival": "random",
	},
	{
		"name": "The Donut",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {"line": 4, "square": 2, "diamond": 2, "corners": 3},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 3, "enemy_arrows": 3,
		"bonus": "random",
		# A hole in the middle: no line or shape runs through it, and pieces
		# slid into it are lost.
		"map": [
			".....",
			".....",
			".. ..",
			".....",
			".....",
		],
		"terrain": {"gold": 2},
		"rival": "random",
	},
	{
		"name": "Boss: The Grandmaster",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {
			"line": 4, "square": 2, "diamond": 2, "corners": 3,
			"t_shape": 2, "x_cross": 3,
		},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 1, "enemy_arrows": 3,
		"bonus": "off",
		"terrain": {"wall": 2, "trap": 2, "bolt": 1},
		"boss_rule": "random",
	},
]

var run_seed: int = 0
var hearts: int = STARTING_HEARTS
# Index into ROUNDS of the round being played. Equal to ROUNDS.size() once
# the run is won.
var round_index: int = 0
# How many times the current round has been replayed (after losses or draws).
var attempt: int = 0
# What the last `record_result` returned, or "" before any round is played.
var last_outcome: String = ""
# Index into ROUNDS of the round that last outcome was for. A win moves
# `round_index` on, so this is how the result screen names the round just
# played. -1 before any round is played.
var last_round_index: int = -1
# True when the last loss was absorbed by the Lucky Charm instead of a heart.
var heart_saved: bool = false
var max_hearts: int = STARTING_HEARTS

# Your build. `shapes` maps each shape you score to the bonus points it has
# picked up from upgrades. `relics` lists relic ids. `items` maps item ids to
# how many you hold.
var shapes: Dictionary = STARTING_SHAPES.duplicate()
var relics: Array = []
var items: Dictionary = {}
var curses: Array = []
# Which rival and boss rule each round has this run: round index -> id.
var rivals: Dictionary = {}
var boss_rules: Dictionary = {}
# The rewards on offer after the last round won, until one is taken or
# skipped. Each is a Dictionary; see `make_offers`.
var offers: Array = []

func _init(seed_value: int = 0) -> void:
	run_seed = seed_value
	_deal_twists()

# Deal each round its rival and boss rule from the run seed. Random rivals
# are drawn without repeats; a round naming one keeps it.
func _deal_twists() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:twists" % run_seed)
	var rival_pool: Array = RIVALS.keys()
	var rule_pool: Array = BOSS_RULES.keys()
	for i in range(ROUNDS.size()):
		var spec: Dictionary = ROUNDS[i]
		var rival := String(spec.get("rival", ""))
		if rival == "random" and not rival_pool.is_empty():
			rivals[i] = rival_pool.pop_at(rng.randi_range(0, rival_pool.size() - 1))
		elif RIVALS.has(rival):
			rivals[i] = rival
			rival_pool.erase(rival)
		var rule := String(spec.get("boss_rule", ""))
		if rule == "random" and not rule_pool.is_empty():
			boss_rules[i] = rule_pool[rng.randi_range(0, rule_pool.size() - 1)]
		elif BOSS_RULES.has(rule):
			boss_rules[i] = rule

# The rival (RIVALS id) and boss rule (BOSS_RULES id) of round `spec` this
# run, or "" for none.
func rival_for(spec: Dictionary) -> String:
	return String(rivals.get(_index_of(spec), ""))

func boss_rule_for(spec: Dictionary) -> String:
	return String(boss_rules.get(_index_of(spec), ""))

# Where `spec` sits in ROUNDS, found by its (unique) name.
static func _index_of(spec: Dictionary) -> int:
	for i in range(ROUNDS.size()):
		if String(ROUNDS[i]["name"]) == String(spec.get("name", "")):
			return i
	return -1

func round_count() -> int:
	return ROUNDS.size()

# The round being played, or the last round once the run is won (so the UI
# always has something to describe).
func current_round() -> Dictionary:
	return ROUNDS[mini(round_index, ROUNDS.size() - 1)]

# The round the last outcome was for (see `last_round_index`), or the
# current round before any has been played.
func last_round() -> Dictionary:
	if last_round_index < 0:
		return current_round()
	return ROUNDS[last_round_index]

# 1-based number of the current round, for display.
func round_number() -> int:
	return mini(round_index, ROUNDS.size() - 1) + 1

func is_won() -> bool:
	return round_index >= ROUNDS.size()

func is_lost() -> bool:
	return hearts <= 0

func is_over() -> bool:
	return is_won() or is_lost()

# Seed for the current attempt at the current round. Board setup and the
# computer's play are both rolled from (values derived from) this.
func round_seed() -> int:
	return hash("%d:%d:%d" % [run_seed, round_index, attempt])

# Apply a finished round. `winner` is PLAYER, COMPUTER, or -1 for a draw.
# Returns one of the outcome constants above, also kept in `last_outcome`.
func record_result(winner: int) -> String:
	if is_over():
		return last_outcome
	last_round_index = round_index
	heart_saved = false
	if winner == PLAYER:
		round_index += 1
		attempt = 0
		last_outcome = RUN_WON if is_won() else ROUND_WON
		if last_outcome == ROUND_WON:
			make_offers()
	elif winner == COMPUTER:
		attempt += 1
		if has_relic("lucky_charm"):
			relics.erase("lucky_charm")
			heart_saved = true
		else:
			hearts -= 1
		last_outcome = RUN_LOST if is_lost() else ROUND_LOST
	else:
		attempt += 1
		last_outcome = ROUND_DRAWN
	return last_outcome

# "4x4 board, 3 in a row, first to 6 points.
# Computer (Medium) scores: In a row 3, 2x2 square 2. Arrows: you 3, computer 2.
# Terrain: 2 gold."
# Your arrow count includes the Quiver when you have it. The terrain line is
# left out for a plain board.
func describe(spec: Dictionary) -> String:
	var text := "%dx%d board, %d in a row, first to %d points.\nComputer (%s) scores: %s.\nArrows: you %d, computer %d." % [
		int(spec["cols"]), int(spec["rows"]), int(spec["k"]), int(spec["target"]),
		AIPlayer.NAMES.get(int(spec["ai"]), "?"),
		_shape_list(computer_shape_config(spec)),
		player_arrows(spec), enemy_arrows(spec),
	]
	var terrain := terrain_summary(spec)
	if terrain != "":
		text += "\nTerrain: %s." % terrain
	var rival := rival_for(spec)
	if rival != "":
		text += "\nRival: %s. %s" % [RIVALS[rival]["name"], RIVALS[rival]["text"]]
	var rule := boss_rule_for(spec)
	if rule != "":
		text += "\nBoss rule: %s. %s" % [BOSS_RULES[rule]["name"], BOSS_RULES[rule]["text"]]
	return text

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------

# The terrain for the current attempt at round `spec`, as a tiles Array for
# GameLogic (one entry per cell, "" for plain): the round's fixed "map" if it
# has one, then its random "terrain" scattered over the plain cells that
# are left. Rolled from the round seed, so a seed always lays out the same
# board, while a replay gets a fresh scatter. Empty for a round with no
# terrain at all.
func round_tiles(spec: Dictionary) -> Array:
	var cols := int(spec["cols"])
	var rows := int(spec["rows"])
	var map: Array = spec.get("map", [])
	var scatter: Dictionary = spec.get("terrain", {})
	if map.is_empty() and scatter.is_empty():
		return []
	var tiles: Array = []
	tiles.resize(cols * rows)
	tiles.fill("")
	for r in range(mini(rows, map.size())):
		var line := String(map[r])
		for c in range(mini(cols, line.length())):
			tiles[r * cols + c] = String(MAP_LEGEND.get(line[c], ""))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:tiles" % round_seed())
	var plain: Array = []
	for i in range(tiles.size()):
		if tiles[i] == "":
			plain.append(i)
	for kind in scatter:
		for n in range(int(scatter[kind])):
			if plain.is_empty():
				break
			tiles[int(plain.pop_at(rng.randi_range(0, plain.size() - 1)))] = String(kind)
	return tiles

# "4 gaps, 1 pit, 2 gold": what terrain round `spec` has, counting its map
# and its random scatter. "" for a plain board.
static func terrain_summary(spec: Dictionary) -> String:
	var counts: Dictionary = {}
	for line in spec.get("map", []):
		for ch in String(line):
			var kind := String(MAP_LEGEND.get(ch, ""))
			if kind != "":
				counts[kind] = int(counts.get(kind, 0)) + 1
	var scatter: Dictionary = spec.get("terrain", {})
	for kind in scatter:
		counts[kind] = int(counts.get(kind, 0)) + int(scatter[kind])
	var parts: Array = []
	for kind in counts:
		var label := String(GameLogic.TILE_NAMES.get(kind, kind)).to_lower()
		var n := int(counts[kind])
		# "1 wall", "2 walls"; gold and ice don't take an s.
		if n != 1 and kind not in [GameLogic.TILE_GOLD, GameLogic.TILE_ICE]:
			label += "s"
		parts.append("%d %s" % [n, label])
	return ", ".join(parts)

# ---------------------------------------------------------------------------
# Your build
# ---------------------------------------------------------------------------

func has_relic(id: String) -> bool:
	return relics.has(id)

func item_count(id: String) -> int:
	return int(items.get(id, 0))

# Spend one of an item. Returns false (and spends nothing) when you have none.
func use_item(id: String) -> bool:
	var n := item_count(id)
	if n <= 0:
		return false
	if n == 1:
		items.erase(id)
	else:
		items[id] = n - 1
	return true

# What `kind` is worth on the board `spec` describes, before upgrades: the
# round's own value for it if the round lists it, otherwise the default.
static func base_points(spec: Dictionary, kind: String) -> int:
	var spec_shapes: Dictionary = spec.get("shapes", {})
	return int(spec_shapes.get(kind, GameLogic.DEFAULT_POINTS.get(kind, 1)))

# The shapes you score in round `spec`, as a GameLogic.build_patterns config.
func player_shape_config(spec: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	for kind in shapes:
		config[kind] = {"enabled": true, "points": base_points(spec, kind) + int(shapes[kind])}
	return config

# The computer's shapes in round `spec`, as a GameLogic.build_patterns config.
static func enemy_shape_config(spec: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	var spec_shapes: Dictionary = spec.get("shapes", {})
	for kind in spec_shapes:
		config[kind] = {"enabled": true, "points": int(spec_shapes[kind])}
	return config

# The computer's shapes as they play this run: the round's, at half pay
# (rounded up) against the Twins.
func computer_shape_config(spec: Dictionary) -> Dictionary:
	var config := enemy_shape_config(spec)
	if rival_for(spec) == "twins":
		for kind in config:
			config[kind]["points"] = maxi(1, (int(config[kind]["points"]) + 1) / 2)
	return config

# Your arrow uses in round `spec`: +1 for the Quiver, -1 for Short Quiver.
func player_arrows(spec: Dictionary) -> int:
	var n := int(spec["player_arrows"]) + (1 if has_relic("quiver") else 0)
	if has_curse("short_quiver"):
		n -= 1
	return maxi(0, n)

# The computer's arrow uses in round `spec`; the Shifter carries plenty.
func enemy_arrows(spec: Dictionary) -> int:
	var n := int(spec["enemy_arrows"])
	if rival_for(spec) == "shifter":
		n = maxi(n, SHIFTER_ARROWS)
	return n

func has_curse(id: String) -> bool:
	return curses.has(id)

# "In a row 3, L shape 2", for a build_patterns config.
static func _shape_list(config: Dictionary) -> String:
	var parts: Array = []
	for kind in config:
		parts.append("%s %d" % [GameLogic.KIND_NAMES.get(kind, kind), int(config[kind]["points"])])
	return ", ".join(parts)

# The shapes you score this round, as text, for the run bar.
func player_shapes_text(spec: Dictionary) -> String:
	return _shape_list(player_shape_config(spec))

func enemy_shapes_text(spec: Dictionary) -> String:
	return _shape_list(computer_shape_config(spec))

# ---------------------------------------------------------------------------
# Rewards
# ---------------------------------------------------------------------------
#
# A reward is a Dictionary with a "type":
#   {"type": "shape", "kind": k}   — start scoring shape k
#   {"type": "upgrade", "kind": k} — +1 point on shape k, which you have
#   {"type": "relic", "id": id}    — gain relic id (see RELICS)
#   {"type": "item", "id": id}     — one more of item id (see ITEMS)
#   {"type": "heart"}              — get a lost heart back
#   {"type": "bargain", "rewards": [r, r], "curse": id}
#                                  — both rewards, and curse id (see CURSES)

# Roll this round's offers into `offers`: up to OFFER_COUNT different
# rewards, one from each slot:
#   1. a shape you don't have yet (sometimes an upgrade instead, and always
#      once you have them all)
#   2. a relic you don't have yet (an upgrade once you have them all)
#   3. an item, or a heart back if you're missing one (half the time), or
#      from BARGAIN_FROM_ROUND rounds won on, sometimes a cursed bargain
# Rolled from the run seed and the round, so a seed always offers the same.
func make_offers() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:reward:%d" % [run_seed, round_index])
	offers = []

	var new_shapes: Array = []
	for kind in SHAPE_REWARDS:
		if not shapes.has(kind):
			new_shapes.append(kind)
	if not new_shapes.is_empty() and (shapes.size() < 2 or rng.randf() < 0.75):
		offers.append({"type": "shape", "kind": new_shapes[rng.randi_range(0, new_shapes.size() - 1)]})
	else:
		_offer_upgrade(rng)

	var new_relics: Array = []
	for id in RELICS:
		if not relics.has(id):
			new_relics.append(id)
	if not new_relics.is_empty():
		offers.append({"type": "relic", "id": new_relics[rng.randi_range(0, new_relics.size() - 1)]})
	else:
		_offer_upgrade(rng)

	var open_curses: Array = []
	for id in CURSES:
		if not curses.has(id) and not (id == "brittle" and max_hearts <= 1):
			open_curses.append(id)
	if hearts < max_hearts and rng.randf() < 0.5:
		offers.append({"type": "heart"})
	elif round_index >= BARGAIN_FROM_ROUND and not open_curses.is_empty() and rng.randf() < 0.5:
		offers.append({
			"type": "bargain",
			"rewards": [_bargain_shape(rng), _bargain_relic(rng)],
			"curse": open_curses[rng.randi_range(0, open_curses.size() - 1)],
		})
	else:
		offers.append({"type": "item", "id": _pick_item(rng)})
	return offers

# A bargain's shape half: a new shape that isn't already on offer, or an
# upgrade that isn't.
func _bargain_shape(rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = []
	for kind in SHAPE_REWARDS:
		var reward := {"type": "shape", "kind": kind}
		if not shapes.has(kind) and not offers.has(reward):
			choices.append(reward)
	if choices.is_empty():
		for kind in shapes:
			var reward := {"type": "upgrade", "kind": kind}
			if not offers.has(reward):
				choices.append(reward)
	if choices.is_empty():
		return {"type": "upgrade", "kind": GameLogic.KIND_LINE}
	return choices[rng.randi_range(0, choices.size() - 1)]

# A bargain's other half: a relic that isn't already on offer, or an item.
func _bargain_relic(rng: RandomNumberGenerator) -> Dictionary:
	var choices: Array = []
	for id in RELICS:
		var reward := {"type": "relic", "id": id}
		if not relics.has(id) and not offers.has(reward):
			choices.append(reward)
	if choices.is_empty():
		return {"type": "item", "id": _pick_item(rng)}
	return choices[rng.randi_range(0, choices.size() - 1)]

# Add an upgrade for one of your shapes to the offers, unless every shape
# you have is already on offer for an upgrade.
func _offer_upgrade(rng: RandomNumberGenerator) -> void:
	var candidates: Array = []
	for kind in shapes:
		if not offers.has({"type": "upgrade", "kind": kind}):
			candidates.append(kind)
	if not candidates.is_empty():
		offers.append({"type": "upgrade", "kind": candidates[rng.randi_range(0, candidates.size() - 1)]})

func _pick_item(rng: RandomNumberGenerator) -> String:
	var total := 0
	for id in ITEMS:
		total += int(ITEMS[id]["weight"])
	var roll := rng.randi_range(1, total)
	for id in ITEMS:
		roll -= int(ITEMS[id]["weight"])
		if roll <= 0:
			return id
	return ITEMS.keys()[0]

# Take offer number `index` and clear the offers. Returns false if there's
# no such offer.
func take_offer(index: int) -> bool:
	if index < 0 or index >= offers.size():
		return false
	apply_reward(offers[index])
	offers = []
	return true

# Turn down every offer.
func skip_offers() -> void:
	offers = []

func apply_reward(reward: Dictionary) -> void:
	match String(reward.get("type", "")):
		"shape":
			var kind := String(reward["kind"])
			if not shapes.has(kind):
				shapes[kind] = 0
		"upgrade":
			var kind := String(reward["kind"])
			if shapes.has(kind):
				shapes[kind] = int(shapes[kind]) + 1
		"relic":
			var id := String(reward["id"])
			if not relics.has(id):
				relics.append(id)
		"item":
			var id := String(reward["id"])
			items[id] = item_count(id) + 1
		"heart":
			hearts = mini(hearts + 1, max_hearts)
		"bargain":
			for part in reward.get("rewards", []):
				apply_reward(part)
			add_curse(String(reward.get("curse", "")))

# Take on curse `id` for the rest of the run. Brittle Heart costs a maximum
# heart on the spot, but never your last one.
func add_curse(id: String) -> void:
	if not CURSES.has(id) or curses.has(id):
		return
	curses.append(id)
	if id == "brittle":
		max_hearts = maxi(1, max_hearts - 1)
		hearts = mini(hearts, max_hearts)

# A reward's headline, e.g. "New shape: L shape" or "Relic: Momentum".
static func reward_title(reward: Dictionary) -> String:
	match String(reward.get("type", "")):
		"shape":
			return "New shape: %s" % GameLogic.KIND_NAMES.get(reward["kind"], reward["kind"])
		"upgrade":
			return "Upgrade: %s +1" % GameLogic.KIND_NAMES.get(reward["kind"], reward["kind"])
		"relic":
			return "Relic: %s" % RELICS[reward["id"]]["name"]
		"item":
			return "Item: %s" % ITEMS[reward["id"]]["name"]
		"heart":
			return "Mend"
		"bargain":
			return "Cursed bargain"
	return "?"

# What a reward does, in a sentence. Shape rewards quote what the shape is
# worth on the board `spec` describes (the next round's).
func reward_text(reward: Dictionary, spec: Dictionary) -> String:
	match String(reward.get("type", "")):
		"shape":
			var kind := String(reward["kind"])
			var worth := base_points(spec, kind)
			if GameLogic.SHAPE_OFFSETS.has(kind):
				return "Score it from now on: %d points next round, once per round." % worth
			return "Score it from now on: %d points each next round." % worth
		"upgrade":
			var kind := String(reward["kind"])
			return "Your %s pays 1 more point for the rest of the run." % GameLogic.KIND_NAMES.get(kind, kind)
		"relic":
			return String(RELICS[reward["id"]]["text"])
		"item":
			var held := item_count(String(reward["id"]))
			var text := String(ITEMS[reward["id"]]["text"])
			return text if held == 0 else "%s You have %d already." % [text, held]
		"heart":
			return "Get back one heart (♥ %d/%d now)." % [hearts, max_hearts]
		"bargain":
			var parts: Array = []
			for part in reward.get("rewards", []):
				parts.append(reward_title(part))
			var curse: Dictionary = CURSES.get(String(reward.get("curse", "")), {"name": "?", "text": ""})
			return "Take both %s.\nCurse: %s. %s" % [" and ".join(parts), curse["name"], curse["text"]]
	return ""

# Turn what the player typed in the seed box into a seed. Blank (or 0) means
# "pick one for me" and returns 0. Digits are used as the number they spell; any
# other text is hashed, so a word works as a seed too.
static func parse_seed(text: String) -> int:
	var t := text.strip_edges()
	if t == "":
		return 0
	if t.is_valid_int():
		return absi(t.to_int())
	return absi(hash(t))

# A fresh six-digit seed: short enough to read out to a friend.
static func random_seed(generator: RandomNumberGenerator) -> int:
	return generator.randi_range(100000, 999999)
