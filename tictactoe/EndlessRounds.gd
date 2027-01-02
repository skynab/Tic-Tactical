class_name EndlessRounds
extends RefCounted

# What lies past the boss, for a run that keeps going after it's won: the road
# goes on in stretches of STRETCH fights, each the round 4 boards in some order
# and then a boss. Pure rules, all dealt from the run's seed; RunState plays
# them and lays out the road between them.
#
# The boards are RunState's own, made harder the further you get. The 4x4 ones
# are left out: a line there is worth the whole target, which a build that has
# beaten the boss makes too easily.

const STRETCH := 4
# The computer starts the first fight with one of its marks on the board, and
# each fight after with one more. This is what ends a run: a build that has
# beaten the boss keeps the computer from scoring at all, so no target is out
# of its reach, but it can't make up for ever more marks. (Tuned with
# simulate_runs.gd's --endless.)
const MORE_MARKS := 1
# Your target goes up by 1 each stretch, this many times at most: a 5x5 board
# only has so many points on it. The computer's stays where it was.
const TARGET_STEPS := 5
# From the second stretch on, the computer gets another arrow and the board
# another hazard each time, up to these many.
const MORE_ARROWS := 2
const MORE_HAZARDS := 3
const HAZARDS := [GameLogic.TILE_TRAP, GameLogic.TILE_FIRE, GameLogic.TILE_WALL]

# The fights of stretch `stretch` (1 for the first past the boss), in order, as
# rounds like RunState.ROUNDS'. Each has its place in the run as its "index",
# since its name comes round again; the first's is `first`. `beaten` is the boss
# that ended the run proper, as RunState.boss.
static func rounds(run_seed: int, stretch: int, first: int, beaten: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:endless:%d" % [run_seed, stretch])
	var last := RunState.ROUNDS.size() - 1
	var specs: Array = _shuffled([RunState.ROUNDS[last - 1]] + RunState.OTHER_ROUNDS[last - 1], rng)
	var bosses: Array = [RunState.ROUNDS[last]] + RunState.OTHER_BOSSES
	specs.append(bosses[_in_turn(run_seed, "bosses", range(bosses.size()), beaten, stretch)])
	var out: Array = []
	for i in range(specs.size()):
		out.append(_harder(specs[i], stretch, first + i, rng))
	return out

# The boss rule at the end of stretch `stretch`, when `beaten` was the first.
static func boss_rule(run_seed: int, stretch: int, beaten: String) -> String:
	return _in_turn(run_seed, "rules", RunState.BOSS_RULES.keys(), beaten, stretch)

# `spec` as it's played in stretch `stretch`.
static func _harder(spec: Dictionary, stretch: int, index: int, rng: RandomNumberGenerator) -> Dictionary:
	var out: Dictionary = spec.duplicate(true)
	out["index"] = index
	out["cpu_target"] = int(spec["target"])
	out["target"] = int(spec["target"]) + mini(stretch, TARGET_STEPS)
	out["head_marks"] = MORE_MARKS * (index - RunState.ROUNDS.size() + 1)
	out["enemy_arrows"] = int(spec["enemy_arrows"]) + mini(stretch - 1, MORE_ARROWS)
	var terrain: Dictionary = out.get("terrain", {})
	for n in range(mini(stretch - 1, MORE_HAZARDS)):
		var kind: String = HAZARDS[rng.randi_range(0, HAZARDS.size() - 1)]
		terrain[kind] = int(terrain.get(kind, 0)) + 1
	out["terrain"] = terrain
	return out

# One of `choices` for each stretch, in an order that goes through them all
# before any comes round again. `used` was met already, so it's the last.
static func _in_turn(run_seed: int, what: String, choices: Array, used: Variant, stretch: int) -> Variant:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:endless_%s" % [run_seed, what])
	var order := _shuffled(choices.filter(func(choice): return choice != used), rng)
	if choices.has(used):
		order.append(used)
	return order[(stretch - 1) % order.size()]

static func _shuffled(from: Array, rng: RandomNumberGenerator) -> Array:
	var left := from.duplicate()
	var out: Array = []
	while not left.is_empty():
		out.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return out
