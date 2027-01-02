extends SceneTree

# Headless test runner. Invoked by CI via:
#   godot --headless --path <project_dir> --script res://tests/run_tests.gd
#
# Returns exit code 0 on success, 1 on any failure — that's what GitHub
# Actions checks to turn the workflow red or green. Note that a *parse* error
# in this file makes Godot exit 0 without running anything, so the CI step
# also greps for the success line; see .github/workflows/tests.yml.
#
# Runs five suites:
#   - test_game_logic.gd  — pure static board math, no scene tree needed.
#   - test_ai.gd          — the computer opponent's move choices, also pure.
#   - test_run_state.gd   — the roguelike run's rules and seeds, also pure.
#   - test_profile.gd     — saved progress between runs: unlocks, tiers, bests.
#   - test_main_scene.gd  — instantiates Main.tscn and plays moves through it,
#                           which is what catches scene/script wiring breaks.

# The game's own scripts. Each must compile before any suite runs: a script
# with a parse error still loads (as a broken resource), and the scene suite
# would then hit runtime errors that abort each test without recording a
# failure — so a broken Main.gd could otherwise end in "All tests passed."
const GAME_SCRIPTS := [
	"res://GameLogic.gd",
	"res://AIPlayer.gd",
	"res://NotaktoAI.gd",
	"res://RunState.gd",
	"res://EndlessRounds.gd",
	"res://Profile.gd",
	"res://Cell.gd",
	"res://PatternIcon.gd",
	"res://IconButton.gd",
	"res://MapIcon.gd",
	"res://MapRoad.gd",
	"res://SessionLink.gd",
	"res://Multiplayer.gd",
	"res://BoardMotion.gd",
	"res://BoardFX.gd",
	"res://Music.gd",
	"res://Lang.gd",
	"res://RunController.gd",
	"res://RunItems.gd",
	"res://RunReadout.gd",
	"res://BetweenFights.gd",
	"res://NewGameDialog.gd",
	"res://OnlinePlay.gd",
	"res://ScreenLayout.gd",
	"res://GamePresets.gd",
	"res://Tutorial.gd",
	"res://Puzzles.gd",
	"res://DailyPuzzles.gd",
	"res://PuzzleMode.gd",
	"res://Keyboard.gd",
	"res://Gamepad.gd",
	"res://WebApp.gd",
	"res://Achievements.gd",
	"res://AchievementsDialog.gd",
	"res://Main.gd",
]

# The tests play whole runs, and a finished run is saved to the player's
# profile. Point the profile at a throwaway file instead, cleared before and
# after, so running the tests never touches anyone's real progress.
const TEST_PROFILE := "user://test_profile.cfg"

func _initialize() -> void:
	print("Running unit tests...")
	Engine.set_meta("tictactical_profile_path", TEST_PROFILE)
	_clear_test_profile()

func _clear_test_profile() -> void:
	if FileAccess.file_exists(TEST_PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PROFILE))
	Profile.open(TEST_PROFILE).clear_run()

# The suites run on the first idle frame rather than in _initialize: during
# initialization the SceneTree's root window is not yet inside the tree, so
# nodes added to it don't get _ready called until later — and the scene suite
# depends on _ready having run. Returning true ends the main loop.
func _process(_delta: float) -> bool:
	var failures: Array = []

	for path in GAME_SCRIPTS:
		var script: Variant = load(path)
		if script == null or not (script is GDScript) or not script.can_instantiate():
			printerr("%s doesn't compile — see the parse error above." % path)
			quit(1)
			return true

	for suite in [
			{"path": "res://tests/test_game_logic.gd", "needs_root": false},
			{"path": "res://tests/test_ai.gd", "needs_root": false},
			{"path": "res://tests/test_run_state.gd", "needs_root": false},
			{"path": "res://tests/test_profile.gd", "needs_root": false},
			{"path": "res://tests/test_main_scene.gd", "needs_root": true}]:
		var result: Variant = _run_suite(String(suite["path"]), bool(suite["needs_root"]))
		if result == null:
			quit(1)
			return true
		failures.append_array(result)

	_clear_test_profile()
	if failures.is_empty():
		print("All tests passed.")
		quit(0)
	else:
		printerr("%d test failure(s):" % failures.size())
		for msg in failures:
			printerr("  - %s" % msg)
		quit(1)
	return true

# Load one test script and run it. Returns its failure list, or null when the
# script itself couldn't be loaded (already reported). `needs_root` picks which
# run_all signature to call.
#
# The can_instantiate check matters: a GDScript with a parse error still loads
# to a non-null object, and calling new() on it raises a runtime error that
# aborts this frame before quit() runs — which is how a broken test file ends
# up exiting 0. Checking first turns that into a clean reported failure.
func _run_suite(path: String, needs_root: bool) -> Variant:
	var script: Variant = load(path)
	if script == null:
		printerr("Could not load %s" % path)
		return null
	if not (script is GDScript) or not script.can_instantiate():
		printerr("Could not instantiate %s — parse error in the test script?" % path)
		return null
	var runner: Variant = script.new()
	if runner == null:
		printerr("Instantiating %s returned null" % path)
		return null
	if needs_root:
		return runner.run_all(root)
	return runner.run_all()
