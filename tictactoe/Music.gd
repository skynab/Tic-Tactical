class_name Music
extends Node

# The background music. It watches the game and fades to the track that suits:
# "calm" in free play and between fights, "fight" in a run's rounds and "boss"
# for the last one. The tracks are loops written by music/make_music.gd.

const TRACKS := {
	"calm": "res://music/calm.wav",
	"fight": "res://music/fight.wav",
	"boss": "res://music/boss.wav",
}
# Seconds to fade from one track to the next.
const FADE := 1.6
# The music sits under the game's sounds.
const LEVEL_DB := -14.0

var main: Main
# From the Settings screen, and the speaker button, which silences everything.
var on := true
var volume := 1.0
var muted := false
# The track that suits the game now, playing or not.
var track := ""
var _can_play := true
# Track -> its player, made when it's first wanted; how far each is faded up,
# 0 to 1; and where one that faded out picks up again.
var _players: Dictionary = {}
var _levels: Dictionary = {}
var _places: Dictionary = {}

func setup(board_owner: Main) -> void:
	main = board_owner
	# Nothing plays in a headless run (the tests).
	_can_play = DisplayServer.get_name() != "headless"

func is_wanted() -> bool:
	return on and not muted and volume > 0.0

# Which track the game calls for.
func pick() -> String:
	var run_mode: RunController = main.run_mode
	if run_mode.run == null or run_mode.is_between_fights():
		return "calm"
	return "boss" if run_mode.boss_rule != "" else "fight"

func _process(delta: float) -> void:
	track = pick()
	if not _can_play:
		return
	if is_wanted() and not _players.has(track):
		var player := AudioStreamPlayer.new()
		player.stream = load(TRACKS[track])
		add_child(player)
		_players[track] = player
		_levels[track] = 0.0
	for id in _players:
		var player: AudioStreamPlayer = _players[id]
		_levels[id] = move_toward(_levels[id], 1.0 if id == track and is_wanted() else 0.0, delta / FADE)
		if _levels[id] <= 0.0:
			if player.playing:
				_places[id] = player.get_playback_position()
				player.stop()
			continue
		player.volume_db = LEVEL_DB + linear_to_db(_levels[id] * maxf(volume, 0.01))
		if not player.playing:
			player.play(_places.get(id, 0.0))

# A phone, or a browser tab, that's put away goes quiet.
func _notification(what: int) -> void:
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_hold(true)
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_hold(false)

func _hold(held: bool) -> void:
	for id in _players:
		_players[id].stream_paused = held
