# Tic-Tactical — Godot 4 Project

A complete tic-tac-toe game built with Godot 4. Supports local hot-seat play
out of the box, a **computer opponent** at three difficulty levels, a
single-player **roguelike run** mode, plus optional **online multiplayer** over
WebSockets via a tiny relay server (see `relay_server/README.md`).

The Godot project itself lives in the `tictactoe/` subfolder — everything
in this README that talks about scene files, scripts, or Godot paths
refers to files inside that folder. The `relay_server/` folder is a
separate small Node.js service used only for online play.

## Requirements
- **Godot 4.6+** (download free at https://godotengine.org)
- *(Optional, for online play)* a deployed copy of `relay_server/` —
  details in `relay_server/README.md`. For local two-window testing,
  Node.js 18+ is enough.

## How to Open
1. Download and install Godot 4
2. Open Godot and click **Import**
3. Navigate to the `tictactoe/` subfolder and select `project.godot`
4. Click **Import & Edit**
5. Press **F5** (or the Play button) to run the game

## Features
- Two-player local play (X and O take turns)
- **Computer opponent** *(in the New Game dialog)*: the **Opponent** dropdown beside the preset hands the other side to the computer at **Easy**, **Medium** or **Hard** (default: **Human (hot-seat)**). The computer pauses briefly ("O is thinking…") and then moves; your clicks and arrows are ignored on its turn, and the turn indicator says which side is yours, such as **X (You)** / **O (CPU)**. It plays every rule the game has: it places, presses arrows (including to knock your pieces off the edge), values ★ cells, and plays both classic and points rounds.
  - **Easy** chases its own shapes and only notices your threats about half the time, so it misses blocks.
  - **Medium** always checks where you could score next and blocks reliably, but doesn't anticipate your arrows.
  - **Hard** also sees your arrow replies, sets up double threats, and plays with almost no randomness.

  The computer evaluates moves with the same rulebook the game scores with (`GameLogic.resolve_round`), so it can't misjudge a position. On boards bigger than 6x6 it only considers cells near the action, which keeps a 12x12 game responsive. Online games are always person against person: connecting switches the opponent back to Human and locks the dropdown.
- **Roguelike runs** *(the **Start Run** button)*: a single-player ladder of **5 rounds** against the computer. You're X and always move first; every round is played to a points target, and each is tougher than the last: bigger boards, more scoring shapes, a smarter opponent, and in the boss round, fewer arrows for you. You have **10 hearts**: **lose a round and you lose 1–3 of them** (1 for a near miss, 3 for a blowout), then play that round again; run out and the run is over. A draw costs nothing and replays the round. Between fights the road forks (see **The map** below). A bar under the title shows the round, your hearts and coins, the run's seed, a **Map** button, what you and the computer each score, your relics and curses, the round's rival or boss rule, and its terrain; a result screen after each loss or draw says what happened.

  | Round | Board | Terrain | Computer scores | Target | Computer | Arrows (you / CPU) |
  | --- | --- | --- | --- | --- | --- | --- |
  | 1. Warm-up | 3x3, 3 in a row | plain | line 3, corners 2 | 3 | Easy | 3 / 1 |
  | 2. Open Ground | 4x4, 4 in a row | 2 gold | line 4, 2x2 square 2, diamond 2 | 4 | Easy | 3 / 2 |
  | 3. Ice Rink | 4x4, 4 in a row | 3 ice | line 4, square 2, diamond 2 | 4 | Medium | 3 / 2 |
  | 4. The Donut | 5x5, 4 in a row | a hole in the middle, 2 gold | line 4, square 2, diamond 2, corners 3 | 9 | Hard | 3 / 3 |
  | 5. Boss: The Grandmaster | 5x5, 4 in a row | 2 walls, 2 traps, 1 bolt | as round 4, plus T shape 2 and X cross 3 | 9 | Hard | 1 / 3 |
  | *or* 5. Boss: The Warden | 5x5, 4 in a row | a wall in the middle, a bolt in each corner, 1 trap | In a row 4, 2x2 square 2, Four corners 4, L shape 2, Ring 5 | 9 | Hard | 2 / 4 |
  | *or* 5. Boss: The Frost Queen | 5x5, 4 in a row | 9 ice, 1 wall | In a row 4, Diamond 2, Four corners 3, X cross 3, L shape 2 | 9 | Hard | 2 / 4 |
  | *or* 5. Boss: The Dragon | 5x5, 4 in a row | 4 gold and 4 fire around the middle | In a row 4, 2x2 square 2, Diamond 2, Four corners 3, T shape 2, Ring 4 | 9 | Hard | 1 / 4 |

  Each run is dealt one of the four bosses from its seed, and the map names it from the start. Rounds 2 to 4 are dealt the same way, each from the board above and two others with the same target, arrows and computer level:

  | Instead of | Board | Terrain | Computer scores |
  | --- | --- | --- | --- |
  | 2. The Workshop | 4x4, 4 in a row | 1 bolt, 1 gold | line 4, 2x2 square 2, L shape 2 |
  | 2. The Orchard | 4x4, 4 in a row | 1 gold, 1 wall | line 4, diamond 2, T shape 2 |
  | 3. Hot Coals | 4x4, 4 in a row | 3 fire | line 4, square 2, diamond 2 |
  | 3. Tripwire | 4x4, 4 in a row | 2 traps, 1 bolt | line 4, square 2, T shape 2 |
  | 4. The Hourglass | 5x5, 4 in a row | a gap at each end of the middle row, 2 gold | as The Donut |
  | 4. The Frozen Pond | 5x5, 4 in a row | no corners, 3 ice, 1 gold | line 4, square 2, diamond 2, X cross 3 |

    The 4x4 rounds use free play's 4x4 rules: 4 in a row and two smaller shapes (2x2 squares and diamonds, unless the table says otherwise), and **you score the smaller shapes there too**, even if they aren't in your build. If one is, it pays you 1 more on those boards. A completed line is worth the whole target, so it takes the round.

  - **Terrain**: run boards carry tiles that change how a cell plays. Scattered tiles land on fresh cells every attempt (rolled from the seed); fixed ones, like the Donut's hole, come from a map. The run bar names each kind of tile on the board, and hovering a cell shows what it does.

    | Tile | Looks like | Effect |
    | --- | --- | --- |
    | Wall | tan block | Can't be played on. Sliding pieces stop against it, and so do the pieces behind them. |
    | Pit | black hole | Can't be played on. A piece that slides in is lost. |
    | Gap | nothing at all | Not part of the board: no line or shape runs through it, and a piece that slides in is lost, as at the edge. This is how odd-shaped boards (like the Donut) are made. |
    | Ice | blue, "ice" | A piece slid onto ice keeps sliding until it reaches plain ground, hits something, or goes off the edge. |
    | Gold | gold, "+1" | Every shape through it is worth 1 more (2 gold cells, 2 more). |
    | Trap | red, "trap" | Placing a mark here gives your opponent 1 point, once; then it's plain ground. |
    | Bolt | steel, "bolt" | A piece on it never moves when the board shifts, and blocks the pieces behind it. |
    | Fire | dark orange, "fire" | A piece left on it for 4 turns, counting both players', burns up. The tile counts down the turns it has left. Sliding off saves it, and the next piece starts again at 4. What it scored stays scored. In a run, elites and the Wildfire boss rule bring it. |

    Shapes that run through a wall, pit or gap are never in play, and a board counts as full when every cell that can take a mark has one (see **A full board** under the win conditions). A ★ never lands on a closed tile. Rotate turns the pieces but not the terrain, so a piece turned onto a wall, pit or gap is lost. The computer plays by all of it: it never picks a closed cell, steps around traps (unless it has a reason), knows which pieces are about to burn, and its look-ahead slides pieces the way the terrain does. Free play is plain unless you add **Special tiles** in the New Game dialog.

  - **Rivals and boss rules**: rounds 2–4 each face a **rival**, a computer with a twist of its own, and the boss round brings a **boss rule** that changes the whole round. Which ones a run gets is dealt from its seed (no two rounds share a rival), so every run plays differently but a seed always deals the same. The run bar names the current one, and a popup introduces it as the round starts.
  - **Pictures**: every relic, item, curse, character, rival, boss and boss rule has a small picture, shown wherever it turns up: rewards, shops, the run bar, the rules, the announcement as a round starts, the map, Start Run and the history. They're drawn in `RunIcon.gd`.
  - **The computer's extra shapes**: when the computer can score a shape you can't, or the Copycat has taken one of yours, that popup shows it with a diagram.
  - **What each side scores**: a small panel by the run bar stays up while you play, with diagrams and points for you (blue) and the computer (orange), on one line if they fit and a line each if they don't. Hover a diagram for its name, or press the panel for the full rules.
  - **Looking up the rules**: each relic, curse, rival, boss rule and kind of tile in play is a small button in the run bar; hover it or press it to see what it does. **Rules** lists them all, with every shape each side scores. **Hide info** clears the lot away to give the board more room (the quake, wall and fire countdowns stay), and your choice is remembered.

    | Rival | Twist |
    | --- | --- |
    | The Mirror | Answers each mark you place with one on the opposite cell, unless it has a clearly better move. Carries 1 more arrow. |
    | The Shifter | Carries 4 arrows and is quick to use them. |
    | The Hoarder | Starts the round with a mark already on the board. |
    | The Thief | Carries no arrows, but once a round it steals one of your marks instead of placing (the run bar shows whether it's used). |
    | The Twins | Every fifth turn, the second twin drops an extra mark at random. |
    | The Copycat | Learns the newest shape you've picked up and scores it too (at the board's base value; your upgrades stay yours). |
    | The Banker | Each time it scores, it takes 2 of your coins. The round plays as usual; the cost is to your purse. |
    | The Arsonist | Every 6 turns it sets fire to the ground under one of your marks, which burns up 4 turns later unless you move it off. The run bar counts down to the next one. |
    | The Mason | Each time you score, it walls up a random empty square. |
    | The Riveter | Bolts down its first 2 marks on plain ground each round, so arrows can't move them. Carries 1 fewer arrow. |

    | Boss rule | Effect |
    | --- | --- |
    | Quake | Every 3 turns the board lurches one cell, no arrow spent. The run bar shows the next direction and how many turns until it goes. |
    | Gravity | Marks fall straight down from where they're placed until they land on a mark, a wall, or the bottom. A mark that would fall into a pit or gap can't be placed there. |
    | Closing In | Every 4 turns a wall rises on an empty cell as near the edge as any is, and shapes through it are gone for the rest of the round (points already banked stay). The run bar counts down to the next one. |
    | Wildfire | Every 3 turns a random square of plain ground turns into a fire tile, under a mark if there's one there (which then has its 4 turns to get off). The run bar counts down to the next one. |
    | Sudden Death | No points race: the first shape completed wins the round. |
    | Double Time | After your opening turn, both sides place two marks every turn. An arrow still takes the whole turn. |
    | Fog | You can't see the computer's marks unless they're next to one of yours. A fogged cell looks and clicks like an empty one (a click on a hidden mark just says something's there), Eraser, Convert and Swap can't target into it, and the fog lifts when the round ends. |

    The computer plays by its own twist: under Gravity it only considers cells a mark can rest on (and only counts your resting cells as threats), and the Thief saves its steal for a moment that matters, such as breaking a fork it couldn't block. These were tuned with whole-run simulations through the real game: tempo is everything on these boards, so even one extra mark is a big edge, which is why the Twins' extra mark is every fifth turn and the Hoarder starts with just one. The same measurements shaped the newer twists: a Copycat that copied every shape you had won about three games in four against a strong player once your build grew, so it copies only your newest; Sudden Death once gave the computer a head-start mark, which made it by far the hardest boss rule, so now it doesn't. The latest figures for each rival and boss rule are under **Tuning** below. The fires on an elite's board made no difference to how often it was won (53 of 112 either way).

  - **Your build**: each side scores its **own** shapes. You start a run scoring only **In a row**; the computer scores the shapes in its round's column above. A shape's points on a board come from that round's table (a line is worth 4 on the 4-in-a-row boards), or its default if the round doesn't list it. After every round you win (except the last), the **reward screen** offers three cards; take one, or Skip:
    1. **A new shape** (with its diagram), or once you've had a few, sometimes **+1 point** on a shape you already score. Besides Four corners, 2x2 square and Diamond, runs add five shapes of their own, each anywhere on the board in any rotation or mirror image, and each paying for every **separate** copy you make in a round (one that shares no squares with a copy you've already been paid for): **L shape** (2), **T shape** (2), **X cross** (3: a center and its four diagonal neighbors), **Ring** (4: the eight cells around a center), and **Knight's move** (1: three marks, each a chess knight's jump from the last, which makes two corners of a 3x3 and the middle of the far side; it never uses the center; it's worth 3 in an ordinary game, but it's easy to make over and over, so a run pays less).
    2. **A relic**, a rule that bends your way for the rest of the run (each can be held once):

       | Relic | Effect |
       | --- | --- |
       | Quiver | +1 arrow use every round. |
       | Head Start | Start every round with 1 point already banked. |
       | Momentum | When one of your arrow presses scores, you get that arrow back. |
       | Wraparound | When the board shifts, your pieces wrap to the far edge instead of falling off. |
       | Star Seeker | ★ cells give you 2 arrow uses instead of 1. |
       | First Strike | Place two marks on your first turn of every round. |
       | Lucky Charm | The next round you lose costs no heart. Used up when it saves you. |
       | Anchor | The first mark you place on plain ground each round is bolted there: arrows can't move it. |
       | Deep Pockets | Every win pays 1 more coin. |
       | Haggler | Everything in shops costs 1 coin less. |
       | Bandage | Get 1 heart back each time you win a fight. |
       | Thick Skin | Losing a fight costs 1 heart less, but always at least 1. |
       | Tinkerer | Find a random item every second time you win a fight. |
       | Grudge | Whenever the computer scores, you get an extra arrow use. |
       | Whetstone | Every new shape you learn from now on pays 1 more point. |
       | Compass | Your first arrow press each round doesn't end your turn. |
       | Second Wind | The first time the computer scores each round, you place two marks on your next turn. |
       | Piggy Bank | Every win pays 1 more coin for each 5 you're holding, up to 3 more. |
       | Phoenix Feather | When you lose your last heart, get 3 back. Used up when it saves you. |
       | Star Map | Every round has random ★ cells. |
       | Stubborn Streak | Whenever you play a round again, you get 2 more arrow uses for it. |
       | Trophy | Beating an elite gives back 3 hearts. |
       | Bedroll | Rests give back 2 more hearts, and training a shape there adds 2 points. |

    3. **An item**, or (half the time, when you've lost some) **3 hearts back**, or, from the third reward screen on, sometimes a **cursed bargain**: two rewards at once (a shape and a relic) for a curse that sticks for the rest of the run. Items stack, carry between rounds, and sit in an **item bar** above the board; using one doesn't end your turn, and they only work on your turn:

       | Item | Effect |
       | --- | --- |
       | Eraser | Remove one of the computer's marks. |
       | Convert *(rare)* | Turn one of the computer's marks into yours. |
       | Double Move | Place two marks this turn. |
       | Rotate | Turn the whole board a quarter turn clockwise. |
       | Pin | Bolt one of your marks on plain ground to its cell for the rest of the round: arrows can't move it. |
       | Swap | One of your marks trades places with one of the computer's. |
       | Nudge | Pick a cell, then an arrow: only that cell's row or column slides, and it costs no arrow. |

       Eraser and Convert need a target: press the item, then click one of O's marks (they're outlined in orange); press the item again to cancel. Pin works the same way on your own marks (outlined in blue). Swap takes two clicks, one of your marks and then one of O's; click your pick again to change it. Nudge takes any cell: its row and column light up, the arrows work even with none left, and hovering one previews just that line sliding (left and right slide the row, up and down the column).

       Pin and Anchor lay a **bolt** tile under the mark, the same as the bolt in the boss round's terrain, so the computer plans around it like any other terrain. The bolt lasts until the round ends.

    The computer knows which shapes belong to whom, so it doesn't chase or block shapes that pay nobody, and its look-ahead accounts for your Wraparound. The offers are rolled from the run seed too, so a seed replays the same choices.

    | Curse | Effect |
    | --- | --- |
    | Crooked Lines | Your diagonal lines don't score. |
    | Rival's Edge | The computer starts every round with 1 point. |
    | Short Quiver | 1 fewer arrow use every round. |
    | Brittle Heart | Your maximum hearts drop by 3 (it never takes your last one). |

  - **The map**: between each pair of fights the road forks, and you pick one stop before the next fight. The road runs in **three lanes**: a stop leads to the fight in its own lane, each lane has a different rival waiting, and from there the road mostly runs straight on to that lane's next stop, so the first pick decides most of what you'll meet. There are only a few ways across: one around each elite, so you never have to fight it, and one from each outer lane to the rest before the boss. The map shows the whole road as pictures on a path, climbing from the first fight to the boss: crossed swords for a fight, a horned skull for an elite, a coin bag for a shop, a question mark for an event, a campfire for a rest and a crown for the boss. The way you've come is a solid line with ticks, the stops you can pick now glow gold, and whatever you passed by or can no longer reach is greyed out. Your hearts and coins are at the top. It comes up after each round's reward, and the map icon in the top right corner shows it any time just to look.

    | After fight | The fork offers |
    | --- | --- |
    | 1 | Shop, Event, Rest |
    | 2 | an Elite, plus two of Event, Shop, Rest |
    | 3 | an Elite, plus two of Event, Shop, Rest |
    | 4 | Rest, Shop, Event |

    - **Elite**: an optional, harder rematch of the fight you just won (Hard computer, you need 2 more points while the computer's target stays as it was, +1 computer arrow, 2 fire tiles, and a rival of its own). Win it for double coins and **two** reward picks; lose it and you take the hearts, but it isn't replayed: you move on either way.
    - **Shop**: spend coins on a shape (6), an upgrade (4), relics (8 each), items (3 each), 3 hearts back (4, when you're hurt) and lifting a curse (6, when you're cursed). Each slot sells once.
    - **Event**: a short story with a choice, dealt from the seed without repeats. *The Dealer* (a relic for a curse), *Dice Game* (stake 4 coins, double or nothing), *Forgotten Cache* (6 coins or an item), *Blood Shrine* (3 hearts for +1 on every shape), *Golden Idol* (12 coins and a curse), *The Smith* (coins for points on your shapes), *Wishing Fountain* (all your coins to heal fully, 3 to lift a curse, or a free sip), *The Pawnbroker* (sell your newest relic or an item), *The Shapeshifter* (your newest shape for a different one worth 2 more), *Lost Wanderer* (an item for a new shape), *The Trial* (even odds of a relic or losing 2 hearts), *The Herbalist* (coins for 2 more maximum hearts, or 2 hearts back), *The Collector* (2 items for a relic) and *The Old Library* (2 hearts for a new shape, or a free point on your newest). Choices you can't afford are greyed out; leaving without choosing changes nothing.
    - **Rest**: get 4 hearts back, or train one of your shapes (+1 point for the rest of the run).
  - **Coins**: you start with 4. Every win pays 1, plus 1 for each 2 points you won by (up to 2 more), and an elite pays double. The reward screen says what a win paid, and shows the next fight in pictures, with a **Details** button for the rest; the run bar shows your total.
  - **Endless mode**: beating the boss wins the run there and then, and the result screen offers **Keep going**. You carry on with your hearts, build, coins and curses as they are, through stretches of three 5x5 boards and a boss, until your hearts run out or you press **Finish Run**. The computer starts the first of these fights with one mark already on the board, and each fight after with one more. Each stretch also asks 1 more point of you (up to 5 more), and from the second the computer gets another arrow (up to 2) and the board another trap, fire or wall (up to 3). No boss or boss rule comes back until you've met them all. The score stays at what you won with; what counts from there is how many fights you win, and your most is kept in the run history. The map shows the stretch you're on. Daily runs stop at the boss, so their scores compare. The rules are in `EndlessRounds.gd`.
    - The starting marks are what ends a run. Without them, nearly every simulated run was still going after 40 more wins: a build that has beaten the boss keeps the computer from scoring, so raising the target hardly mattered. With them, half the reasonable player's runs win 5 to 9 more fights and half the strong player's 6 to 11, with 7 in the middle for both (about 30 runs each, so treat these as rough). A few builds get past 20.
  - **Progress between runs**: a saved profile remembers your record (runs, wins, best score, furthest round), what you've unlocked, the difficulty tiers open to you, and your daily-run bests. The **Start Run** screen shows your wins, your best score and the next unlock; **History** has the rest. It's a `ConfigFile` saved as `user://profile.cfg` (on Windows, `%APPDATA%\Godot\app_userdata\Tic Tac Toe\profile.cfg`); delete that file to start your progress over. The folder still has the game's old name: `project.godot` pins it there (`custom_user_dir_name`) so that renaming the game didn't lose anyone's progress.
    - **Unlocks**: some content starts locked and stays out of rewards, shops and events until a run reaches its milestone:

      | Unlocks | Milestone |
      | --- | --- |
      | Relic: Lucky Charm | Finish a run (win or lose; an abandoned run doesn't count). |
      | Shape: Ring | Take 3 new shapes in one run. |
      | Shape: X cross | Beat an elite. |
      | Relic: First Strike | Hold 10 coins at once. |
      | Character: The Architect | Reach the boss. |
      | Character: The Gambler | Win a run. |
      | Character: The Archer | Beat 2 elites in one run. |
      | Character: The Tinker | Finish a run holding 4 relics. |
      | Relic: Star Map | Finish a daily run. |
      | Relic: Trophy | Win a run after beating an elite. |
      | Relic: Bedroll | Win a run on Tier 1 or higher. |
      | Relic: Stubborn Streak | Win a run with 3 hearts or fewer left. |
      | Character: The Exile | Win a run while cursed. |

      The Start Run screen shows the next one, and **History** lists them all. Apart from Trophy, the last ones also count runs already in your history.

    - **Characters** (picked on the Start Run screen):

      | Character | Start |
      | --- | --- |
      | The Novice | The standard start: lines only, 10 hearts, 4 coins. |
      | The Architect | Also scores Diamond and 2x2 square from the start, but has 8 hearts. |
      | The Gambler | 12 coins, ★ cells every round, +1 coin a win, but 8 hearts. |
      | The Archer | 1 more arrow every round and the Momentum relic, but 8 hearts. |
      | The Tinker | The Tinkerer relic and an Eraser, but 8 hearts. |
      | The Exile | 2 random relics and a random curse. |

    - **Difficulty tiers**, climbed one at a time: winning at your highest tier opens the next, and each adds its rule on top of the ones below. The Start Run screen offers every tier you've opened, starting on the highest.

      | Tier | Adds |
      | --- | --- |
      | 1. Sharper | Every computer after the Warm-up plays one level smarter. |
      | 2. Thin Purse | You start with up to 6 fewer coins, and wins pay 1 less. |
      | 3. Fragile | 2 fewer maximum hearts. |
      | 4. Tough Crowd | You need 1 more point than the computer to win a fight. |
      | 5. Marked | You start the run with a random curse. |

    - **Daily run**: tick *Daily run* on the Start Run screen to play today's seed (from your computer's date), the same for everyone: the Novice, the standard tier, and everything unlocked, so it's fair. Your best score for each day is saved. Comparing scores with other people would need the relay server or a leaderboard; that isn't built.
    - **Score**: 100 per round won, 50 per elite beaten, 10 per heart left, plus the coins in hand, and 500 more for winning. The end-of-run screen shows it, along with anything unlocked and any new tier.
    - The tables live in `Profile.gd` (milestones) and `RunState.gd` (`CHARACTERS`, `TIERS`). In simulation a reasonable player (60 runs in each square, good to about 13 points) wins:

      | | Standard | Tier 1 | Tier 2 | Tier 3 | Tier 4 | Tier 5 |
      | --- | --- | --- | --- | --- | --- | --- |
      | The Novice | 92% | 80% | 73% | 68% | 60% | 47% |
      | The Architect | 97% | 82% | 80% | 62% | 70% | 40% |
      | The Gambler | 98% | 78% | 77% | 65% | 70% | 57% |
      | The Archer | 87% | 78% | 72% | 53% | 62% | 42% |
      | The Tinker | 97% | 90% | 83% | 73% | 53% | 52% |

    - The Warm-up keeps its Easy computer at every tier (`steady_ai`): with a Medium one, even a strong player won only about half of them. Progress comes quickly: in testing a single strong winning run unlocked five of the first six milestones.
  - **Seeds**: every random roll in a run (the ★ layout, the computer's choices, the reward offers) comes from the run's seed, shown in the run bar. Leave the seed box blank for a random six-digit seed, or type one (a number or any word) to replay a run. Each replay of a round gets its own seed derived from the run's, so a retry isn't the identical board.
  - **Saved as you go**: the run is saved after every move and at every screen, dice rolls included, so you can close the game (or have a phone close it for you) and press **Continue Run** later to pick up exactly where you were. There's one saved run, kept beside the profile in `user://profile_run.dat`; it's gone once the run is lost, abandoned or finished. A run you've won is kept until you choose whether to keep going.
  - **Run history** *(the **History** button on the Start a Run screen)*: your totals (runs, wins, best score, furthest round, most fights won past the boss, winning streak and the round that ends most of your runs), then your last 50 finished runs, newest first: how each ended, its score, character and difficulty, the shapes, relics and curses you held, the date and the seed. Abandoned runs aren't counted, and runs finished before this was added show only in the totals.
  - **During a run**, New Game, Reset Scores and the multiplayer controls are locked, and the **Start Run** button becomes **Abandon Run** (**Finish Run** past the boss). When the run ends, won, lost or abandoned, the free-play settings you had before it are put back.
  - **Tuning**: the ladder is the `ROUNDS` table at the top of `RunState.gd`, one dictionary per round. It was balanced with AI-vs-AI play, a Medium AI standing in for a reasonable player. Moving first is a big edge on these boards, so later rounds lean on the Hard AI and fewer arrows for you rather than letting the computer start (which made rounds close to unwinnable). Because you start with lines only and grow stronger each round, rounds 1-2 are gentle and the boss is the steepest step, terrain included: in simulation a reasonable player with a good build takes the boss a bit under half the time and a strong player about three times in four, while a poor build does far worse (that's before relics and items, which the simulation doesn't model). The terrain ramps with the ladder: plain, gold, ice, a holed board, then walls, traps and a bolt. Rivals, boss rules, hearts and the map were then tuned with **whole-run** simulations played through the real game by stand-ins that pick sensible rewards, use their items and skip elites (`tests/simulate_runs.gd`; see **Checking the Balance**). An earlier retune eased rounds 2 and 3 by one computer level each, since round 3 was ending more weak runs than the boss, took the Thief's arrows away, and dropped the computer's head-start mark in Sudden Death. The latest evened out the rivals, the Gambler and the Tinker. Where that leaves things, with everything unlocked:
    - **Runs won as the Novice** (60 each): a careless player (Easy AI) wins 15% at Standard and none at tier 5, a casual one (Easy or Medium at random each turn) 57% and 3%, a reasonable one (Medium AI) 92% and 47%, and a strong one (Hard AI) 95% and 73%.
    - **Fights won against each rival** (a reasonable player, over 1,800 runs with every character at every tier): the Arsonist 52%, the Twins 55%, the Thief 55%, the Copycat 57%, the Shifter 58%, the Hoarder 61%, the Banker 68%, the Mason 76% and the Mirror 78%. Before the latest retune the Shifter was at 40% and the Mirror at 91%.
    - **Fights won under each boss rule** (the same runs): Gravity 46%, Wildfire 52%, Sudden Death 54%, Fog 58%, Double Time 61%, Closing In 66% and Quake 67%. Those runs share 60 seeds, so each rule came up on only 4 to 10 different maps: treat these as rough.
    - **Measured since**: the figures above, and the table under **Score**, are from before rounds 2 to 4 had other boards and before the Riveter, the Exile and the newest relics and events. With those in, a reasonable Novice who also takes on elites won 84% of 150 Standard runs. Fights won: Open Ground 84%, the Workshop 84%, the Orchard 88%; Ice Rink 92%, Hot Coals 64%, Tripwire 75%; the Donut 61%, the Hourglass 51%, the Frozen Pond 67%; and 59% against the Riveter, the lowest of the rivals in those runs. Each is good to about 10 points.

    Expect to retune it once real people play it. The rivals, boss rules, curses, map forks, prices and events are all tables near the top of `RunState.gd`, next to the ladder. The reward pools (`SHAPE_REWARDS`, `RELICS`, `ITEMS`) sit just above the ladder. A round's terrain is its `map` (one string per row; see `MAP_LEGEND`) and/or its `terrain` (tile kind → how many to scatter). `tests/test_run_state.gd` checks that every round can actually be set up.
- **What scored**: a shape that pays lights up with its name and points, one after another when a move makes several. When a game played for points ends, the board goes through the shapes that paid, one at a time, and the result says how the points add up. Press the shapes panel at any time for **Rules**, which shows each shape that has paid so far on a little board. In a classic game the winning line lights up.
- Score tracking across rounds (X wins / O wins / Draws)
- **Win conditions at a glance**: a small panel at the top (beside the board on a wide screen) shows a diagram of every shape that counts in the current game, with its points in a points game or its name when there are only a few. Hover a diagram for its name, or press the panel for the full rules. Runs use the same panel, with a row for each side.
- **New Game Settings dialog**: clicking **New Game** opens a popup with just the **Preset** and **Opponent** to pick, so starting a game takes two clicks. **More options** below them brings out every game-config option in one place — Grid Size, Arrow Uses per Player, Arrows End Turn, Corner Bonus, and the **win conditions** (which shapes count and what each is worth). The controls are pre-filled with the currently-applied settings every time you open the dialog. Click **Start Game** to apply the settings and reset the board, or **Cancel** to discard any changes and leave the current game alone. The game opens on the setup you last started here (online games aside).
- Dark themed UI with colored X (blue) and O (orange)
- **Scales to the screen it's on**: the UI is laid out against a design size and then scaled to whatever size the window actually is, so resizing the window shrinks or grows the whole interface instead of clipping it. `ScreenLayout.gd` picks between two layouts by the window's shape, so that text stays readable on both:
  - **Wide** (1200x800, set in `project.godot`), for desktop and other landscape windows: the board on the right, and the score, run readout, items, online play and buttons in a panel on the left. A long run readout scrolls inside the panel.
  - **Compact** (520x860), for phones and any window narrower than 1.1 times its height: one column with the buttons along the bottom, slightly larger text, stacked reward cards, and dialogs that use the screen's width. During a run, **Rules** and **Show info** take the places of New Game and Reset Scores along the bottom, the item bar only shows in rounds you have items for, and a run's info starts out folded behind **Show info** if it would squeeze the board. A phone held sideways gets the wide layout, which is small there.
  - **The board fills the space it has**: cells grow or shrink to fit whatever the rest of the layout leaves, with their marks, stars and tile tags to match.
  - `display/window/stretch/mode = canvas_items` with `aspect = expand` keeps the logical viewport from ever dropping below the design size, so every control stays on screen.
  - On startup the game shrinks its window to fit the desktop's **usable** area (accounting for the taskbar and the title bar) and re-centers it.

  The window is freely resizable down to a 400x500 floor. If you add rows to the layout, keep the design resolution in step with them — `tests/test_main_scene.gd` fails if the content grows taller than the design viewport, which is what stops this regressing.
- **Turn indicator**: two chips near the top of the screen showing **X** and **O**. The active player's chip lights up with a bright player-colored border, a tinted background, and a full-color letter; the inactive chip is dimmed. When the game ends both chips are dimmed. Against the computer the chips read **X (You)** and **O (CPU)** (and widen to fit).
- Directional shift arrows (▲ ▼ ◀ ▶) that slide every piece one cell in that direction; pieces sliding off the edge are removed
- **Arrow preview**: hover the mouse over an arrow you could press and the board shows where every piece would end up: the pieces are in their own colors where they'd land, with a see-through grey copy where each one is now and a grey trail between; a piece that would be lost (off the edge, into a pit or gap) gets a red skull where it goes; a Wraparound piece's trail leaves one edge and comes back in on the other. It's the real shift (`GameLogic.shift_board` with the same Wraparound and terrain the press would use), worked out again after every move, so it's right on ice, walls and bolts too. Under the **Fog** boss rule it only knows the marks you can see, so it never gives a hidden one away. Nothing shows for an arrow you can't press (none left, or the computer's turn).
- **Will it score?** In a points game, hover an empty square or an arrow (or hold a finger on it, or move the keyboard's cursor there) and the board shows what that move would score before you make it. Shapes that would pay light up in their side's color with their points, including any an arrow would hand the other side. A shape you'd finish for nothing turns grey and says why, such as *these marks already scored it*. It uses the real scoring rules, and under **Fog** only the marks you can see.
- **Board animations**: every change on the board plays out so you can follow what the rules did. Pieces slide when the board shifts (an arrow press, or a **Quake**, which shakes the board and flashes its direction first); ice slides glide further; a piece sliding off the edge fades out past it, and a Wraparound piece slides back in on the far edge as it leaves; a piece pushed into a pit or gap sinks away; a mark stamps down with a ripple; a **Gravity** mark drops down its column and lands (and one that would fall into a hole is shown falling in, which is why it can't go there); a **Closing In** wall rises out of the ground; the **Eraser** rubs a mark out; **Convert** (and the Thief's steal) turns a mark over; **Swap**'s two marks circle past each other; a **Pin** or **Anchor** bolt flashes as it goes down; **Rotate** swings the pieces round; a trap flashes and floats its +1. Changes that come together (an arrow press, then the Quake it sets off) play one after the other, and play faster if they pile up.

  The animations are only drawn: each handler changes the game first, all at once, and the board's layer (`BoardFX.gd`) then shows the change, drawing the moving pieces over cells that already hold the result. Nothing in the game waits on an animation, so the computer's thinking pause runs alongside one and the tests can check the board the moment a move is made.
- **Sound effects** *(the speaker in the bottom right corner)*: simple synthesized effects for placing, sliding, ice, falls, quakes, walls, erasing, converting and traps (no audio files: `BoardFX.gd` builds each one the first time it plays). On by default; pressing the speaker silences them and the music, with a red slash through it, and pressing it again brings back whichever of the two you had on. Your choice is remembered.
- **Per-player arrow-use limit** *(in the New Game dialog)*: a SpinBox lets you set how many times each player can click an arrow per game (default **3**). Remaining counts for each player are shown above the board. When a player runs out, the arrows disable on their turn.
- **Arrows end turn toggle** *(in the New Game dialog)*: a CheckBox (**on by default**). When enabled (default), pressing an arrow also ends the current player's turn — just like placing a piece. When disabled, a player can keep pressing arrows until they run out of uses or place a piece.
- **Online multiplayer** *(click **▶ Online play** below the board to open its controls)*: press **Host**, then **Copy link**, and send the link to a friend. It's the game's address with a room code after a `#`, like `https://skynab.github.io/Tic-Tactical/#ABC234`.
  - **Who plays:** the host is X. The first person to open the link is O, and everyone after that is an **observer**, who sees the whole game, including what happened before they arrived, but can't move. The turn indicator marks your side **"(You)"**.
  - **Without a browser:** the desktop builds can paste a link, or just the room code, and press **Join**.
  - **Who sets the rules:** only the host can open New Game, change rules or Reset Scores. The rules, win conditions, points and ★ cells are all sent to everyone else.
  - **Dropped connections:** the game pauses, says who it's waiting for, and reconnects by itself. Reloading the page puts you back in your seat too. The host's seat is kept for five minutes and the guest's for one; after that the next person to open the link plays O. If the host leaves or doesn't come back, the game ends.
  - Browsers pause a page that isn't on screen, so someone joining waits until the host's tab is in front again.
  - It needs a relay server: until `RELAY_URL` in `Multiplayer.gd` points at one, Host and Join are disabled. `relay_server/README.md` covers deploying one on a free tier.
- **Sides and who goes first** *(in the New Game dialog)*: **You play** picks X or O against the computer, and **Goes first** picks **X**, **O** or **Take turns**, which swaps after every finished game. In Notakto, where both sides place X, they read **Player 1** and **Player 2**. In a run you are always X and go first, and online the host is.
- **Undo** *(the curved arrow in the top right corner)*: takes back your last move in free play, as many times as you like, back to the start of the game. Against the computer its reply goes back too, and playing the same move again gets the same reply. Runs and online games have no undo.
- **Tutorial** *(offered the first time you play, and at the top of **How to play**)*: a four-step guided game covering shapes, ★ squares and arrows. Your own game comes back when you leave it.
- **Bigger board** *(the two arrows: above the gear on a wide screen, in the bottom right corner on a phone, or **B**)*: hides the score and gives the board all the room there is, with the shapes still showing and every button in reach. The left and right arrows move under the board. Press it again to go back. Your choice is remembered.
- **Forgiving taps**: a tap in the gap between two squares plays the nearer one, and so does a finger that lands on a square and rolls off into the gap beside it.
- **Puzzles** *(the **Puzzles** button in the New Game dialog)*: 36 positions where you're X, O never moves, and you have 2 to 4 moves to score a set number of points. Each asks for the most that can be scored, and can't be done without an arrow. **Undo** takes a move back, **Hint** points out the next move, and solved ones get a tick. Your own game comes back when you leave.
- **Daily puzzle** *(**Today's puzzle**, at the top of the puzzle list)*: a new one each day, the same for everyone, with a count of how many days in a row you've solved it. There are 120, turned or mirrored another way each time round, so it's 960 days before one comes back just as it was.
- **Achievements** *(in Settings, and on the run history screen)*: 21 badges for things like scoring three shapes in one move, beating each boss, winning a run as every character, a week of daily runs, and solving every puzzle. Runs already in your history count. Earning 3, 7, 12 and 17 of them opens new colors for the X and O marks: Meadow, Reef, Royal and Moonlight.
- **Touch and hold**: on a touch screen, holding a finger on a board with small squares shows them enlarged, clear of your hand. Slide to the square you want and lift to play there, or slide off the board to play nothing. A quick tap works as usual. You can turn it off in Settings.
- **Settings** *(the gear: above the **?** on a wide screen, beside the speaker on a phone)*: the language, the sound effects and the music, each with its own on/off switch and volume, vibration (on phones that can buzz), how fast the animations play (or **Off**, which leaves out the movement), how long the computer pauses before it moves, touch and hold, the colors of the X and O marks (see **Achievements**), a high-contrast pair that goes over them, and the tutorial. Changes take effect right away and are remembered.
- **Languages**: English and Japanese. The game follows the device's language unless you pick one in Settings, which takes effect at once. In an online game, a few notes about the last move come in the language of whoever's hosting.
- **Music**: a calm track in free play and between fights, a faster one in a run's rounds, and another for the boss. The speaker button silences it along with the sounds, and it stops while a phone or browser tab is put away.
- **Vibration**: phones buzz for your own marks, scoring, traps, quakes and pieces lost. In a browser that's Android only: iPhones don't let web pages vibrate.
- **Keyboard controls**: everything can be played without a mouse.
  - **Arrow keys** move around the board, and **Enter** or **Space** places a mark. Going past the edge lands on the arrow button there and previews its shift; **Shift** with an arrow key presses it right away.
  - **Ctrl+Z** or **U** is undo, **1** to **9** use an item, and **Escape** puts an aimed item away.
  - **N** opens New Game, **M** opens a run's map (the arrow keys and Enter pick a stop on it), **S** opens Settings, and **H** or **?** opens How to play. **Tab** reaches the other buttons.
- **Gamepad**: everything can be played with one, in the browser too. Names are as on an Xbox pad.
  - The **D-pad** or **left stick** moves around the board and **A** places a mark. Push the **right stick** to push the board.
  - **X** is undo, **Y** goes through your items and **B** puts one away. **LB** and **RB** go through the other buttons on screen.
  - **Start** opens New Game (Settings in a run), **Back** opens the run's map (How to play outside one), and pressing the right stick in makes the board bigger.
  - In a dialog, **A** and **B** are OK and Cancel, and the right stick scrolls.
- **How to play** *(the **?**, in the top left corner on a phone and above the speaker on a wide screen)*: the rules in short, for anyone new.
- **Presets** *(in the New Game dialog)*: the **Preset** dropdown at the top fills in the whole dialog with a ready-made game; each is listed with the size of its board. Change anything you like under **More options**; the dropdown then reads **Custom**. A preset never changes the opponent. They live in `GamePresets.gd`, one dictionary each.

  | Preset | Board | What's different |
  | --- | --- | --- |
  | **Classic** | 3x3, 3 in a row | The default game. |
  | **Classic 4x4** | 4x4, 4 in a row | 2x2 squares and diamonds count too; the first one made wins. |
  | **Cornered** | 4x4, 4 in a row | Four corners pays as much as a line, L shapes count, 3 bolts and 2 arrows each; first to 6. |
  | **Ice Rink** | 5x5, 4 in a row | 7 ice, 2 walls and 6 arrows each; first to 8 points. |
  | **Gold Rush** | 5x5, 4 in a row | 6 gold tiles; L and T shapes count too; first to 12. |
  | **Minefield** | 6x6, 4 in a row | 9 traps and 3 bolts; first to 10. |
  | **Wildfire** | 5x5, 4 in a row | 8 fire tiles and 4 arrows each; first to 10. |
  | **Swiss Cheese** | 6x6, 4 in a row | 4 gaps and 4 pits to push pieces into; first to 8. |
  | **Shape Hunt** | 5x5 | Lines don't count, only the L, T, X cross, ring and knight's move; first to 10. |
  | **Chaos** | 5x5, 4 in a row | Pieces wrap round the edges; 5 arrows, a Swap, a Rotate and 2 Nudges each; first to 10. |
  | **Heist** | 4x4, 4 in a row | An Eraser, a Convert, a Pin and the Anchor relic each, but only 1 arrow; first to 7. |
  | **Five in a Row** | 12x12, 5 in a row | Gomoku: no arrows, first line wins. |
  | **Notakto** | 3x3 | Both sides play X, and three in a row loses. |
  | **Notakto x3** | Three 3x3 boards | The same, but only killing the last board loses. |
- **Bonus powers** *(their own page under **More options** in the New Game dialog, or the end of the list on a phone)*: play with a run's powers outside a run. Set how many of each item everyone starts with (Eraser, Double Move, Rotate, Convert, Pin, Swap, Nudge), and switch on any of five relics that work all game (Anchor, First Strike, Momentum, Star Seeker, Wraparound). Both sides get the same, online too, and the item bar shows what's left on your turn. The computer gets the same and uses its items when one would block a threat, win, or clearly pay; the harder it plays, the less it misses. The **Chaos** and **Heist** presets are built around them. The rest of a run's relics only make sense in a run.
- **Special tiles** *(in the New Game dialog)*: set how many of each of the run's terrain tiles (wall, pit, gap, ice, gold, trap, bolt, fire; see **Terrain** above) to scatter over the board. They land somewhere new every game, and online the host's roll is shared with everyone. Walls, pits and gaps together stop at a third of the board, and the scatter always leaves at least one win condition possible; the dialog's amber note says when some won't fit. Gold and traps only change points, so they need a **Points target** round.
- **Selectable grid size** *(in the New Game dialog)*: an OptionButton lets you choose between **3x3**, **4x4**, and **MNK (custom)**.
  - 3x3 wins: rows, columns, and the two main diagonals (classic).
  - 4x4 wins: rows (4-in-a-row), columns, the two main diagonals, **any 2x2 square** of four matching marks, and **diamonds** — four matching marks in the cells directly above, below, left, and right of any single center cell. (The center cell itself is not part of the diamond — only the four surrounding cells must match.)
  - **MNK (custom)** lets you configure an **m,n,k-game** ([Wikipedia](https://en.wikipedia.org/wiki/M,n,k-game)): pick **M** = number of rows (3–12), **N** = number of columns (3–12), and **K** = in-a-row length needed to win (3–10, automatically clamped to max(M, N)). Wins are any **K matching marks in a horizontal, vertical, or diagonal line**. Classic tic-tac-toe is 3,3,3; Gomoku-style play is 12,12,5. The 4x4 preset's squares+diamonds are *not* included in MNK mode — it's strict k-in-a-row. The M/N/K spinboxes sit just below the Grid Size dropdown in the New Game dialog and are always visible; they're editable only when Grid Size is set to **MNK (custom)** and greyed out otherwise, since they only apply to that mode.
  - Each mode's win conditions above are what choosing it *seeds*, not a fixed rule: the **Win conditions** grid below the dropdown lets you tick any shape on or off for any grid size, so you can play 3x3 with diamonds or 4x4 without squares. See **Scored win conditions**.
- **Scored win conditions** *(in the New Game dialog)*: win conditions are no longer just "K in a row" — the dialog has a **Win conditions** grid where you tick which shapes count and set how many **points** each is worth. Any ticked shape is a genuine win condition: completing it can take the round on its own. Each row carries a small **diagram** showing the shape as lit cells on a miniature 3x3 board, so the conditions can be told apart without reading the descriptions; the diagram fades out when its condition isn't ticked. The diagrams are illustrative — they always draw a 3x3 so the shapes compare side by side, whatever board size or K value the game is set to.

  | Shape | Default points | What it is |
  | --- | --- | --- |
  | **K in a row** | 3 | Rows, columns, and diagonals — the classic condition. |
  | **Four corners** | 2 | All four corner squares of the board. |
  | **Side squares** | 1 | Any **N** of the non-corner border cells (N is set next to the checkbox, default 3). On a 3x3 that's any 3 of the four edge midpoints. |
  | **2x2 square** | 2 | Any 2x2 block of four matching marks. |
  | **Diamond** | 2 | Four matching marks directly above, below, left, and right of a single center cell (the center itself isn't part of it). |
  | **L shape** | 2 | Three in a line with a fourth turning the corner, in any rotation or mirror image. |
  | **T shape** | 2 | Three in a line and the cell beside the middle one, any way round. |
  | **X cross** | 3 | A cell and its four diagonal neighbors. |
  | **Ring** | 4 | The eight cells around a center. |
  | **Knight's move** | 3 | Three marks, each a chess knight's jump from the last. |

  Notes on how they score:
  - **A finished shape that pays nothing says why** in the status line, whether you placed a mark or pressed an arrow: its marks have already scored that kind of shape, it isn't one of your shapes this round (2x2 squares and diamonds count for you on the two 4x4 boards, and after that only if you've picked them up), it touches a copy that has already paid, or the Crooked Lines curse rules it out. The preview of the next round lists the shapes only the computer scores.
  - **The last five shapes pay once per separate copy.** An L that shares a cell with one you've already been paid for earns nothing, and the status line says so.
  - **Side squares pays once however many sides you hold.** Holding all four sides of a 3x3 technically completes four different 3-cell subsets, but that's one achievement, so it pays once — not four times.
  - **A longer run pays per K-window.** With K=3, a 5-in-a-row contains three distinct 3-windows and pays for each. Extending a line is rewarded rather than ignored.
  - **The same shape doesn't pay twice, but a rebuilt one does.** A shape only pays if at least one of its marks hasn't already been paid for in that kind of shape, so sliding, turning or swapping a finished one about earns nothing, wherever it ends up. Sliding marks together into a shape for the first time does pay, and once a shape that paid has been broken up, finishing it again with a **new mark** pays again. This keeps the shift arrows from becoming a points farm. Turn off **Rebuilt shapes score again** in the New Game dialog (it's on by default) and each player can score the same set of squares only **once a game**, even with all new marks; the same shape in other squares still pays, and the status line says why a rebuilt one didn't. Runs and puzzles always pay for rebuilt shapes.
  - **A full board plays on while arrows are left.** The round isn't over until no one can change the result: a side that isn't ahead and still has arrows has to press one, and a side that has none, or is ahead, is skipped. If the other side is out of arrows, opening the board up doesn't end your turn: you get first pick of the squares you cleared. When those arrows are gone, the higher score wins (points mode) or it's a draw.
  - Picking a **grid size** re-seeds the shape checkboxes to that preset's classic rule set: **4x4** switches 2x2 squares and diamonds on, **3x3** and **MNK** switch them off. You're free to tick anything back on afterwards.
  - Untick everything and **K in a row** is switched back on — an unwinnable board isn't a useful option. Same if the only ticked shape can't exist on the board (e.g. "any 5 side squares" on a 3x3, which only has four). The dialog shows an amber note whenever that's about to happen.
  - **Side squares** on a large board is a combinatorial explosion (a 12x12 board has 40 edge cells, and "any 8" of those is ~77 million shapes), so generation refuses above 20,000 combinations and the dialog warns you. Lower the count or the board size.
- **Points to win a round** *(in the New Game dialog)*: the **Ends on** dropdown chooses how a round is decided.
  - **First win condition** (default) — classic behavior: the first completed condition ends the round immediately, whatever it's worth. Point values still show in the status line but don't change the outcome.
  - **Points target** — completing a condition **banks its points and play continues**. The first player to reach the **Points** value (default 5) takes the round. A running total appears above the board (`X points: 2 / 5`), and the status line reports each payout (`X +2 Four corners`). Because play continues, one arrow shift can complete several conditions at once — all of them pay.

  Two tie-breaks apply in points mode: if a single move pushes **both** players to the target, the higher total wins and a dead-even tie goes to the player who just moved; and if the board fills with nobody at the target, whoever banked **more points** takes the round instead of it being an automatic draw (equal points is still a draw).
- **Notakto** *(**Ends on** in the New Game dialog)*: [X-only tic-tac-toe](https://en.wikipedia.org/wiki/Notakto) on one to three 3x3 boards. Both sides place X on any live board. Three in a row kills a board, which is struck through and closed, and whoever kills the last one loses. There are no ★ squares, tiles, points or powers, so the dialog closes those settings (picking another rule brings back the ones you had). Arrows are optional and start at 0: give each side some under **Arrow uses per player**, and a press slides the marks on every live board one step. Marks pushed off a board are gone, and dead boards stay put. It works hot-seat, online and against the computer. Without arrows the game is solved: with best play the first player wins on one board (only by opening in the center) and on three, and the second player on two. **Hard** plays it perfectly, so on two boards you can't beat it; **Medium** slips about a third of the time, and **Easy** only avoids losing on the spot. With arrows, Hard looks ahead as far as it has time for: to the end on a small or nearly finished game, and by judgment before that.
- **Arrow Bonus** *(in the New Game dialog)*: a dropdown labeled **"Arrow Bonus (+1 arrow on ★ squares)"** with options **Off**, **Corners**, and **Random** (default: **Corners**). In **Corners** mode, each new game spawns a small yellow ★ icon on the four corner squares of the board. In **Random** mode, every cell on the board independently has a **25% chance** of being armed with a ★ at the start of each new game (so each game gets a different pattern, which is rolled once by the host and synced to the client in online play). In either mode, the first time a player *places* (clicks) on a ★ cell, they gain **+1 arrow use** and the bonus is consumed. The bonus is only triggered by direct placement, not by pieces shifting onto an armed cell. Choose **Off** to disable ★s entirely. The dropdown is designed to take more patterns (center, edges, etc.) as they're added.

## Project Files

Inside `tictactoe/`:

- `project.godot` — Godot project config (registers the `Multiplayer` autoload)
- `Main.tscn` — Main scene with all UI nodes. The run's dialogs and the map overlay sit under its `RunMode` node; the run bar and item bar stay in the main layout with the board.
- `Main.gd` — The board and everything outside a run: placing and shifting, scoring and turns, starting a game, Undo, the computer opponent's wiring, and window sizing. Wherever a run changes how a round plays (a click, a placement, a score, the turn passing, the round ending), it calls a hook on `RunController.gd`.
- `NewGameDialog.gd` — The New Game dialog: its controls, filling them in from a preset or from a game's settings, and its warnings. Every game starts from what it's set to, a run's rounds and a host's online games included.
- `OnlinePlay.gd` — Playing over the network: hosting and joining, the messages for each move, and the snapshot of the whole game for anyone who arrives later.
- `RunController.gd` — The roguelike run mode, on the `RunMode` node: the Start Run screen and saved profile, setting up each round on `Main.gd`'s board, the result screen, saving the run, the run bar, and what relics, rivals and boss rules (Quake, Gravity, Fog, Closing In, Wildfire, Sudden Death) do in play. Its hooks (listed together near the top) do nothing outside a run, so free play and online games never touch the run code. A new rival, boss rule or item is usually a table entry in `RunState.gd` plus code here: in round setup (`_start_run_round`), in the hook for the moment it acts, or in `RunItems.gd`. It has three helpers:
  - `RunItems.gd` — The item bar: aiming an item at the board, and what each one does, in runs and in free play.
  - `RunReadout.gd` — What's in force and what each side scores: the shapes panel, the chips, Rules, How to play, and the announcement as a round starts.
  - `BetweenFights.gd` — The reward screen, the map, and its shops, events and rests.
- `HistoryDialog.gd` — The run history screen: totals and past runs, read from the profile.
- `SettingsDialog.gd` — The Settings screen: its controls, and putting the saved choices into effect.
- `TouchScroll.gd` — Lets a finger scroll a dialog from anywhere in it, checkboxes and number boxes included.
- `Keyboard.gd` — Playing without a mouse: the board's cursor and the shortcut keys. It only ever presses the game's own buttons.
- `Gamepad.gd` — Playing with a gamepad, which moves the same cursor.
- `WebApp.gd` — Moves the web version on to a new build when there is one.
- `app_icons/` — The icons for a phone's home screen and for the Mac, and `make_icons.gd`, which draws them from `icon.svg`.
- `GameLogic.gd` — Pure static helpers (win-condition generation including the run's reward shapes, per-player shape sets, corner/edge indices, winner detection, point scoring and claim tracking, board shifting (with optional wraparound) and rotating, terrain tiles (`TILE_*`: how slides, shapes and a full board work with walls, pits, gaps, ice, gold, traps and bolts), and `resolve_round`, the one rulebook that scores a position and decides the round, shared by `Main.gd` and the computer opponent). Lives here so the unit tests can exercise it without the scene tree.
- `AIPlayer.gd` — The computer opponent. Pure and stateless like `GameLogic.gd`: `choose_move` takes a snapshot of the round and returns a placement or an arrow press, which `Main.gd` plays through the same handlers a click uses. The difficulty knobs are the `PROFILES` table at the top. A big board takes seconds to think about, so the game calls `think_move`, which picks the same move but stops between candidates to let a frame be drawn (the web build has no threads). `Survey` looks a board over once so that weighing each placement only means looking again at the shapes through that cell.
- `NotaktoAI.gd` — The computer opponent for Notakto, which it solves by searching every position (or as far ahead as it can, with arrows in play). `AIPlayer.gd` hands over to it.
- `Profile.gd` — Progress between runs: your record, unlock milestones, open difficulty tiers, daily bests and last free-play setup, loaded from and saved to `user://profile.cfg`. `RunController.gd` hands its locks to each new run and passes each finished run back to it.
- `IconButton.gd` — The small picture buttons in the corners of the screen.
- `MapRoad.gd` / `MapIcon.gd` — The run map: the road and its paths, and the picture for each kind of stop. Drawn in code, like `PatternIcon.gd`.
- `RunIcon.gd` — The pictures of relics, items, curses, characters, rivals, bosses and boss rules, each a small SVG. Anything new in those tables needs one (a test checks).
- `EndlessRounds.gd` — The fights past the boss, dealt from the run's seed.
- `RunState.gd` — Roguelike-run bookkeeping (including the starting character, difficulty tier, locked content and score): the round ladder (`ROUNDS`), hearts, progress, per-round seeds, each round's terrain (`round_tiles`), the rivals and boss rules dealt to each round, your build (shapes, relics, items, curses), the reward offers, and the map: forks, elites, shop stock and prices, events, rests, and coins. No nodes or UI; `RunController.gd` owns one while a run is in progress and applies the relics and items in play.
- `Puzzles.gd` — The puzzles: each one's position, tiles, shapes, moves, goal and solution.
- `DailyPuzzles.gd` — The daily puzzles, and which day gets which.
- `PuzzleMode.gd` — Plays them on the real board: the list, the panel, hints and counting moves.
- `Achievements.gd` — What each achievement asks for and how to tell it's been earned. `AchievementsDialog.gd` lists them and announces new ones.
- `HoldZoom.gd` — The enlarged view while you hold a finger on the board.
- `ScreenLayout.gd` — Fits the game to the screen: sizes the board's cells, switches between the desktop and phone layouts, and opens dialogs at a size that fits.
- `Cell.gd` — Individual board cell button behavior, including how each terrain tile is drawn (`set_tile`), and the cover the animations lay over a cell's mark while they draw the piece moving (`set_covered`, which changes nothing else about the cell)
- `BoardFX.gd` — The board's animations, the arrow preview and the sounds: a layer over the board that plays each change after the game has already made it. Every change is a *beat* holding the board from just before it; while beats play, the marks are drawn here and the cells' own marks are covered, then the covers come off. Purely visual: it never changes the game.
- `BoardMotion.gd` — Pure and static like `GameLogic.gd`: each piece's trip when the board shifts (cell by cell, with how it ends: stays, moves, falls into a hole, goes off the edge, or wraps), a Gravity drop's fall, and Rotate's turn. It follows `GameLogic`'s rules one piece at a time so the animations and preview can draw each trip; the tests check it always ends where `GameLogic` puts the pieces.
- `Lang.gd` / `lang/` — The languages, and a translation file for each besides English; see **Translations** below.
- `Music.gd` — Fades between the music tracks as the game changes.
- `music/` — The tracks, and `make_music.gd`, which writes them from the notes in its `TRACKS` table; the commands to run after changing one are at its top.
- `Tutorial.gd` — The guided first game: its steps (`STEPS`), the panel that explains them, and which moves are open during each.
- `GamePresets.gd` — The New Game dialog's presets, as a table (`LIST`).
- `PatternIcon.gd` — Draws the small win-condition diagrams in the New Game dialog (a miniature board with the shape's cells lit). Pure `_draw()`, no child nodes.
- `SessionLink.gd` — links to online games: finding the room code in one, the page's address, and what a browser tab keeps across a reload.
- `Multiplayer.gd` — WebSocket-relay multiplayer autoload (host/join/send/receive, and reconnecting). `OnlinePlay.gd` is what uses it. Edit `RELAY_URL` at the top to point at your deployed relay.
- `tests/` — GDScript tests and the headless runner: `test_game_logic.gd` (pure board math), `test_ai.gd` (the computer opponent), `test_run_state.gd` (run rules), `test_profile.gd` (saved progress), `test_main_scene.gd` (integration tests that instantiate `Main.tscn` and play moves through it, reaching the run mode through `main.run_mode`), `run_tests.gd` (runner).
- `icon.svg` — App icon

At the repo root:

- `relay_server/` — tiny Node.js WebSocket relay used for online play. See its own README for local-run and deployment instructions.

## Translations
The English text in the code is the key to each translation: `lang/ja.po` lists every English phrase with its Japanese. Labels and buttons look plain text up by themselves. Text put together from parts goes through `Lang.t("Round %d: %s", [n, name])`, which also translates names among the parts.

- **Changing or adding text**: change the phrase in the code, then its `msgid` and `msgstr` in `lang/ja.po`. A phrase with no translation shows in English, and `test_translations_are_whole` lists any that are missing.
- **Numbers and names**: a translation writes `{0}`, `{1}`... for the English `%s` and `%d`, counted from the left, so they can come in any order.
- **Adding a language**: add its `.po` file to `lang/`, list it in `project.godot` under `internationalization`, and add it to `LANGUAGES` in `Lang.gd`.
- **The Japanese font** (`fonts/NotoSansJP-Medium-subset.otf`, free to redistribute; its license is beside it) is cut down from Noto Sans JP to kana, about 3,000 common kanji and the others `ja.po` uses. The test says if a new phrase needs a character it lacks. Its line height was lowered too, because a taller fallback font stretches every line of the game, in English as well.
- `include_text_server_data` in `project.godot` ships the rules for where Japanese lines may break. It adds about 5 MB to each build.

## Automated Builds
`.github/workflows/build.yml` exports the game on every push and pull request against `dev` (and on demand from the **Actions** tab), producing four downloadable artifacts per run:

| Artifact | Contents |
| --- | --- |
| `tic-tactical-windows` | `Tic-Tactical.exe` — a single self-contained file |
| `tic-tactical-linux` | `Tic-Tactical.x86_64` — likewise; `chmod +x` it before running |
| `tic-tactical-macos` | `Tic-Tactical.zip` with `Tic-Tactical.app` in it, for both Intel and Apple chips |
| `tic-tactical-web` | `index.html` plus the wasm/js/pck — serve the folder over HTTP |

To get a build: open the **Actions** tab, click the run you want, and download the artifact from the bottom of the run summary. This workflow publishes nothing publicly (the next two sections' do) — artifacts are visible to anyone who can see the repo, and GitHub deletes them after 14 days (`retention-days` in the workflow).

Notes on how it's set up:

- **Both desktop presets embed the `.pck` into the binary**, so each download is one file that still runs when it's the only thing someone extracts. (By default Godot writes the executable and its `.pck` side by side, and the game breaks if they're separated.)
- **The macOS build is signed without an identity**, which Apple chips insist on and which costs nothing. Opening it without a warning would take a paid Apple developer account, and sending each build to Apple to be notarized. Since it's exported on Linux, `mac-check.yml` opens it on one of GitHub's Macs after each build of `dev`. GitHub is sometimes out of Macs and cancels that, so it's kept apart: it can't fail the build or hold up a release.
- **The web build has threads disabled** (`variant/thread_support=false`). A threaded web build only boots on a page served with cross-origin isolation headers (COOP/COEP), which static hosts — GitHub Pages included — don't send. The no-threads build runs on any static file server.
- **The web build uses the Compatibility renderer.** The desktop default is Forward+, which needs Vulkan; browsers don't have it, so a web build on Forward+ would export but not start. Godot 4.6 already defaults web exports to Compatibility (`rendering/renderer/rendering_method.web`), so `project.godot` doesn't set it: the editor only saves settings that differ from the default, and removes the line if you add it. A test (`tests/test_main_scene.gd`) checks the setting still resolves to `gl_compatibility`, so a project override or a future engine default can't quietly break the web build.
- **`export_presets.cfg` is committed.** That file is normally editor-generated and often gitignored, but CI needs it — `godot --export-release` takes a preset *name*, and without the file there's no preset to name. The build workflow refers to the presets as `Windows Desktop`, `Linux`, `macOS`, and `Web`; opening Project > Export in the editor may rewrite the file, so a test (`tests/test_main_scene.gd`) asserts those four names still exist rather than letting a rename surface as a confusing CI failure.
- **The game ships its own symbol font** (`fonts/DejaVuSans.ttf`, free to redistribute; its license is beside it). Godot's built-in font has no ▲ ★ ♥ ✓, and a browser has no system fonts to borrow them from. A test checks that the font covers every symbol the game's text uses.
- **The Godot version is pinned in four places** — `GODOT_VERSION` in the three workflows and `config/features` in `project.godot` — and export templates are downloaded for that exact version, since Godot rejects mismatched templates. Bump them together. The engine download and templates (~1GB) are cached between runs.

To export the same builds locally, install the matching export templates (Editor > Manage Export Templates) and run from the repo root:

```bash
godot --headless --path tictactoe --export-release "Web" build/web/index.html
```

## Making a Release
`.github/workflows/release.yml` publishes a [GitHub release](https://github.com/skynab/Tic-Tactical/releases) when a version tag is pushed. It runs the tests, builds the game, and attaches `Tic-Tactical-<version>-windows.zip`, `Tic-Tactical-<version>-macos.zip` and `Tic-Tactical-<version>-linux.tar.gz`. If a test or a build fails, it publishes nothing.

0. Look at the latest **Mac check** in the **Actions** tab. A release doesn't wait for it; if it was cancelled, re-run it.
1. Set the new version in `config/version` in `tictactoe/project.godot`, and get that onto `dev`.
2. Tag that commit with the same version and push the tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

- The tag has to match `config/version`, or the workflow stops before building: that's the version stamped into the `.exe`.
- If you make the release on GitHub instead, that creates the tag and starts the same workflow. It adds the downloads to your release and puts how to run them below your notes.
- Otherwise, the release notes say how to run each download, then list the pull requests since the last release. Edit them on GitHub afterwards if you like.
- The Windows build isn't code-signed, so Windows may warn people the first time they run it. A Mac refuses at first: the release notes say how to allow it, in **System Settings → Privacy & Security**.
- The `.exe` takes its icon from `icon.svg`. Godot ignores `<text>` in an SVG, so draw letters as shapes.

## Play in the Browser (GitHub Pages)
`.github/workflows/pages.yml` publishes the web build at **https://skynab.github.io/Tic-Tactical/** on every push to `dev`, or on demand (**Actions** → **Deploy to GitHub Pages** → **Run workflow**). It runs the unit tests first, so a push that breaks them leaves the last good version up.

**One-time setup:** in the repo's **Settings → Pages**, set **Source** to **GitHub Actions**. Until then the workflow fails at "Check Pages is turned on".

- **Installing it on a phone**: open the page, then choose **Install app** or **Add to Home screen** from Chrome's menu on Android, or **Share → Add to Home Screen** in Safari on an iPhone. It gets an icon, fills the screen, and once it has been opened twice with a connection it starts without one. A computer's Chrome or Edge can install it too, from the address bar.
- **Updates**: a browser that has been here before starts the version it kept, and fetches a new one meanwhile. That one starts on the next visit, so a deploy can take two visits to show.
- The page is public. Run progress is saved in each player's own browser, so clearing site data clears it.
- The first visit downloads the Godot engine (about 38 MB before compression).
- Online play needs a relay with a `wss://` address: browsers block plain `ws://` from an `https://` page. See `relay_server/README.md`.

## Running Tests
Five suites run from the same headless runner:

- **`test_game_logic.gd`** — the pure board math in `GameLogic.gd`: win-line generation for every grid mode, corner and edge indices, winner detection (row/column/diagonal/draw/in-progress plus the 4x4 square and diamond cases), scored-pattern construction, the combinatorics behind "any N side squares", and the claim bookkeeping that stops a shape from paying twice. Also board shifting (including wraparound) and rotating, `resolve_round` (banking, targets, tie-breaks, full-board verdicts), the reward shapes (every orientation counted, paying once per round, and the Knight's move's jumps), and per-player shapes completing only for their owner. Plus terrain: slides against walls, into pits and gaps, across ice and around bolts, Wraparound needing room on the far edge, shapes dropped or paid extra by the terrain, a full board ignoring closed cells, and Rotate losing pieces turned onto closed cells. And the helpers rivals and boss rules use: mirror cells, Gravity drops and landing cells, telling diagonal lines apart, and dropping the shapes a newly risen wall blocks. Plus `BoardMotion.gd`, the trips the animations and arrow preview draw: on hundreds of random boards and terrain, in every direction, with and without Wraparound, the trips end exactly where `shift_board` puts the pieces (and Gravity drops where `drop_cell` says, Rotate where `rotate_board` says), along with what a trip records for ice, pits, the edge, walls, bolts and Wraparound.
- **`test_ai.gd`** — the computer opponent: every level takes an immediate win, Medium and Hard always stop an immediate loss (by blocking or by shifting the threat away), it presses an arrow when only an arrow wins, it never offers an illegal move, the same seed gives the same move, big boards are pruned, Hard beats Easy over a fixed set of games, it ignores shapes only the other side scores (while still blocking the ones that matter), and it simulates Wraparound. On terrain it never plays a closed cell, stays off a trap that would hand you the round (and off traps generally when nothing's at stake), and slides pieces into pits in its look-ahead. Under Gravity it only plays resting cells and ignores floating threats; as the Thief it steals its way out of a fork but keeps the steal otherwise; and the Shifter's cheaper arrows score as cheaper.
- **`test_run_state.gd`** — the run rules: winning advances, losing costs a heart and replays, draws are free, running out of hearts ends the run, round seeds are stable and distinct, seed parsing, a sanity check that every round in the ladder can be set up and won, and the build: starting with lines only, every reward shape having a name, points and a card diagram that really is that shape, three distinct seeded offers after a win (none after a loss or the final win), offers never repeating what you hold, taking each kind of reward, heart caps, the Lucky Charm, each side's shape values, the Quiver, and spending items. And terrain: maps and scatters laid out correctly, seeded, fresh on replays, summarized in round previews, and a check that every round's terrain (over 20 seeds) still leaves both sides something to score. Rivals and boss rules: dealt to the right rounds without repeats, seeded, named in previews, the Shifter's numbers, and the Copycat copying only your newest shape at its base value. Curses and cursed bargains (only from the third reward screen, bringing both rewards and the curse). And the map and economy: the road's layout (forks, sizes, an elite where promised, no repeated events, seeded), coins on a win, loss damage by margin, picking and leaving stops, elites (double coins, two picks, no replay after a loss), shops (stock, prices, buying, healing and curse lifts when they apply), every event's choices, and rests.
- **`test_profile.gd`** — saved progress: a fresh profile's locks, saving and loading, a missing or unreadable file being treated as fresh, each milestone, tiers climbing one at a time (and stopping at the top), daily bests, and that the tests are using a throwaway profile rather than yours.
- **`test_main_scene.gd`** — integration tests that instantiate `Main.tscn` and play moves through it. These cover the things pure functions can't see: that every node path in the scene/script wiring resolves, that the run's layer over the board lets clicks through to it, that classic and points modes reach the right verdicts, that shifting can't farm the same line repeatedly, that New Game clears banked points, and that the New Game dialog is still big enough for the controls it holds. Also the board animations and arrow preview: a shift has already changed the board and the cells when its animation starts, playing the animations out changes nothing (board, turn, arrows) and uncovers every cell, a covered cell keeps its text, color and state, New Game drops what was playing, hovering an arrow previews exactly what `shift_board` gives (following the board after a move, with Wraparound and terrain, and only for an arrow you could press), Fog keeps hidden marks out of the preview, every boss rule and item queues its animation after the state has changed, and the Sound button and every synthesized sound. Also the computer opponent in the real scene (it replies, blocks, ignores your clicks on its turn, and switches off when you connect online; you can play either side and choose who starts), Undo (every kind of move, one at a time, and none in runs or online), the tutorial from start to finish (and your own game coming back after it) and the run flow end to end: setting up each round, hearts, the result screens, restoring free play, the same seed arming the same ★ cells, the layout fitting with the run bar showing, and a whole run round played to a finish. And the build in play: each side scoring its own shapes, the reward screen (fits, and a taken shape scores next round), every relic's effect (Head Start, Quiver, First Strike, Momentum, Wraparound, Star Seeker, Lucky Charm), every item (Eraser and Convert targeting, Double Move, Rotate), items locked on the computer's turn, and the layout fitting with a full build. And terrain in play: free play stays plain, the Donut's hole (not drawn, not playable, no shapes through it), gold paying extra, traps going off once, ice/pit/wall slides on a real board, the computer never playing a closed cell on the boss board, terrain clearing after a run, and the layout fitting with every tile explained. And each rival, boss rule and curse in a real round (the Mirror copying and blocking, the Hoarder's head start, a steal, the Twins' extra mark, the Shifter's arrows, the Copycat's copied shape, the Banker taking coins (and only when it scores), Gravity drops, Fog hiding and lifting, the Quake countdown, Closing In raising a wall on the edge and dropping the shapes through it, Sudden Death ending on the first shape, Crooked Lines and Rival's Edge). And the map: it comes up after a reward with only that fork's stops clickable, the Map button shows it just to look, shop / event / rest screens work end to end, elites (Hard, higher target, rival, two picks) and an elite loss moving on, a blowout costing the most hearts, and the map fitting the screen. And progress between runs: the Start Run screen with a fresh profile (one character, one tier, what's left to unlock), the daily option (today's seed, everything unlocked), a started run being saved, a finished run's score and unlocks reaching the end screen and surviving a restart, picking an unlocked character and tier, and the Start Run screen fitting.

To run them locally (from the repo root):

```
godot --headless --path tictactoe --script res://tests/run_tests.gd
```

The runner exits with status 0 on success and 1 on any failure. Every pull request is automatically checked by the GitHub Actions workflow at `.github/workflows/tests.yml`, which downloads the headless Godot binary and runs the same command.

One wrinkle worth knowing if you edit the tests: Godot exits **0** when a `--script` file fails to *parse*, because it never gets as far as running anything. The runner checks each suite script with `can_instantiate()` before using it, and the CI step additionally requires the `All tests passed.` line in the output — so a syntax error in a test file fails the build instead of sailing through green. The runner also checks that every one of the **game's** scripts compiles before running any suite: a game script with a parse error still loads (broken), and the scene tests would then hit runtime errors that abort each test without recording a failure, so a broken `Main.gd` could otherwise end in "All tests passed."

The tests finish runs, and the game saves finished runs to your profile, so the runner points the profile at a throwaway `user://test_profile.cfg` (cleared before and after) instead of your real one. The scene suite refuses to run at all if that redirect is missing, rather than write to your progress.

## Finding Puzzles
`tests/find_puzzles.gd` deals random positions and plays out every line of moves from each, by the game's own rules. It prints the ones whose best score takes an arrow and every move, and comes from only one set of moves, ready to paste into `DailyPuzzles.gd` (or, with a name, `Puzzles.gd`). From the repo root:

```
godot --headless --path tictactoe --script res://tests/find_puzzles.gd -- --count=10 --seed=1
```

The options are at the top of the script.

## Checking the Balance
`tests/simulate_runs.gd` plays whole runs through the real game and reports how often they're won, with a table each for rounds, bosses, boss rules, rivals and elites. It only measures; the numbers to tune are in `RunState.gd` and `EndlessRounds.gd`. From the repo root:

```
godot --headless --path tictactoe --script res://tests/simulate_runs.gd -- --runs=100 --player=all
```

| Option | What it does |
| --- | --- |
| `--runs=N` | Runs for each line-up (default 20). |
| `--player=LIST` | Who plays: `careless` (the Easy computer's moves), `casual` (Easy or Medium at random each turn), `reasonable` (Medium, the default), `strong` (Hard), or `all`. |
| `--character=LIST`, `--tier=LIST` | Characters by id and tiers 0 to 5, or `all` (default `novice` and 0). Every combination is a line-up of its own. |
| `--elites=take` | Fight elites when at least half healthy. They're skipped otherwise. |
| `--unlocks=none` | Only what a new player has. Everything is unlocked otherwise. |
| `--endless` | Keep going past the boss until the hearts run out (or 40 more wins), and report how far that gets. |
| `--seed=N` | The first run's seed (default 1); the rest count up from it. |
| `--jobs=N` | How many copies of the game play at once (default: one fewer than your computer's cores). |
| `--log` | Also print a line for each run. |

- **Comparing two versions**: the same command always plays the same seeds and gives the same answer, so run it before and after a change.
- **How sure it is**: each rate comes with its 95% range. With 100 runs that's about 10 points either way, so small differences need more runs.
- **The stand-ins aren't people**: they all pick rewards, stops and shopping by the same simple rules (under "Between fights" in the script), and they don't plan around relics. Trust the comparisons more than the exact rates.
- It uses a throwaway save, so your own progress is safe.
