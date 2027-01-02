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
#   - Lose a round and you lose hearts, then play that round again: 1 for a
#     near miss, up to 3 for a blowout (see `loss_damage`). Run out of hearts
#     and the run is over.
#   - A draw costs nothing; the round is simply replayed.
#
# The map
#   - Between each pair of fights the road forks: you pick one stop from a
#     choice layer (a shop, an event, a rest, or an elite fight). The road runs
#     in lanes: what you pick decides which rival is next, and which stops you
#     can get to after that. See `map`.
#   - Wins pay coins: a base amount plus half your winning margin, up to a cap
#     (double for an elite). Coins buy things in shops and pay for some event choices.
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
# Hearts are a pool: a loss costs 1-3 of them (see `loss_damage`).
const STARTING_HEARTS := 10
const MAX_LOSS_DAMAGE := 3
# How much each kind of healing gives back.
const MEND_HEAL := 3
const REST_HEAL := 4

# Coins: you start with some; every win pays COIN_BASE plus 1 for each 2 points
# you won by (up to COIN_MARGIN_MAX), and an elite pays double.
const COINS_START := 4
# What tier 2 takes from your starting coins. Only the Gambler has more than this.
const THIN_PURSE_LOSS := 6
const COIN_BASE := 1
const COIN_MARGIN_MAX := 2

# Outcomes returned by `record_result`.
const ROUND_WON := "round_won"
const ROUND_LOST := "round_lost"
const ROUND_DRAWN := "round_drawn"
const RUN_WON := "run_won"
const RUN_LOST := "run_lost"
# An elite is optional: it's played once, win or lose.
const ELITE_WON := "elite_won"
const ELITE_LOST := "elite_lost"
const ELITE_DRAWN := "elite_drawn"

# The shape every run starts with.
const STARTING_SHAPES := {GameLogic.KIND_LINE: 0}

# Shapes a reward can hand you. Side squares are left out: on the run's
# boards "any 3 edge cells" is close to free.
const SHAPE_REWARDS := [
	GameLogic.KIND_CORNERS, GameLogic.KIND_SQUARE, GameLogic.KIND_DIAMOND,
	GameLogic.KIND_L, GameLogic.KIND_T, GameLogic.KIND_X, GameLogic.KIND_RING,
	GameLogic.KIND_KNIGHT,
]

# Shapes worth something different in a run than GameLogic.DEFAULT_POINTS. A
# knight's move is only three marks, fits all over the bigger boards and pays
# for every separate copy, so at its usual 3 it ran away with the round.
const RUN_POINTS := {GameLogic.KIND_KNIGHT: 1}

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
	"anchor": {"name": "Anchor", "text": "The first mark you place on plain ground each round is bolted there: arrows can't move it."},
	"purse": {"name": "Deep Pockets", "text": "Every win pays 1 more coin."},
	"haggler": {"name": "Haggler", "text": "Everything in shops costs 1 coin less."},
	"bandage": {"name": "Bandage", "text": "Get 1 heart back each time you win a fight."},
	"thick_skin": {"name": "Thick Skin", "text": "Losing a fight costs 1 heart less, but always at least 1."},
	"tinkerer": {"name": "Tinkerer", "text": "Find a random item every second time you win a fight."},
	"grudge": {"name": "Grudge", "text": "Whenever the computer scores, you get an extra arrow use."},
	"whetstone": {"name": "Whetstone", "text": "Every new shape you learn from now on pays 1 more point."},
	"compass": {"name": "Compass", "text": "Your first arrow press each round doesn't end your turn."},
	"second_wind": {"name": "Second Wind", "text": "The first time the computer scores each round, place two marks on your next turn."},
	"piggy_bank": {"name": "Piggy Bank", "text": "Every win pays 1 more coin for each 5 you're holding, up to 3 more."},
	"phoenix": {"name": "Phoenix Feather", "text": "When you lose your last heart, get 3 back. Used up when it saves you."},
	"star_map": {"name": "Star Map", "text": "Every round has random ★ cells."},
	"stubborn": {"name": "Stubborn Streak", "text": "Whenever you play a round again, you get 2 more arrow uses for it."},
	"trophy": {"name": "Trophy", "text": "Beating an elite gives back 3 hearts."},
	"bedroll": {"name": "Bedroll", "text": "Rests give back 2 more hearts, and training a shape there adds 2 points."},
}
const STUBBORN_ARROWS := 2
const TROPHY_HEAL := 3
const BEDROLL_HEAL := 2
const PURSE_COINS := 1
const TINKER_EVERY := 2
const PIGGY_EVERY := 5
const PIGGY_MAX := 3
const PHOENIX_HEARTS := 3

# Items: one-shot moves, used on your turn from the item bar. Using one
# doesn't end your turn. "target" items need you to pick a mark after
# pressing them, and "aim" says whose: "theirs" (the computer's, the
# default), "mine", "swap" (one of yours, then one of theirs), or "cell"
# (any cell, then an arrow: Nudge). "weight"
# is how often each turns up in an offer, relative to the others.
const ITEMS := {
	"eraser": {"name": "Eraser", "text": "Remove one of the computer's marks.", "target": true, "weight": 3},
	"double_move": {"name": "Double Move", "text": "Place two marks this turn.", "target": false, "weight": 3},
	"rotate": {"name": "Rotate", "text": "Turn the whole board a quarter turn clockwise.", "target": false, "weight": 2},
	"convert": {"name": "Convert", "text": "Turn one of the computer's marks into yours.", "target": true, "weight": 1},
	"pin": {"name": "Pin", "text": "Bolt one of your marks on plain ground to its cell for the rest of the round: arrows can't move it.", "target": true, "aim": "mine", "weight": 2},
	"swap": {"name": "Swap", "text": "One of your marks trades places with one of the computer's.", "target": true, "aim": "swap", "weight": 2},
	"nudge": {"name": "Nudge", "text": "Pick a cell, then an arrow: only that cell's row or column slides, and it costs no arrow.", "target": true, "aim": "cell", "weight": 2},
}

# How many rewards are offered after each round won.
const OFFER_COUNT := 3

# Rivals: a twist on how the computer plays. Rounds with "rival": "random"
# each get a different one, drawn per run. Main.gd carries them out.
const RIVALS := {
	"mirror": {"name": "The Mirror", "text": "Answers each mark you place with one on the opposite cell, unless it has a clearly better move. Carries 1 more arrow."},
	"shifter": {"name": "The Shifter", "text": "Carries 4 arrows and is quick to use them."},
	"hoarder": {"name": "The Hoarder", "text": "Starts the round with a mark already on the board."},
	"thief": {"name": "The Thief", "text": "Carries no arrows, but once a round it steals one of your marks instead of placing."},
	"twins": {"name": "The Twins", "text": "Every fifth turn, the second twin drops an extra mark at random."},
	"copycat": {"name": "The Copycat", "text": "Learns the newest shape you've picked up and scores it too."},
	"banker": {"name": "The Banker", "text": "Each time it scores, it takes 2 of your coins."},
	"arsonist": {"name": "The Arsonist", "text": "Every 6 turns it sets fire to the ground under one of your marks. Move the mark off, or it burns up 4 turns later."},
	"mason": {"name": "The Mason", "text": "Each time you score, it walls up an empty square."},
	"riveter": {"name": "The Riveter", "text": "Bolts down its first 2 marks on plain ground each round, so arrows can't move them. Carries 1 fewer arrow."},
}
const SHIFTER_ARROWS := 4
const SHIFTER_SHIFT_COST := 1.5
const MIRROR_ARROWS := 1
const HOARDER_MARKS := 1
const TWINS_EVERY := 5
const BANKER_TAKE := 2
const ARSON_EVERY := 6
const RIVETS := 2
const RIVETER_ARROWS := -1

# Boss rules: a rule that changes the whole round. A round with
# "boss_rule": "random" gets one, drawn per run.
const BOSS_RULES := {
	"quake": {"name": "Quake", "text": "Every 3 turns the board lurches one cell. The next direction is shown ahead of time."},
	"gravity": {"name": "Gravity", "text": "Marks fall straight down from where they're placed until they land on something."},
	"fog": {"name": "Fog", "text": "You can't see the computer's marks unless they're next to one of yours."},
	"closing": {"name": "Closing In", "text": "Every 4 turns a wall rises on an empty cell near the edge, and the board closes in."},
	"wildfire": {"name": "Wildfire", "text": "Every 3 turns a square catches fire, sometimes under a mark. A mark left on fire for 4 turns burns up."},
	"sudden_death": {"name": "Sudden Death", "text": "No points race: the first shape completed wins the round."},
	"double_time": {"name": "Double Time", "text": "After your opening turn, both sides place two marks every turn."},
}
const QUAKE_EVERY := 3
const CLOSING_EVERY := 4
const WILDFIRE_EVERY := 3
const BRITTLE_LOSS := 3

# ---------------------------------------------------------------------------
# The map: shops, events, rests, elites
# ---------------------------------------------------------------------------

# What can turn up at each fork between fights, in order: after fight 1,
# after fight 2, and so on. Each fork shows LANES of its kinds, drawn from the
# run seed; "elite" is always kept when it's listed.
const FORKS := [
	["shop", "event", "rest"],
	["elite", "event", "shop", "rest"],
	["elite", "event", "shop", "rest"],
	["rest", "shop", "event"],
]
# The road runs in this many lanes, side by side, between the first fight and
# the boss: a stop leads to the fight in its own lane, and that one mostly just
# leads on to the lane's next stop (see _build_map for the ways across).
const LANES := 3

const NODE_NAMES := {
	"shop": "Shop",
	"event": "Event",
	"rest": "Rest",
	"elite": "Elite",
}

# Elites are a harder rematch of the fight just won. The target's only higher for you.
const ELITE_TARGET_BONUS := 2
const ELITE_ARROW_BONUS := 1
const ELITE_FIRES := 2

# Shop prices, by what's for sale.
const PRICES := {
	"shape": 6,
	"upgrade": 4,
	"relic": 8,
	"item": 3,
	"heart": 4,
	"cleanse": 6,
}

# Events: a short story and a choice. Each run draws its events from these
# without repeats; `resolve_event` carries the choices out.
const EVENTS := {
	"dealer": {
		"title": "The Dealer",
		"text": "A hooded dealer slides a relic across the table. The price is a curse.",
		"choices": ["Take the relic, and the curse with it", "Walk away"],
	},
	"dice": {
		"title": "Dice Game",
		"text": "A stranger shakes a cup of dice: stake 4 coins, double or nothing.",
		"choices": ["Stake 4 coins", "Keep your coins"],
	},
	"cache": {
		"title": "Forgotten Cache",
		"text": "Under a loose floorboard: a purse of coins, and an odd little device.",
		"choices": ["Take the coins (+6)", "Take the device (an item)"],
	},
	"shrine": {
		"title": "Blood Shrine",
		"text": "An altar hums. Bleed on it, and every shape you know grows sharper.",
		"choices": ["Give 3 hearts: +1 point on every shape", "Leave it be"],
	},
	"idol": {
		"title": "Golden Idol",
		"text": "A golden idol, heavy with coins. It feels like it's watching you.",
		"choices": ["Take it: +12 coins and a curse", "Leave it"],
	},
	"smith": {
		"title": "The Smith",
		"text": "Sparks fly from a roadside forge. \"I can put an edge on that,\" says the smith, nodding at your lines.",
		"choices": ["Pay 3 coins: In a row +1 point", "Pay 7 coins: +1 point on every shape", "Move along"],
	},
	"fountain": {
		"title": "Wishing Fountain",
		"text": "Clear water over a bed of old coins. Travelers say it takes away what ails you.",
		"choices": ["Throw in all your coins (3 or more): heal fully", "Throw in 3 coins: lift a curse", "Take a sip and go: +1 heart"],
	},
	"pawnbroker": {
		"title": "The Pawnbroker",
		"text": "\"Everything has a price,\" the pawnbroker says, eyeing your pack.",
		"choices": ["Sell your newest relic: +10 coins", "Sell an item: +4 coins", "Keep your things"],
	},
	"shapeshifter": {
		"title": "The Shapeshifter",
		"text": "It has your face, and then it doesn't. It offers to teach you a new trick, if you forget an old one.",
		"choices": ["Trade your newest shape for a different one, +2 points", "Decline"],
	},
	"wanderer": {
		"title": "Lost Wanderer",
		"text": "A wanderer with an empty pack asks for help. They have nothing to give but what they know.",
		"choices": ["Give an item: learn a new shape", "Wish them well"],
	},
	"trial": {
		"title": "The Trial",
		"text": "A stone door, and a warning carved over it: the worthy leave richer, the rest just leave.",
		"choices": ["Go in: a relic, or lose 2 hearts (even odds)", "Walk on"],
	},
	"herbalist": {
		"title": "The Herbalist",
		"text": "Jars from floor to ceiling, and a smell of mint. \"Something for the road?\"",
		"choices": ["Pay 5 coins: +2 maximum hearts", "Pay 2 coins: 2 hearts back", "Just looking"],
	},
	"collector": {
		"title": "The Collector",
		"text": "Glass cases line the walls, all of them full of gadgets. Two stand empty.",
		"choices": ["Give 2 items: get a relic", "Keep your things"],
	},
	"library": {
		"title": "The Old Library",
		"text": "Dust, silence, and a whole shelf on the geometry of noughts and crosses.",
		"choices": ["Read all night (lose 2 hearts): learn a new shape", "Skim a page: +1 point on your newest shape"],
	},
}

# Curses: the price of a cursed bargain. Each sticks for the rest of the run.
const CURSES := {
	"crooked": {"name": "Crooked Lines", "text": "Your diagonal lines don't score."},
	"rival_edge": {"name": "Rival's Edge", "text": "The computer starts every round with 1 point."},
	"short_quiver": {"name": "Short Quiver", "text": "1 fewer arrow use every round."},
	"brittle": {"name": "Brittle Heart", "text": "Your maximum hearts drop by 3 (it never takes your last one)."},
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
	"^": GameLogic.TILE_FIRE,
}

# ---------------------------------------------------------------------------
# Characters and difficulty tiers (see Profile for what unlocks them)
# ---------------------------------------------------------------------------

# Starting loadouts. Optional keys: "shapes" (extra shapes you start
# scoring), "relics", "items" (id -> how many), "coins" (starting coins),
# "max_hearts", "random_relics" (how many to start with, dealt from the seed),
# "random_curse" (true to start with one), "perks":
#   extra_arrow  — 1 more arrow use every round
#   random_stars — every round has random ★ cells (Main.gd)
#   coin_bonus   — wins pay COIN_BONUS more
const CHARACTERS := {
	"novice": {
		"name": "The Novice",
		"text": "The standard start: lines only, 10 hearts, 4 coins.",
	},
	"architect": {
		"name": "The Architect",
		"text": "Starts scoring Diamond and 2x2 square as well as lines, but with 8 hearts.",
		"shapes": ["diamond", "square"],
		"max_hearts": 8,
	},
	"gambler": {
		"name": "The Gambler",
		"text": "Starts with 12 coins, finds ★ cells every round and +1 coin a win, but has 8 hearts.",
		"coins": 12,
		"max_hearts": 8,
		"perks": ["random_stars", "coin_bonus"],
	},
	"archer": {
		"name": "The Archer",
		"text": "Carries 1 more arrow every round and starts with the Momentum relic, but has 8 hearts.",
		"relics": ["momentum"],
		"max_hearts": 8,
		"perks": ["extra_arrow"],
	},
	"tinker": {
		"name": "The Tinker",
		"text": "Starts with the Tinkerer relic and an Eraser, but has 8 hearts.",
		"relics": ["tinkerer"],
		"items": {"eraser": 1},
		"max_hearts": 8,
	},
	"exile": {
		"name": "The Exile",
		"text": "Starts with 2 random relics, and a random curse.",
		"random_relics": 2,
		"random_curse": true,
	},
}
const COIN_BONUS := 1
# Extra points for a shape in your build on a board that shares it anyway, so
# picking it up is never wasted.
const SHARED_BONUS := 1

# Difficulty tiers. Tier N adds its rule on top of every tier below it.
const TIERS := [
	{"name": "Standard", "text": "The run as it comes."},
	{"name": "Tier 1: Sharper", "text": "Every computer after the Warm-up plays one level smarter."},
	{"name": "Tier 2: Thin Purse", "text": "You start with up to 6 fewer coins, and wins pay 1 less."},
	{"name": "Tier 3: Fragile", "text": "2 fewer maximum hearts."},
	{"name": "Tier 4: Tough Crowd", "text": "You need 1 more point than the computer to win a fight."},
	{"name": "Tier 5: Marked", "text": "You start the run with a random curse."},
]

# The ladder, easiest first. Each round:
#   name                  — shown in the run bar and result screens
#   cols, rows, k         — board size and how many in a row make a line
#   shapes                — the computer's scoring shapes this round, as kind
#                           -> points (GameLogic.KIND_*). The points also set
#                           what that shape is worth to you on this board if
#                           you have it; shapes not listed are worth their
#                           RUN_POINTS or GameLogic.DEFAULT_POINTS to you.
#   shared                — (optional) kinds from `shapes` that you score on
#                           this board too, whether or not they're in your
#                           build. Ones that are pay you SHARED_BONUS more.
#   target                — points needed to take the round
#   cpu_target            — (optional) the computer's own target, when it needs
#                           fewer than you
#   ai                    — AIPlayer.EASY / MEDIUM / HARD
#   steady_ai             — (optional) true to keep that `ai` at every tier
#   player_arrows         — your arrow uses for the round
#   enemy_arrows          — the computer's arrow uses
#   bonus                 — where ★ cells go: "off", "corners" or "random"
#   map                   — (optional) fixed terrain, one string per row, one
#                           character per cell (see MAP_LEGEND); a space is a
#                           gap, which is how odd-shaped boards are made
#   terrain               — (optional) random terrain: tile kind -> how many,
#                           scattered over plain cells, fresh each attempt
#   rival                 — (optional) a RIVALS id, or "random" for one that
#                           depends on the road (a different one in each lane)
#   boss_rule             — (optional) a BOSS_RULES id, or "random"
#   icon                  — (bosses) their portrait's name in RunIcon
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
# The 4x4 rounds play by free play's 4x4 rules: 4 in a row, 2x2 squares and
# diamonds, for both sides. Lines alone don't work there: one mark blocks a
# whole line, so in simulation a lines-only build never won round 2. The
# target is one line's worth, so completing a line takes the round. A pit cuts
# up so much of a 4x4 that half of round 3's games ended 0-0, so it has none.
#
# The computer steps up a level at a time: Easy, Easy, Medium, Hard, Hard. A
# Hard one in round 3 ended more weak players' runs than the boss did.
#
# The terrain ramps up too: plain, then gold, ice, a board with a hole in the
# middle, and walls, traps and a bolt for the boss.
const ROUNDS := [
	{
		"name": "Warm-up", "steady_ai": true,
		"cols": 3, "rows": 3, "k": 3,
		"shapes": {"line": 3, "corners": 2},
		"target": 3,
		"ai": AIPlayer.EASY,
		"player_arrows": 3, "enemy_arrows": 1,
		"bonus": "corners",
	},
	{
		"name": "Open Ground",
		"cols": 4, "rows": 4, "k": 4,
		"shapes": {"line": 4, "square": 2, "diamond": 2},
		"shared": ["square", "diamond"],
		"target": 4,
		"ai": AIPlayer.EASY,
		"player_arrows": 3, "enemy_arrows": 2,
		"bonus": "random",
		"terrain": {"gold": 2},
		"rival": "random",
	},
	{
		"name": "Ice Rink",
		"cols": 4, "rows": 4, "k": 4,
		"shapes": {"line": 4, "square": 2, "diamond": 2},
		"shared": ["square", "diamond"],
		"target": 4,
		"ai": AIPlayer.MEDIUM,
		"player_arrows": 3, "enemy_arrows": 2,
		"bonus": "random",
		"terrain": {"ice": 3},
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
		"name": "Boss: The Grandmaster", "icon": "grandmaster",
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

# Boards that can stand in for a middle round: index into ROUNDS -> rounds in the
# same shape, each about as hard as the one it replaces. Each run is dealt one
# for each from its seed: see `boards` and `round_spec`. Names must be unique.
const OTHER_ROUNDS := {
	1: [
		{
			"name": "The Workshop",
			"cols": 4, "rows": 4, "k": 4,
			"shapes": {"line": 4, "square": 2, "l_shape": 2},
			"shared": ["square", "l_shape"],
			"target": 4,
			"ai": AIPlayer.EASY,
			"player_arrows": 3, "enemy_arrows": 2,
			"bonus": "random",
			"terrain": {"bolt": 1, "gold": 1},
			"rival": "random",
		},
		{
			"name": "The Orchard",
			"cols": 4, "rows": 4, "k": 4,
			"shapes": {"line": 4, "diamond": 2, "t_shape": 2},
			"shared": ["diamond", "t_shape"],
			"target": 4,
			"ai": AIPlayer.EASY,
			"player_arrows": 3, "enemy_arrows": 2,
			"bonus": "corners",
			"terrain": {"gold": 1, "wall": 1},
			"rival": "random",
		},
	],
	2: [
		{
			"name": "Hot Coals",
			"cols": 4, "rows": 4, "k": 4,
			"shapes": {"line": 4, "square": 2, "diamond": 2},
			"shared": ["square", "diamond"],
			"target": 4,
			"ai": AIPlayer.MEDIUM,
			"player_arrows": 3, "enemy_arrows": 2,
			"bonus": "random",
			"terrain": {"fire": 3},
			"rival": "random",
		},
		{
			"name": "Tripwire",
			"cols": 4, "rows": 4, "k": 4,
			"shapes": {"line": 4, "square": 2, "t_shape": 2},
			"shared": ["square", "t_shape"],
			"target": 4,
			"ai": AIPlayer.MEDIUM,
			"player_arrows": 3, "enemy_arrows": 2,
			"bonus": "random",
			"terrain": {"trap": 2, "bolt": 1},
			"rival": "random",
		},
	],
	3: [
		# Pinched at the waist: the middle row is three squares wide.
		{
			"name": "The Hourglass",
			"cols": 5, "rows": 5, "k": 4,
			"shapes": {"line": 4, "square": 2, "diamond": 2, "corners": 3},
			"target": 9,
			"ai": AIPlayer.HARD,
			"player_arrows": 3, "enemy_arrows": 3,
			"bonus": "random",
			"map": [
				".....",
				".....",
				" ... ",
				".....",
				".....",
			],
			"terrain": {"gold": 2},
			"rival": "random",
		},
		# No corners, so nothing to hold there, and ice to slide on.
		{
			"name": "The Frozen Pond",
			"cols": 5, "rows": 5, "k": 4,
			"shapes": {"line": 4, "square": 2, "diamond": 2, "x_cross": 3},
			"target": 9,
			"ai": AIPlayer.HARD,
			"player_arrows": 3, "enemy_arrows": 3,
			"bonus": "random",
			"map": [
				" ... ",
				".....",
				".....",
				".....",
				" ... ",
			],
			"terrain": {"ice": 3, "gold": 1},
			"rival": "random",
		},
	],
}

# Bosses that can stand in for the last of ROUNDS, in the same shape. Each run
# is dealt one from its seed: see `boss` and `round_spec`.
#
# The Warden's yard is always laid out the same: a wall in the middle, which no
# line or shape can cross, and a bolt in each corner to hold what lands there.
# The Frost Queen's hall is half ice, so an arrow sends marks a long way. The
# Dragon sleeps in the middle, ringed by gold and fire. (Fires further out made it
# much the easiest boss.)
const OTHER_BOSSES := [
	{
		"name": "Boss: The Warden", "icon": "warden",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {
			"line": 4, "square": 2, "corners": 4, "l_shape": 2, "ring": 5,
		},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 2, "enemy_arrows": 4,
		"bonus": "off",
		"map": [
			"+...+",
			".....",
			"..#..",
			".....",
			"+...+",
		],
		"terrain": {"trap": 1},
		"boss_rule": "random",
	},
	{
		"name": "Boss: The Frost Queen", "icon": "frost_queen",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {
			"line": 4, "diamond": 2, "corners": 3, "x_cross": 3, "l_shape": 2,
		},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 2, "enemy_arrows": 4,
		"bonus": "off",
		"map": [
			"~...~",
			".~.~.",
			"..~..",
			".~.~.",
			"~...~",
		],
		"terrain": {"wall": 1},
		"boss_rule": "random",
	},
	{
		"name": "Boss: The Dragon", "icon": "dragon",
		"cols": 5, "rows": 5, "k": 4,
		"shapes": {
			"line": 4, "square": 2, "diamond": 2, "corners": 3, "t_shape": 2, "ring": 4,
		},
		"target": 9,
		"ai": AIPlayer.HARD,
		"player_arrows": 1, "enemy_arrows": 4,
		"bonus": "off",
		"map": [
			".....",
			".^$^.",
			".$.$.",
			".^$^.",
			".....",
		],
		"terrain": {},
		"boss_rule": "random",
	},
]

var run_seed: int = 0
# Which boss waits at the end: 0 for the one in ROUNDS, or 1 + an index into
# OTHER_BOSSES.
var boss: int = 0
# The same for the rounds before it: round index -> 0 for the one in ROUNDS, or
# 1 + an index into its OTHER_ROUNDS.
var boards: Dictionary = {}
var hearts: int = STARTING_HEARTS
# Index into ROUNDS of the round being played. Equal to ROUNDS.size() once
# the run is won, and past it if you keep going (see `endless`).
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
# The same for a loss that used up the Phoenix Feather.
var revived: bool = false
# Fights won since the Tinkerer last found an item.
var tinkering: int = 0
var max_hearts: int = STARTING_HEARTS

# Your build. `shapes` maps each shape you score to the bonus points it has
# picked up from upgrades. `relics` lists relic ids. `items` maps item ids to
# how many you hold.
var shapes: Dictionary = STARTING_SHAPES.duplicate()
var relics: Array = []
var items: Dictionary = {}
var curses: Array = []
# Which rival and boss rule each round has this run: round index -> id. A
# random rival is only here once you've picked the lane that leads to it.
var rivals: Dictionary = {}
var boss_rules: Dictionary = {}

var coins: int = COINS_START

# Who you're playing, at what tier, with what locked away (see _init).
var character: String = "novice"
var tier: int = 0
var locked: Array = []
var daily_key: String = ""
# Stats the profile's milestones read: new shapes taken (rewards, shops,
# events; not the ones you start with), elites beaten, and the most coins
# held at once.
var shapes_taken: int = 0
var elites_beaten: int = 0
var max_coins: int = COINS_START
# What the last win paid, for the reward screen.
var last_coins: int = 0
# What your relics gave you for it, in words.
var last_perks: Array = []
# How many rewards the current offers let you take (2 after an elite).
var picks_left: int = 0
# What the last fight was won or lost by.
var last_margin: int = 0

# True once you've kept going after beating the boss. The run stays won, with
# the score it was won with, and goes on until your hearts run out.
var endless: bool = false
# The rounds past the boss laid out so far (see EndlessRounds): the first is
# round ROUNDS.size(). Their rivals and boss rules are in `rivals` and
# `boss_rules` with the rest.
var endless_rounds: Array = []
var won_score: int = 0

# The map: one layer per step, alternating fight and fork. A fight layer is
# {"kind": "fight", "round": index into ROUNDS}, with "rivals", one per lane, if
# who you meet depends on the road; a fork is {"kind": "fork", "nodes": [node,
# ...], "picked": index or -1}, with "from", the stops each lane leads to,
# unless they're all open. A stop's index is its lane, and a node is
# {"type": "shop" | "event" | "rest" | "elite", ...}: an event node carries
# its "event" id, an elite its "spec" (a round Dictionary like ROUNDS').
var map: Array = []
# Which layer of `map` you're on.
var layer: int = 0
# True while playing an elite.
var in_elite: bool = false
# The current shop's stock, built on entering it: [{"reward", "price",
# "sold"}, ...].
var shop: Array = []
# The rewards on offer after the last round won, until one is taken or
# skipped. Each is a Dictionary; see `make_offers`.
var offers: Array = []

# `options` (all optional):
#   character — a CHARACTERS id (default "novice")
#   tier      — a TIERS index (default 0)
#   locked    — relic and shape ids that mustn't turn up (Profile.locked_ids);
#               default none, so everything's in the pools
#   daily     — the date key of a daily run, "" otherwise
# The road, rivals and boss rules come from the seed alone, whatever the
# options, so a daily seed deals everyone the same run.
func _init(seed_value: int = 0, options: Dictionary = {}) -> void:
	run_seed = seed_value
	character = String(options.get("character", "novice"))
	if not CHARACTERS.has(character):
		character = "novice"
	tier = clampi(int(options.get("tier", 0)), 0, TIERS.size() - 1)
	var given_locks: Variant = options.get("locked", [])
	locked = (given_locks as Array).duplicate() if given_locks is Array else []
	daily_key = String(options.get("daily", ""))
	_deal_twists()
	_build_map()
	_apply_loadout()

# ---- Saving ----

# Everything about a run besides its seed and options. The map, rivals and boss
# rules are kept rather than dealt again, so a run under way stays the same run
# even if a later version of the game would deal it differently.
const SAVED := [
	"hearts", "round_index", "attempt", "last_outcome", "last_round_index", "heart_saved", "max_hearts",
	"shapes", "relics", "items", "curses", "coins", "shapes_taken", "elites_beaten", "max_coins",
	"last_coins", "picks_left", "boss", "boards", "rivals", "boss_rules", "map", "layer", "in_elite", "shop", "offers", "revived",
	"tinkering", "last_margin", "endless", "endless_rounds", "won_score",
]

# The run as plain data, for `from_save`.
func to_save() -> Dictionary:
	var out := {"seed": run_seed, "options": {
		"character": character, "tier": tier, "locked": locked.duplicate(), "daily": daily_key}}
	for field in SAVED:
		var value: Variant = get(field)
		out[field] = value.duplicate(true) if value is Array or value is Dictionary else value
	return out

# The run `data` came from, or null if it isn't a whole one.
static func from_save(data: Variant) -> RunState:
	if not data is Dictionary or not data.get("seed") is int or not data.get("options") is Dictionary:
		return null
	var run := RunState.new(data["seed"], data["options"])
	for field in SAVED:
		# Runs saved before there was a second boss are up against the first.
		if field == "boss" and not data.has("boss"):
			run.boss = 0
			continue
		# Or before the other rounds had alternatives.
		if field == "boards" and not data.has("boards"):
			run.boards = {}
			continue
		# Runs saved before these were kept.
		if field in ["revived", "tinkering", "last_margin", "endless", "endless_rounds", "won_score"] and not data.has(field):
			continue
		if typeof(data.get(field)) != typeof(run.get(field)):
			return null
		run.set(field, data[field])
	return run

# The character's starting build and the tier's rules.
func _apply_loadout() -> void:
	var loadout: Dictionary = CHARACTERS[character]
	for kind in loadout.get("shapes", []):
		shapes[String(kind)] = 0
	relics = (loadout.get("relics", []) as Array).duplicate()
	items = (loadout.get("items", {}) as Dictionary).duplicate()
	coins = int(loadout.get("coins", COINS_START))
	max_hearts = int(loadout.get("max_hearts", STARTING_HEARTS))
	if tier >= 2:
		coins = maxi(0, coins - THIN_PURSE_LOSS)
	if tier >= 3:
		max_hearts -= 2
	hearts = max_hearts
	max_coins = coins
	var deal := RandomNumberGenerator.new()
	deal.seed = hash("%d:loadout" % run_seed)
	for n in range(int(loadout.get("random_relics", 0))):
		var fresh := _new_relics()
		relics.append(fresh[deal.randi_range(0, fresh.size() - 1)])
	if bool(loadout.get("random_curse", false)):
		add_curse(_random_curse(deal))
	if tier >= 5:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d:marked" % run_seed)
		add_curse(_random_curse(rng))

func has_perk(id: String) -> bool:
	return (CHARACTERS[character].get("perks", []) as Array).has(id)

# A round as this run plays it: the tier's smarter computer and higher
# target applied. Returns a copy (marked "tuned", so it's only done once).
func _tuned(spec: Dictionary) -> Dictionary:
	if bool(spec.get("tuned", false)) or tier == 0:
		return spec
	var out: Dictionary = spec.duplicate(true)
	out["tuned"] = true
	if tier >= 1 and not bool(spec.get("steady_ai", false)):
		out["ai"] = mini(AIPlayer.HARD, int(out["ai"]) + 1)
	if tier >= 4:
		out["cpu_target"] = computer_target(out)
		out["target"] = int(out["target"]) + 1
	return out

# The points the computer needs in round `spec`: the same as you, or fewer in an
# elite and on the higher tiers.
static func computer_target(spec: Dictionary) -> int:
	return int(spec.get("cpu_target", spec["target"]))

# "First to 4 points", or what each side needs when that differs.
static func target_text(spec: Dictionary) -> String:
	if computer_target(spec) == int(spec["target"]):
		return Lang.t("First to %d points", int(spec["target"]))
	return Lang.t("You need %d points, the computer only %d", [int(spec["target"]), computer_target(spec)])

# The marks the computer starts round `spec` with (past the boss), in words, or
# "" for none.
static func head_marks_text(spec: Dictionary) -> String:
	var marks := int(spec.get("head_marks", 0))
	if marks == 1:
		return Lang.t("The computer starts with a mark on the board.")
	return Lang.t("The computer starts with %d marks on the board.", marks) if marks > 1 else ""

# The relics and shapes that can turn up in this run (not locked).
func _relic_pool() -> Array:
	var out: Array = []
	for id in RELICS:
		if not locked.has(id):
			out.append(id)
	return out

func _shape_pool() -> Array:
	var out: Array = []
	for kind in SHAPE_REWARDS:
		if not locked.has(kind):
			out.append(kind)
	return out

# How far the run got: the number of the furthest round reached, counting
# a won run as having reached every round. (See `endless_wins` for past those.)
func furthest_round() -> int:
	return mini(round_index + 1, ROUNDS.size())

# The run's score, for your best and for comparing daily runs: 100 per
# round won, 50 per elite beaten, 10 per heart left, the coins in hand, and
# 500 more for winning the run. Going on past the boss doesn't change it.
func score() -> int:
	if endless:
		return won_score
	var total := 100 * round_index + 50 * elites_beaten + 10 * maxi(0, hearts) + coins
	if is_won():
		total += 500
	return total

# Deal each round its boss rule from the run seed, and its rival if it names
# one. A "random" rival depends on the lane you take: see `_build_map`.
func _deal_twists() -> void:
	boss = absi(hash("%d:boss" % run_seed)) % (1 + OTHER_BOSSES.size())
	var deal := RandomNumberGenerator.new()
	deal.seed = hash("%d:boards" % run_seed)
	for i in OTHER_ROUNDS:
		boards[i] = deal.randi_range(0, OTHER_ROUNDS[i].size())
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:twists" % run_seed)
	var rule_pool: Array = BOSS_RULES.keys()
	for i in range(ROUNDS.size()):
		var spec: Dictionary = ROUNDS[i]
		var rival := String(spec.get("rival", ""))
		if RIVALS.has(rival):
			rivals[i] = rival
		var rule := String(spec.get("boss_rule", ""))
		if rule == "random" and not rule_pool.is_empty():
			boss_rules[i] = rule_pool[rng.randi_range(0, rule_pool.size() - 1)]
		elif BOSS_RULES.has(rule):
			boss_rules[i] = rule

# The rival (RIVALS id) and boss rule (BOSS_RULES id) of round `spec` this
# run, or "" for none.
func rival_for(spec: Dictionary) -> String:
	if spec.has("rival_id"):
		return String(spec["rival_id"])
	return String(rivals.get(_index_of(spec), ""))

func boss_rule_for(spec: Dictionary) -> String:
	return String(boss_rules.get(_index_of(spec), ""))

# Round `index` of this run: ROUNDS', or whichever of OTHER_ROUNDS or
# OTHER_BOSSES this run was dealt instead, or one past the boss.
func round_spec(index: int) -> Dictionary:
	if index >= ROUNDS.size():
		return endless_rounds[index - ROUNDS.size()]
	if index == ROUNDS.size() - 1 and boss > 0 and boss <= OTHER_BOSSES.size():
		return OTHER_BOSSES[boss - 1]
	var board := int(boards.get(index, 0))
	if board > 0 and board <= OTHER_ROUNDS[index].size():
		return OTHER_ROUNDS[index][board - 1]
	return ROUNDS[index]

# The boss at the end of the road so far, by its picture's name (RunIcon).
func boss_icon() -> String:
	return String(round_spec(ROUNDS.size() + endless_rounds.size() - 1)["icon"])

# Whether round `index` is against a boss: the last, and the end of each
# stretch past it.
static func is_boss_round(index: int) -> bool:
	var past := index - (ROUNDS.size() - 1)
	return past >= 0 and past % EndlessRounds.STRETCH == 0

# Round `index` by its number and name, for display. Past the boss they're
# counted from there.
func round_title(index: int) -> String:
	var title := String(round_spec(index)["name"])
	if index >= ROUNDS.size():
		return Lang.t("Endless %d: %s", [index - ROUNDS.size() + 1, title])
	return Lang.t("Round %d: %s", [index + 1, title])

# Where `spec` comes in the ladder, found by its (unique) name. The rounds past
# the boss use the same names again, so they say where they come.
static func _index_of(spec: Dictionary) -> int:
	if spec.has("index"):
		return int(spec["index"])
	for i in range(ROUNDS.size()):
		if String(ROUNDS[i]["name"]) == String(spec.get("name", "")):
			return i
		for other in OTHER_ROUNDS.get(i, []):
			if String(other["name"]) == String(spec.get("name", "")):
				return i
	for other in OTHER_BOSSES:
		if String(other["name"]) == String(spec.get("name", "")):
			return ROUNDS.size() - 1
	return -1

func round_count() -> int:
	return ROUNDS.size()

# The round being played, or the last round once the run is won (so the UI
# always has something to describe).
func current_round() -> Dictionary:
	if in_elite:
		return _tuned(current_node().get("spec", ROUNDS[0]))
	return _tuned(round_spec(next_round()))

# The round the last outcome was for (see `last_round_index`), or the
# current round before any has been played.
func last_round() -> Dictionary:
	if last_round_index < 0:
		return current_round()
	return round_spec(last_round_index)

# The next fight on the road (not an elite), or the last once the run is won.
func next_round() -> int:
	return round_index if endless else mini(round_index, ROUNDS.size() - 1)

# 1-based number of the current round, for display. (Past the boss, use
# `round_title`.)
func round_number() -> int:
	return mini(round_index, ROUNDS.size() - 1) + 1

func is_won() -> bool:
	return round_index >= ROUNDS.size()

func is_lost() -> bool:
	return hearts <= 0

func is_over() -> bool:
	return is_lost() or (is_won() and not endless)

# ---- Past the boss ----

# Whether the run can go on past the boss: once it's won, and not a daily run,
# whose scores are for comparing.
func can_go_on() -> bool:
	return is_won() and not is_lost() and not endless and daily_key == ""

# Keep going after the boss, as you are. Beating it now pays like any fight, and
# the road forks. False if the run can't.
func go_on() -> bool:
	if not can_go_on():
		return false
	won_score = score()
	endless = true
	last_outcome = ROUND_WON
	_win_round(last_margin)
	return true

# Fights won past the boss, not counting elites.
func endless_wins() -> int:
	return maxi(0, round_index - ROUNDS.size()) if endless else 0

# Seed for the current attempt at the current round. Board setup and the
# computer's play are both rolled from (values derived from) this.
func round_seed() -> int:
	if in_elite:
		return hash("%d:%d:elite:%d" % [run_seed, round_index, layer])
	return hash("%d:%d:%d" % [run_seed, round_index, attempt])

# Apply a finished round. `winner` is PLAYER, COMPUTER, or -1 for a draw.
# Returns one of the outcome constants above, also kept in `last_outcome`.
#
# `margin` is how many points the winner won by (0 for a draw); it sets the
# coins a win pays and the hearts a loss costs.
func record_result(winner: int, margin: int = 0) -> String:
	if is_over():
		return last_outcome
	heart_saved = false
	revived = false
	last_coins = 0
	last_margin = margin
	if in_elite:
		return _record_elite(winner, margin)
	last_round_index = round_index
	if winner == PLAYER:
		round_index += 1
		attempt = 0
		last_outcome = RUN_WON if is_over() else ROUND_WON
		if last_outcome == ROUND_WON:
			_win_round(margin)
	elif winner == COMPUTER:
		attempt += 1
		_take_loss(margin)
		last_outcome = RUN_LOST if is_lost() else ROUND_LOST
	else:
		attempt += 1
		last_outcome = ROUND_DRAWN
	return last_outcome

# Settle a fight won with more to come: coins, rewards, and on to the fork
# after it.
func _win_round(margin: int) -> void:
	_pay(margin, false)
	make_offers()
	if endless and round_index >= ROUNDS.size() + endless_rounds.size():
		_add_stretch()
	layer = 2 * round_index - 1

# An elite is played once: a win pays double and lets you take two rewards,
# a loss costs hearts as usual, and either way the road goes on.
func _record_elite(winner: int, margin: int) -> String:
	if winner == PLAYER:
		_pay(margin, true)
		make_offers(2)
		last_outcome = ELITE_WON
	elif winner == COMPUTER:
		_take_loss(margin)
		last_outcome = RUN_LOST if is_lost() else ELITE_LOST
	else:
		last_outcome = ELITE_DRAWN
	return last_outcome

func _pay(margin: int, elite: bool) -> void:
	var base := COIN_BASE - (1 if tier >= 2 else 0)
	last_coins = (base + clampi(margin / 2, 0, COIN_MARGIN_MAX)) * (2 if elite else 1)
	if has_perk("coin_bonus"):
		last_coins += COIN_BONUS
	if has_relic("purse"):
		last_coins += PURSE_COINS
	if has_relic("piggy_bank"):
		last_coins += mini(PIGGY_MAX, coins / PIGGY_EVERY)
	coins += last_coins
	if elite:
		elites_beaten += 1
	_note_coins()
	# Relics that pay out on a win.
	last_perks = []
	if has_relic("bandage") and hearts < max_hearts:
		hearts += 1
		last_perks.append("Your Bandage gives back a heart.")
	if elite and has_relic("trophy") and hearts < max_hearts:
		hearts = mini(hearts + TROPHY_HEAL, max_hearts)
		last_perks.append("Your Trophy gives back some hearts.")
	if has_relic("tinkerer"):
		tinkering += 1
	if tinkering >= TINKER_EVERY:
		tinkering = 0
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d:tinkerer:%d:%s" % [run_seed, round_index, elite])
		var found := _pick_item(rng)
		apply_reward({"type": "item", "id": found})
		last_perks.append(Lang.t("Your Tinkerer found: %s.", ITEMS[found]["name"]))

# Keep `max_coins` up with the purse.
func _note_coins() -> void:
	max_coins = maxi(max_coins, coins)

func _take_loss(margin: int) -> void:
	if has_relic("lucky_charm"):
		relics.erase("lucky_charm")
		heart_saved = true
	else:
		hearts -= damage_for(margin)
		if hearts <= 0 and has_relic("phoenix"):
			relics.erase("phoenix")
			hearts = mini(PHOENIX_HEARTS, max_hearts)
			revived = true

# What a loss by `margin` points costs you, Thick Skin included.
func damage_for(margin: int) -> int:
	return maxi(1, loss_damage(margin) - (1 if has_relic("thick_skin") else 0))

# Hearts a loss by `margin` points costs: 1 for a near miss, more the worse
# it went, at most MAX_LOSS_DAMAGE. (Tuned with whole-run simulations: most
# losses on points are lopsided, so the cap is what usually applies.)
static func loss_damage(margin: int) -> int:
	return clampi(1 + maxi(0, margin) / 3, 1, MAX_LOSS_DAMAGE)

# "4x4 board, 3 in a row. First to 6 points.
# Computer (Medium) scores: In a row 3, 2x2 square 2. Arrows: you 3, computer 2.
# Terrain: 2 gold."
# Your arrow count includes the Quiver when you have it. The terrain line is
# left out for a plain board.
func describe(spec: Dictionary) -> String:
	spec = _tuned(spec)
	var text := Lang.t("%dx%d board, %d in a row. %s.\nComputer (%s) scores: %s.\nArrows: you %d, computer %d.", [
		int(spec["cols"]), int(spec["rows"]), int(spec["k"]), target_text(spec),
		AIPlayer.NAMES.get(int(spec["ai"]), "?"),
		_shape_list(computer_shape_config(spec)),
		player_arrows(spec), enemy_arrows(spec),
	])
	if head_marks_text(spec) != "":
		text += "\n" + head_marks_text(spec)
	if spec.has("shared"):
		var names: Array = []
		for kind in spec["shared"]:
			names.append(GameLogic.KIND_NAMES.get(kind, kind))
		text += Lang.t("\nYou score these here too: %s.", Lang.list(names))
	# Squares and diamonds count for you on the shared boards and then stop, so
	# say so.
	var theirs: Array = []
	for kind in computer_only_shapes(spec):
		theirs.append(GameLogic.KIND_NAMES.get(kind, kind))
	if not theirs.is_empty():
		text += Lang.t("\nOnly the computer scores: %s.", Lang.list(theirs))
	var terrain := terrain_summary(spec)
	if terrain != "":
		text += Lang.t("\nTerrain: %s.", terrain)
	var rival := rival_for(spec)
	if rival != "":
		text += Lang.t("\nRival: %s. %s", [RIVALS[rival]["name"], RIVALS[rival]["text"]])
	elif String(spec.get("rival", "")) == "random":
		text += Lang.t("\nRival: depends on the road you take.")
	var rule := boss_rule_for(spec)
	if rule != "":
		text += Lang.t("\nBoss rule: %s. %s", [BOSS_RULES[rule]["name"], BOSS_RULES[rule]["text"]])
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
	var counts := terrain_counts(spec)
	var parts: Array = []
	for kind in counts:
		var label := String(GameLogic.TILE_NAMES.get(kind, kind)).to_lower()
		var n := int(counts[kind])
		# "1 wall", "2 walls"; gold and ice don't take an s.
		if n != 1 and kind not in [GameLogic.TILE_GOLD, GameLogic.TILE_ICE]:
			label += "s"
		parts.append(Lang.t("%d %s", [n, label]))
	return Lang.list(parts)

# How many of each tile `spec`'s board has.
static func terrain_counts(spec: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for line in spec.get("map", []):
		for ch in String(line):
			var kind := String(MAP_LEGEND.get(ch, ""))
			if kind != "":
				counts[kind] = int(counts.get(kind, 0)) + 1
	var scatter: Dictionary = spec.get("terrain", {})
	for kind in scatter:
		counts[kind] = int(counts.get(kind, 0)) + int(scatter[kind])
	return counts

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
# round's own value for it if the round lists it, otherwise the run's value
# (RUN_POINTS), otherwise the default.
static func base_points(spec: Dictionary, kind: String) -> int:
	var spec_shapes: Dictionary = spec.get("shapes", {})
	return int(spec_shapes.get(kind, RUN_POINTS.get(kind, GameLogic.DEFAULT_POINTS.get(kind, 1))))

# The shapes you score in round `spec`, as a GameLogic.build_patterns config:
# your build, plus any the board shares with both sides.
func player_shape_config(spec: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	for kind in shapes:
		config[kind] = {"enabled": true, "points": base_points(spec, kind) + int(shapes[kind])}
	for kind in spec.get("shared", []):
		if config.has(kind):
			config[kind]["points"] += SHARED_BONUS
		else:
			config[kind] = {"enabled": true, "points": base_points(spec, kind)}
	return config

# The computer's shapes in round `spec`, as a GameLogic.build_patterns config.
static func enemy_shape_config(spec: Dictionary) -> Dictionary:
	var config: Dictionary = {}
	var spec_shapes: Dictionary = spec.get("shapes", {})
	for kind in spec_shapes:
		config[kind] = {"enabled": true, "points": int(spec_shapes[kind])}
	return config

# The computer's shapes as they play this run: the round's, plus (against
# the Copycat) the newest shape you've picked up, at the board's base value
# (your upgrades are yours alone). Copying all your shapes made it far too
# strong once your build grew; the newest one alone puts it with the Twins.
func computer_shape_config(spec: Dictionary) -> Dictionary:
	var config := enemy_shape_config(spec)
	var copied := copied_shape(spec)
	if copied != "":
		config[copied] = {"enabled": true, "points": base_points(spec, copied)}
	return config

# The shape the Copycat takes from you in round `spec`, or "" when there's no
# Copycat or the round already scores it.
func copied_shape(spec: Dictionary) -> String:
	if rival_for(spec) != "copycat" or shapes.is_empty():
		return ""
	var newest: String = shapes.keys()[-1]
	return "" if enemy_shape_config(spec).has(newest) else newest

# The shapes the computer scores in round `spec` and you don't: kind -> points.
func computer_only_shapes(spec: Dictionary) -> Dictionary:
	var mine := player_shape_config(spec)
	var theirs := computer_shape_config(spec)
	var only: Dictionary = {}
	for kind in theirs:
		if not mine.has(kind):
			only[kind] = int(theirs[kind]["points"])
	return only

# The computer's extra ways to score in round `spec`, to warn you about:
# shapes only it scores, and one the Copycat took from you. kind -> points.
func computer_extra_shapes(spec: Dictionary) -> Dictionary:
	var extra := computer_only_shapes(spec)
	var copied := copied_shape(spec)
	if copied != "":
		extra[copied] = base_points(spec, copied)
	return extra

# Your arrow uses in round `spec`: +1 for the Quiver, +1 for the Archer, -1 for
# Short Quiver, and the Stubborn Streak's when it's a round you're playing again.
func player_arrows(spec: Dictionary) -> int:
	var n := int(spec["player_arrows"]) + (1 if has_relic("quiver") else 0) + (1 if has_perk("extra_arrow") else 0)
	if has_curse("short_quiver"):
		n -= 1
	if has_relic("stubborn") and attempt > 0 and _index_of(spec) == round_index:
		n += STUBBORN_ARROWS
	return maxi(0, n)

# The computer's arrow uses in round `spec`; the Shifter carries plenty,
# the Mirror a spare, the Riveter one fewer, and the Thief none (a steal is worth two moves as it is).
func enemy_arrows(spec: Dictionary) -> int:
	var n := int(spec["enemy_arrows"])
	match rival_for(spec):
		"shifter":
			n = maxi(n, SHIFTER_ARROWS)
		"mirror":
			n += MIRROR_ARROWS
		"riveter":
			n = maxi(0, n + RIVETER_ARROWS)
		"thief":
			n = 0
	return n

func has_curse(id: String) -> bool:
	return curses.has(id)

# "In a row 3, L shape 2", for a build_patterns config.
static func _shape_list(config: Dictionary) -> String:
	var parts: Array = []
	for kind in config:
		parts.append(Lang.t("%s %d", [GameLogic.KIND_NAMES.get(kind, kind), int(config[kind]["points"])]))
	return Lang.list(parts)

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
func make_offers(picks: int = 1) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:reward:%d:%d" % [run_seed, round_index, layer if in_elite else -1])
	offers = []
	picks_left = picks

	var new_shapes: Array = []
	for kind in _shape_pool():
		if not shapes.has(kind):
			new_shapes.append(kind)
	if not new_shapes.is_empty() and (shapes.size() < 2 or rng.randf() < 0.75):
		offers.append({"type": "shape", "kind": new_shapes[rng.randi_range(0, new_shapes.size() - 1)]})
	else:
		_offer_upgrade(rng)

	var new_relics: Array = []
	for id in _relic_pool():
		if not relics.has(id):
			new_relics.append(id)
	if not new_relics.is_empty():
		offers.append({"type": "relic", "id": new_relics[rng.randi_range(0, new_relics.size() - 1)]})
	else:
		_offer_upgrade(rng)

	var open_curses := _open_curses()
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
	for kind in _shape_pool():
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
	for id in _relic_pool():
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
#
# After an elite you take two: the first leaves the other offers up.
func take_offer(index: int) -> bool:
	if index < 0 or index >= offers.size():
		return false
	apply_reward(offers[index])
	offers.remove_at(index)
	picks_left -= 1
	if picks_left <= 0:
		offers = []
	return true

# Turn down every offer.
func skip_offers() -> void:
	offers = []
	picks_left = 0

func apply_reward(reward: Dictionary) -> void:
	match String(reward.get("type", "")):
		"shape":
			var kind := String(reward["kind"])
			if not shapes.has(kind):
				shapes[kind] = 1 if has_relic("whetstone") else 0
				shapes_taken += 1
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
			hearts = mini(hearts + MEND_HEAL, max_hearts)
		"cleanse":
			remove_curse(String(reward.get("curse", "")))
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
		max_hearts = maxi(1, max_hearts - BRITTLE_LOSS)
		hearts = mini(hearts, max_hearts)

# Lift curse `id`. Lifting Brittle Heart gives the maximum back.
func remove_curse(id: String) -> void:
	if not curses.has(id):
		return
	curses.erase(id)
	if id == "brittle":
		max_hearts += BRITTLE_LOSS

# A reward's headline, e.g. "New shape: L shape" or "Relic: Momentum".
static func reward_title(reward: Dictionary) -> String:
	match String(reward.get("type", "")):
		"shape":
			return Lang.t("New shape: %s", GameLogic.KIND_NAMES.get(reward["kind"], reward["kind"]))
		"upgrade":
			return Lang.t("Upgrade: %s +1", GameLogic.KIND_NAMES.get(reward["kind"], reward["kind"]))
		"relic":
			return Lang.t("Relic: %s", RELICS[reward["id"]]["name"])
		"item":
			return Lang.t("Item: %s", ITEMS[reward["id"]]["name"])
		"heart":
			return "Mend"
		"cleanse":
			return Lang.t("Lift a curse: %s", CURSES.get(String(reward.get("curse", "")), {"name": "?"})["name"])
		"bargain":
			return "Cursed bargain"
	return "?"

# What a shape you have pays you on `spec`'s board.
func _worth_now(spec: Dictionary, kind: String) -> int:
	return int(player_shape_config(spec).get(kind, {"points": base_points(spec, kind)})["points"])

# What a reward does, in a sentence. Shape rewards quote what the shape is
# worth on the board `spec` describes (the next round's).
func reward_text(reward: Dictionary, spec: Dictionary) -> String:
	match String(reward.get("type", "")):
		"shape":
			var kind := String(reward["kind"])
			var worth := base_points(spec, kind) + (1 if has_relic("whetstone") else 0)
			if spec.get("shared", []).has(kind):
				return Lang.t("Everyone scores it next round, but yours pays %d there, and you keep it.", (worth + SHARED_BONUS))
			return Lang.t("Pays %d next round.", worth)
		"upgrade":
			var kind := String(reward["kind"])
			return Lang.t("Pays %d next round, up from %d.", [_worth_now(spec, kind) + 1, _worth_now(spec, kind)])
		"relic":
			return String(RELICS[reward["id"]]["text"])
		"item":
			var held := item_count(String(reward["id"]))
			var text := String(ITEMS[reward["id"]]["text"])
			return text if held == 0 else Lang.t("%s You have %d already.", [text, held])
		"heart":
			return Lang.t("Get back %d hearts (♥ %d/%d now).", [MEND_HEAL, hearts, max_hearts])
		"cleanse":
			var curse: Dictionary = CURSES.get(String(reward.get("curse", "")), {"text": ""})
			return Lang.t("No more: %s", curse["text"])
		"bargain":
			var parts: Array = []
			for part in reward.get("rewards", []):
				parts.append(reward_title(part).get_slice(": ", 1))
			var curse: Dictionary = CURSES.get(String(reward.get("curse", "")), {"name": "?", "text": ""})
			return Lang.t("Both: %s.\nCurse: %s. %s", [" + ".join(parts), curse["name"], curse["text"]])
	return ""

# ---------------------------------------------------------------------------
# The map
# ---------------------------------------------------------------------------

# Lay out the road from the run seed: a fight layer for each round, with a
# fork between each pair (see FORKS and LANES). Events are dealt without repeats, and
# each elite is a harder rematch of the fight before it with a rival of its
# own.
func _build_map() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:map" % run_seed)
	var events: Array = EVENTS.keys()
	map = []
	var last_rivals: Array = []
	for k in range(ROUNDS.size()):
		var fight: Dictionary = {"kind": "fight", "round": k}
		if k > 0 and String(ROUNDS[k].get("rival", "")) == "random":
			last_rivals = _deal_rivals(last_rivals, rng)
			fight["rivals"] = last_rivals
		map.append(fight)
		if k < FORKS.size() and k < ROUNDS.size() - 1:
			map.append(_deal_fork(FORKS[k], k, k == ROUNDS.size() - 2, events, rng))

# Lay out the next stretch past the boss: its rounds, and for each the fork
# that leads to it and the fight. The forks are the ladder's, in the same order.
func _add_stretch() -> void:
	var first := ROUNDS.size() + endless_rounds.size()
	var stretch := endless_rounds.size() / EndlessRounds.STRETCH + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:endless_map:%d" % [run_seed, stretch])
	endless_rounds.append_array(EndlessRounds.rounds(run_seed, stretch, first, boss))
	# Not the events and rivals of the last few stops.
	var events: Array = EVENTS.keys()
	var last_rivals: Array = []
	for step in map.slice(-2 * EndlessRounds.STRETCH):
		last_rivals = step.get("rivals", last_rivals)
		for node in step.get("nodes", []):
			events.erase(node.get("event", ""))
	for n in range(EndlessRounds.STRETCH):
		var k := first + n
		var to_boss := n == EndlessRounds.STRETCH - 1
		map.append(_deal_fork(FORKS[n], k - 1, to_boss, events, rng))
		var fight: Dictionary = {"kind": "fight", "round": k}
		if to_boss:
			boss_rules[k] = EndlessRounds.boss_rule(run_seed, stretch, String(boss_rules.get(ROUNDS.size() - 1, "")))
		else:
			last_rivals = _deal_rivals(last_rivals, rng)
			fight["rivals"] = last_rivals
		map.append(fight)

# A different rival for each lane, and never the ones just met.
func _deal_rivals(just_met: Array, rng: RandomNumberGenerator) -> Array:
	var pool: Array = RIVALS.keys().filter(func(id): return not just_met.has(id))
	var out: Array = []
	for lane in range(LANES):
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return out

# A fork of the road after round `k`, with LANES of `choices` (one of FORKS),
# its events taken out of `events`. `to_boss` if the boss is next.
func _deal_fork(choices: Array, k: int, to_boss: bool, events: Array, rng: RandomNumberGenerator) -> Dictionary:
	var kinds: Array = choices.duplicate()
	var keep: Array = []
	if kinds.has("elite"):
		keep.append("elite")
		kinds.erase("elite")
	while keep.size() < LANES and not kinds.is_empty():
		keep.append(kinds.pop_at(rng.randi_range(0, kinds.size() - 1)))
	# Shuffled across the lanes, except that the last stop before the boss
	# has its rest in the middle, where every lane can get to it.
	for n in range(keep.size() - 1, 0, -1):
		var m := rng.randi_range(0, n)
		var held: String = keep[n]
		keep[n] = keep[m]
		keep[m] = held
	if to_boss:
		keep.erase("rest")
		keep.insert(1, "rest")
	var nodes: Array = []
	for kind in keep:
		var node: Dictionary = {"type": kind}
		if kind == "event":
			if events.is_empty():
				events.append_array(EVENTS.keys())
			node["event"] = events.pop_at(rng.randi_range(0, events.size() - 1))
		elif kind == "elite":
			node["spec"] = _elite_spec(k, rng)
		nodes.append(node)
	var fork: Dictionary = {"kind": "fork", "nodes": nodes, "picked": -1}
	# Which stops each lane leads to. A fork after a fight that isn't in lanes
	# (the first, or a boss) is open to all.
	if String(round_spec(k).get("rival", "")) == "random":
		# Straight on, for the most part, so the lane you pick is one you
		# live with. The ways across are the ones you need: around an elite,
		# which is never forced on you, and to the rest before the boss.
		var side := 2 * rng.randi_range(0, 1)
		fork["from"] = [[0], [1], [2]]
		var elite: int = keep.find("elite")
		if elite >= 0:
			fork["from"][elite] = [0, 1] if elite == 0 or (elite == 1 and side == 0) else [1, 2]
		if to_boss:
			fork["from"] = [[0, 1], [1], [1, 2]]
	return fork

# The stops of fork `at` that lead on from `lane`.
func _ways_on(at: int, lane: int) -> Array:
	var fork: Dictionary = map[at]
	return fork["from"][lane] if fork.has("from") else range(fork["nodes"].size())

# The stops you can go to from here, as indices into `fork_nodes`.
func open_stops() -> Array:
	if not at_fork():
		return []
	return _ways_on(layer, int(map[layer - 2]["picked"]) if layer >= 2 else 0)

# The first layer of the road worth showing: all of it up to the boss, and past
# that the stretch you're on, from the boss you last beat.
func road_start() -> int:
	return maxi(0, map.size() - 2 * EndlessRounds.STRETCH - 1) if endless else 0

# The lanes of each layer of the map that you've been down or can still get to.
func road() -> Array:
	var out: Array = []
	for at in range(map.size()):
		var lanes: Array = []
		if String(map[at]["kind"]) == "fork":
			if int(map[at]["picked"]) >= 0:
				lanes = [int(map[at]["picked"])]
			else:
				for lane in out[at - 1]:
					for way in _ways_on(at, lane):
						if not lanes.has(way):
							lanes.append(way)
		elif map[at].has("rivals"):
			lanes = out[at - 1]
		else:
			lanes = [0]
		out.append(lanes)
	return out

# A harder rematch of round `k`: the Hard computer, a higher target, an
# extra arrow, a rival, and fire tiles on the board.
func _elite_spec(k: int, rng: RandomNumberGenerator) -> Dictionary:
	var spec: Dictionary = round_spec(k).duplicate(true)
	spec["name"] = "Elite: %s" % spec["name"]
	spec["ai"] = AIPlayer.HARD
	spec["cpu_target"] = computer_target(spec)
	spec["target"] = int(spec["target"]) + ELITE_TARGET_BONUS
	spec["enemy_arrows"] = int(spec["enemy_arrows"]) + ELITE_ARROW_BONUS
	spec["elite"] = true
	# It isn't that round: a boss rule or a replay there is none of its business.
	spec.erase("index")
	var terrain: Dictionary = spec.get("terrain", {})
	terrain[GameLogic.TILE_FIRE] = int(terrain.get(GameLogic.TILE_FIRE, 0)) + ELITE_FIRES
	spec["terrain"] = terrain
	var pool: Array = RIVALS.keys()
	spec["rival_id"] = pool[rng.randi_range(0, pool.size() - 1)]
	spec.erase("rival")
	return spec

# True when the road forks here and you have yet to pick.
func at_fork() -> bool:
	return layer < map.size() and String(map[layer]["kind"]) == "fork" and int(map[layer]["picked"]) < 0

# The stops on offer at this fork, or [] when you're not at one.
func fork_nodes() -> Array:
	if layer >= map.size() or String(map[layer]["kind"]) != "fork":
		return []
	return map[layer]["nodes"]

# The stop you picked at this fork, or {} before you pick.
func current_node() -> Dictionary:
	if layer >= map.size() or String(map[layer]["kind"]) != "fork":
		return {}
	var picked := int(map[layer]["picked"])
	return map[layer]["nodes"][picked] if picked >= 0 else {}

# Pick stop `index` at this fork. An elite starts right away (it's played
# like a round: see `current_round`); a shop gets its stock. Returns the
# node, or {} if there's no such stop.
func choose_node(index: int) -> Dictionary:
	if not open_stops().has(index):
		return {}
	map[layer]["picked"] = index
	# The lane you're in now decides who's waiting in the next fight.
	var ahead: Dictionary = map[layer + 1]
	if ahead.has("rivals") and not rivals.has(int(ahead["round"])):
		rivals[int(ahead["round"])] = ahead["rivals"][index]
	var node: Dictionary = current_node()
	match String(node["type"]):
		"elite":
			in_elite = true
			attempt = 0
		"shop":
			_stock_shop()
	return node

# Done with this fork's stop: on to the next fight.
func finish_node() -> void:
	in_elite = false
	shop = []
	if layer < map.size() and String(map[layer]["kind"]) == "fork":
		layer += 1

# A stop's name for the map: "Shop", "Event", "Rest", "Elite: Ice Rink".
static func node_label(node: Dictionary) -> String:
	if String(node.get("type", "")) == "elite":
		return String(node["spec"]["name"])
	return String(NODE_NAMES.get(String(node.get("type", "")), "?"))

# ---------------------------------------------------------------------------
# Shops
# ---------------------------------------------------------------------------

# Fill the shop on the current fork from the run seed: a shape (or an
# upgrade once you have them all), an upgrade, two relics, two items, a heal
# if you're hurt, and a curse lift if you're cursed.
func _stock_shop() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:shop:%d" % [run_seed, layer])
	shop = []
	var new_shapes: Array = []
	for kind in _shape_pool():
		if not shapes.has(kind):
			new_shapes.append(kind)
	if not new_shapes.is_empty():
		_stock({"type": "shape", "kind": new_shapes[rng.randi_range(0, new_shapes.size() - 1)]})
	var owned: Array = shapes.keys()
	_stock({"type": "upgrade", "kind": owned[rng.randi_range(0, owned.size() - 1)]})
	var new_relics: Array = []
	for id in _relic_pool():
		if not relics.has(id):
			new_relics.append(id)
	for n in range(2):
		if new_relics.is_empty():
			break
		_stock({"type": "relic", "id": new_relics.pop_at(rng.randi_range(0, new_relics.size() - 1))})
	var item_ids: Array = ITEMS.keys()
	for n in range(2):
		_stock({"type": "item", "id": item_ids.pop_at(rng.randi_range(0, item_ids.size() - 1))})
	if hearts < max_hearts:
		_stock({"type": "heart"})
	if not curses.is_empty():
		_stock({"type": "cleanse", "curse": curses[rng.randi_range(0, curses.size() - 1)]})

func _stock(reward: Dictionary) -> void:
	var price := int(PRICES.get(String(reward["type"]), 5)) - (1 if has_relic("haggler") else 0)
	shop.append({"reward": reward, "price": price, "sold": false})

# Buy shop slot `index`. Fails (and spends nothing) if it's sold or you
# can't afford it.
func buy(index: int) -> bool:
	if index < 0 or index >= shop.size():
		return false
	var slot: Dictionary = shop[index]
	if bool(slot["sold"]) or coins < int(slot["price"]):
		return false
	coins -= int(slot["price"])
	slot["sold"] = true
	apply_reward(slot["reward"])
	return true

# ---------------------------------------------------------------------------
# Events
# ---------------------------------------------------------------------------

# Whether choice `choice` of event `id` can be taken right now (some cost
# coins or hearts you might not have).
func event_choice_open(id: String, choice: int) -> bool:
	match [id, choice]:
		["dice", 0]:
			return coins >= 4
		["shrine", 0]:
			return hearts > 3
		["dealer", 0], ["idol", 0]:
			return _open_curses().size() > 0
		["smith", 0], ["fountain", 0]:
			return coins >= 3
		["smith", 1]:
			return coins >= 7
		["fountain", 1]:
			return coins >= 3 and not curses.is_empty()
		["pawnbroker", 0]:
			return not relics.is_empty()
		["pawnbroker", 1]:
			return not items.is_empty()
		["shapeshifter", 0]:
			return shapes.size() > 1 and not _new_shapes().is_empty()
		["wanderer", 0]:
			return not items.is_empty() and not _new_shapes().is_empty()
		["trial", 0]:
			return hearts > 2 and not _new_relics().is_empty()
		["herbalist", 0]:
			return coins >= 5
		["herbalist", 1]:
			return coins >= 2 and hearts < max_hearts
		["collector", 0]:
			return items.values().reduce(func(sum, n): return sum + n, 0) >= 2 and not _new_relics().is_empty()
		["library", 0]:
			return hearts > 2 and not _new_shapes().is_empty()
	return true

# Shapes and relics that could turn up and that you don't have.
func _new_shapes() -> Array:
	return _shape_pool().filter(func(kind): return not shapes.has(kind))

func _new_relics() -> Array:
	return _relic_pool().filter(func(id): return not relics.has(id))

# Carry out choice `choice` of event `id`, and say what happened. The dice
# roll and the relic, item and curse handed out are drawn from the run seed.
func resolve_event(id: String, choice: int) -> String:
	if not event_choice_open(id, choice):
		return "You can't do that right now."
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:event:%s:%d" % [run_seed, id, layer])
	match [id, choice]:
		["dealer", 0]:
			var gained := "nothing"
			var new_relics: Array = []
			for r in _relic_pool():
				if not relics.has(r):
					new_relics.append(r)
			if not new_relics.is_empty():
				var relic: String = new_relics[rng.randi_range(0, new_relics.size() - 1)]
				apply_reward({"type": "relic", "id": relic})
				gained = RELICS[relic]["name"]
			var curse := _random_curse(rng)
			add_curse(curse)
			return Lang.t("You take %s. The dealer smiles: %s is yours too.", [gained, CURSES[curse]["name"]])
		["dice", 0]:
			if rng.randf() < 0.5:
				coins += 4
				_note_coins()
				return "The dice come up your way: +4 coins."
			coins -= 4
			return "Snake eyes. The stranger pockets your 4 coins."
		["cache", 0]:
			coins += 6
			_note_coins()
			return "You pocket 6 coins."
		["cache", 1]:
			var item := _pick_item(rng)
			apply_reward({"type": "item", "id": item})
			return Lang.t("The device turns out to be a %s.", ITEMS[item]["name"])
		["shrine", 0]:
			hearts -= 3
			for kind in shapes:
				shapes[kind] = int(shapes[kind]) + 1
			return "The altar drinks. Every shape you know pays 1 more."
		["idol", 0]:
			coins += 12
			_note_coins()
			var curse := _random_curse(rng)
			add_curse(curse)
			return Lang.t("Heavy, and cold: +12 coins, and %s.", CURSES[curse]["name"])
		["smith", 0]:
			coins -= 3
			apply_reward({"type": "upgrade", "kind": GameLogic.KIND_LINE})
			return "The hammer rings. Your lines pay 1 more from now on."
		["smith", 1]:
			coins -= 7
			for kind in shapes:
				shapes[kind] = int(shapes[kind]) + 1
			return "It takes all afternoon. Every shape you know pays 1 more."
		["fountain", 0]:
			coins = 0
			hearts = max_hearts
			return Lang.t("The water closes over your coins, and you feel brand new (♥ %d/%d).", [hearts, max_hearts])
		["fountain", 1]:
			coins -= 3
			var lifted := String(curses[rng.randi_range(0, curses.size() - 1)])
			remove_curse(lifted)
			return Lang.t("Something lets go of you. %s is gone.", CURSES[lifted]["name"])
		["fountain", 2]:
			hearts = mini(hearts + 1, max_hearts)
			return Lang.t("Cold and sweet (♥ %d/%d).", [hearts, max_hearts])
		["pawnbroker", 0]:
			var sold := String(relics.pop_back())
			coins += 10
			_note_coins()
			return Lang.t("%s goes under the counter: +10 coins.", RELICS[sold]["name"])
		["pawnbroker", 1]:
			var item := _give_item(rng)
			coins += 4
			_note_coins()
			return Lang.t("One %s, slightly used: +4 coins.", ITEMS[item]["name"])
		["shapeshifter", 0]:
			var fresh := _new_shapes()
			var old := String(shapes.keys()[-1])
			var learned := String(fresh[rng.randi_range(0, fresh.size() - 1)])
			shapes.erase(old)
			shapes[learned] = 2
			return Lang.t("You forget %s, and know %s as if you always had. It pays 2 more than usual.", [
				GameLogic.KIND_NAMES[old], GameLogic.KIND_NAMES[learned]])
		["wanderer", 0]:
			var fresh := _new_shapes()
			var given := _give_item(rng)
			var taught := String(fresh[rng.randi_range(0, fresh.size() - 1)])
			apply_reward({"type": "shape", "kind": taught})
			return Lang.t("They pocket your %s and draw a shape in the dust: you've learned %s.", [
				ITEMS[given]["name"], GameLogic.KIND_NAMES[taught]])
		["trial", 0]:
			if rng.randf() < 0.5:
				hearts -= 2
				return Lang.t("The floor gives way. You climb out with nothing but bruises (♥ %d/%d).", [hearts, max_hearts])
			var fresh := _new_relics()
			var prize := String(fresh[rng.randi_range(0, fresh.size() - 1)])
			apply_reward({"type": "relic", "id": prize})
			return Lang.t("At the heart of the maze, on a plinth: %s. %s", [RELICS[prize]["name"], RELICS[prize]["text"]])
		["herbalist", 0]:
			coins -= 5
			max_hearts += 2
			hearts += 2
			return Lang.t("Bitter, and it burns all the way down. You feel tougher (♥ %d/%d).", [hearts, max_hearts])
		["herbalist", 1]:
			coins -= 2
			hearts = mini(hearts + 2, max_hearts)
			return Lang.t("It tastes of mint and honey (♥ %d/%d).", [hearts, max_hearts])
		["collector", 0]:
			var fresh := _new_relics()
			_give_item(rng)
			_give_item(rng)
			var swapped := String(fresh[rng.randi_range(0, fresh.size() - 1)])
			apply_reward({"type": "relic", "id": swapped})
			return Lang.t("The cases click shut, and you're handed something from the back room: %s. %s", [
				RELICS[swapped]["name"], RELICS[swapped]["text"]])
		["library", 0]:
			var fresh := _new_shapes()
			hearts -= 2
			var studied := String(fresh[rng.randi_range(0, fresh.size() - 1)])
			apply_reward({"type": "shape", "kind": studied})
			return Lang.t("By dawn your eyes sting, but you've got it: you've learned %s (♥ %d/%d).", [
				GameLogic.KIND_NAMES[studied], hearts, max_hearts])
		["library", 1]:
			var newest := String(shapes.keys()[-1])
			apply_reward({"type": "upgrade", "kind": newest})
			return Lang.t("A note in the margin sets you thinking. %s pays 1 more from now on.", GameLogic.KIND_NAMES[newest])
	return "You move on."

# Hand over one of your items, drawn at random, and say which.
func _give_item(rng: RandomNumberGenerator) -> String:
	var id := String(items.keys()[rng.randi_range(0, items.size() - 1)])
	use_item(id)
	return id

func _open_curses() -> Array:
	var open: Array = []
	for id in CURSES:
		if not curses.has(id) and not (id == "brittle" and max_hearts <= 1):
			open.append(id)
	return open

func _random_curse(rng: RandomNumberGenerator) -> String:
	var open := _open_curses()
	return open[rng.randi_range(0, open.size() - 1)] if not open.is_empty() else ""

# ---------------------------------------------------------------------------
# Rests
# ---------------------------------------------------------------------------

# What a rest offers: heal, or train one of your shapes. The Bedroll makes both better.
func rest_heal() -> int:
	return REST_HEAL + (BEDROLL_HEAL if has_relic("bedroll") else 0)

func rest_options() -> Array:
	var options: Array = [{"action": "heal", "label": Lang.t("Rest: get back %d hearts", rest_heal())}]
	var train := "Train: %s +2 points" if has_relic("bedroll") else "Train: %s +1 point"
	for kind in shapes:
		options.append({"action": "train", "kind": kind,
			"label": Lang.t(train, GameLogic.KIND_NAMES.get(kind, kind))})
	return options

func take_rest(option: Dictionary) -> String:
	match String(option.get("action", "")):
		"heal":
			hearts = mini(hearts + rest_heal(), max_hearts)
			return Lang.t("You rest and recover (♥ %d/%d).", [hearts, max_hearts])
		"train":
			var kind := String(option["kind"])
			var gain := 2 if has_relic("bedroll") else 1
			if shapes.has(kind):
				shapes[kind] = int(shapes[kind]) + gain
			return Lang.t("Your %s pays %d more from now on.", [GameLogic.KIND_NAMES.get(kind, kind), gain])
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

# The seed for the daily run on `date_key` ("YYYY-MM-DD"): six digits, the
# same for everyone that day.
static func daily_seed(date_key: String) -> int:
	return 100000 + absi(hash("tictactical:daily:" + date_key)) % 900000

# Today's date key, by this computer's clock.
static func today_key() -> String:
	return Time.get_date_string_from_system()

# A fresh six-digit seed: short enough to read out to a friend.
static func random_seed(generator: RandomNumberGenerator) -> int:
	return generator.randi_range(100000, 999999)
