extends RefCounted
class_name RunState

# One roguelike run: a ladder of rounds against the computer, a pool of
# hearts, and the seed everything random in the run is rolled from.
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
# Seeds
#   Each attempt at a round gets its own seed, derived from the run seed. A
#   retry therefore gets a fresh ★ layout and fresh computer play, while the
#   same run seed always sets up the same sequence of boards.

const PLAYER := 1
const COMPUTER := 2
const STARTING_HEARTS := 3

# Outcomes returned by `record_result`.
const ROUND_WON := "round_won"
const ROUND_LOST := "round_lost"
const ROUND_DRAWN := "round_drawn"
const RUN_WON := "run_won"
const RUN_LOST := "run_lost"

# The ladder, easiest first. Each round:
#   name                  — shown in the run bar and result screens
#   cols, rows, k         — board size and how many in a row make a line
#   shapes                — scoring shape kind -> points (GameLogic.KIND_*);
#                           unlisted shapes don't score this round
#   target                — points needed to take the round
#   ai                    — AIPlayer.EASY / MEDIUM / HARD
#   player_arrows         — your arrow uses for the round
#   enemy_arrows          — the computer's arrow uses
#   bonus                 — where ★ cells go: "off", "corners" or "random"
#
# Tuned against AI-vs-AI play, with a Medium AI standing in for a reasonable
# player as X. Moving first is a big edge on these boards, so later rounds
# lean on the Hard AI and on fewer arrows for you rather than on letting the
# computer start (which made rounds near-unwinnable).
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
	},
	{
		"name": "Shape Up",
		"cols": 4, "rows": 4, "k": 3,
		"shapes": {"line": 3, "square": 2, "diamond": 2},
		"target": 8,
		"ai": AIPlayer.HARD,
		"player_arrows": 3, "enemy_arrows": 3,
		"bonus": "random",
	},
	{
		"name": "Wide Board",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {"line": 4, "square": 2, "diamond": 2, "corners": 3},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 3, "enemy_arrows": 3,
		"bonus": "random",
	},
	{
		"name": "Boss: The Grandmaster",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {"line": 4, "square": 2, "diamond": 2, "corners": 3},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 1, "enemy_arrows": 3,
		"bonus": "off",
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

func _init(seed_value: int = 0) -> void:
	run_seed = seed_value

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
	if winner == PLAYER:
		round_index += 1
		attempt = 0
		last_outcome = RUN_WON if is_won() else ROUND_WON
	elif winner == COMPUTER:
		hearts -= 1
		attempt += 1
		last_outcome = RUN_LOST if is_lost() else ROUND_LOST
	else:
		attempt += 1
		last_outcome = ROUND_DRAWN
	return last_outcome

# "4x4 board, 3 in a row, first to 6 points. Scores: In a row 3, 2x2 square 2.
# Computer: Medium."
static func describe(spec: Dictionary) -> String:
	var shapes: Array = []
	var spec_shapes: Dictionary = spec.get("shapes", {})
	for kind in spec_shapes:
		shapes.append("%s %d" % [GameLogic.KIND_NAMES.get(kind, kind), int(spec_shapes[kind])])
	return "%dx%d board, %d in a row, first to %d points.\nScores: %s.\nComputer: %s. Arrows: you %d, computer %d." % [
		int(spec["cols"]), int(spec["rows"]), int(spec["k"]), int(spec["target"]),
		", ".join(shapes),
		AIPlayer.NAMES.get(int(spec["ai"]), "?"),
		int(spec["player_arrows"]), int(spec["enemy_arrows"]),
	]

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
