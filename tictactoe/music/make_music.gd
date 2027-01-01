extends SceneTree

# Writes the game's music: the .wav files beside this script, from the scores in
# TRACKS. Only needed after changing a score or an instrument:
#
#   godot --headless --path tictactoe --script res://music/make_music.gd
#   godot --headless --path tictactoe --import --quit
#
# Every track is a loop. A note still ringing at the end carries over into the
# start, so there's no seam. Music.gd plays them.

const RATE := 22050
# How loud each track's loudest moment is.
const PEAK := 0.7

# Each track:
#   bpm    — beats a minute; a bar is 4 beats
#   chords — one a bar, as MIDI notes, lowest first
#   tune   — one string a bar, 8 half beats each: a note's place in SCALE
#            (0 to 9), or "." to leave it be
#   scale  — what the tune's digits stand for, as MIDI notes
#   parts  — which instruments play (see _render)
const TRACKS := {
	# Free play, and between fights: slow and open.
	"calm": {
		"bpm": 76.0,
		"chords": [
			[48, 55, 59, 64], [45, 55, 60, 64], [41, 52, 57, 60], [43, 50, 57, 59],
			[48, 55, 59, 64], [40, 50, 55, 59], [41, 52, 57, 60], [43, 53, 57, 62],
			[45, 52, 55, 60], [41, 52, 57, 60], [48, 55, 59, 64], [43, 50, 57, 59],
			[45, 52, 55, 60], [38, 53, 57, 60], [41, 52, 57, 60], [43, 53, 57, 62]],
		"scale": [67, 69, 72, 74, 76, 79, 81, 84, 86, 88],
		"tune": [
			"4.....2.", "........", "3...2...", "1.......",
			"4.....5.", "........", "3...2.1.", "0.......",
			"2...3.4.", "....5...", "4.......", "....3.1.",
			"2...3.4.", "6.....5.", "4...2...", "3......."],
		"parts": ["pad", "pluck", "tune"],
	},
	# A run's fights: a steady pulse in a minor key.
	"fight": {
		"bpm": 100.0,
		"chords": [
			[38, 53, 57, 62], [38, 53, 57, 60], [34, 53, 58, 62], [36, 52, 55, 60],
			[38, 53, 57, 62], [41, 53, 57, 60], [43, 50, 58, 62], [45, 52, 55, 61],
			[34, 53, 58, 62], [36, 52, 55, 60], [38, 53, 57, 62], [38, 53, 57, 60],
			[43, 50, 58, 62], [34, 53, 58, 62], [45, 52, 57, 62], [45, 52, 57, 61]],
		"scale": [62, 65, 67, 69, 72, 74, 77, 79, 81, 84],
		"tune": [
			"........", "3...4.3.", "........", "2...1...",
			"........", "3...4.5.", "..4.3...", "........",
			"5.....4.", "..3.2...", "3.......", "........",
			"5.....6.", "..5.4...", "3.......", "........"],
		"parts": ["pad", "arp", "bass", "hat", "tune"],
	},
	# The boss: faster and lower, with a drum.
	"boss": {
		"bpm": 118.0,
		"chords": [
			[40, 52, 55, 59], [40, 52, 55, 59], [36, 52, 55, 60], [38, 54, 57, 62],
			[40, 52, 55, 59], [40, 52, 55, 59], [45, 52, 57, 60], [35, 51, 54, 59],
			[36, 52, 55, 60], [38, 54, 57, 62], [40, 52, 55, 59], [43, 50, 55, 59],
			[45, 52, 57, 60], [36, 52, 55, 60], [35, 52, 54, 59], [35, 51, 54, 59]],
		"scale": [59, 64, 66, 67, 71, 74, 76, 78, 79, 83],
		"tune": [
			"1.....3.", "..2.1...", "3.....4.", "..2.....",
			"1.....3.", "..4.3...", "6.....4.", "7.......",
			"6...4.3.", "5...4.2.", "3.......", "........",
			"6...4.6.", "8...6...", "4.......", "2......."],
		"parts": ["pad", "arp", "bass", "hat", "drum", "tune"],
	},
}

var _mix := PackedFloat32Array()
var _noise := RandomNumberGenerator.new()

func _initialize() -> void:
	for id in TRACKS:
		_render(TRACKS[id])
		_write("res://music/%s.wav" % id)
	quit()

func _render(track: Dictionary) -> void:
	_noise.seed = 1
	var beat := 60.0 / float(track["bpm"])
	var chords: Array = track["chords"]
	var parts: Array = track["parts"]
	_mix = PackedFloat32Array()
	_mix.resize(int(chords.size() * 4 * beat * RATE))
	for bar in range(chords.size()):
		var at := bar * 4 * beat
		var chord: Array = chords[bar]
		if parts.has("pad"):
			for note in chord:
				# Two a hair apart, for a slow shimmer.
				for detune in [-0.05, 0.05]:
					_note(at, 4.6 * beat, note + detune, 0.05, [1.0, 0.25, 0.08], 0.9 * beat, 0.0)
		if parts.has("pluck"):
			# Up the chord and part way back.
			var order: Array = [0, 1, 2, 3, 2, 1]
			for n in range(order.size()):
				_note(at + n * 0.5 * beat, 1.6, int(chord[order[n]]) + 12, 0.075, [1.0, 0.35, 0.1], 0.006, 3.0)
		if parts.has("arp"):
			for n in range(8):
				_note(at + n * 0.5 * beat, 0.7, int(chord[1 + [0, 1, 2, 1][n % 4]]) + 12,
					0.07 if n % 4 == 0 else 0.05, [1.0, 0.4, 0.2, 0.1], 0.004, 6.0)
		if parts.has("bass"):
			for n in [0, 3, 4, 6]:
				_note(at + n * 0.5 * beat, 0.8 * beat, int(chord[0]), 0.17, [1.0, 0.5, 0.2], 0.01, 2.5)
		if parts.has("drum"):
			for n in [0, 4, 7]:
				_drum(at + n * 0.5 * beat, 0.4)
		if parts.has("hat"):
			for n in range(4):
				_hat(at + (n + 0.5) * beat, 0.05)
		var tune: String = track["tune"][bar]
		for n in range(tune.length()):
			if tune[n] != ".":
				_note(at + n * 0.5 * beat, 2.2, int(track["scale"][int(tune[n])]), 0.12, [1.0, 0.15, 0.2, 0.04], 0.012, 2.0)

# Mix in a note: `harmonics` are the strengths of its overtones, it swells for
# `attack` seconds, and dies away at `decay` (0 holds it, then lets it go).
func _note(at: float, dur: float, midi: float, vol: float, harmonics: Array, attack: float, decay: float) -> void:
	var step := TAU * 440.0 * pow(2.0, (midi - 69.0) / 12.0) / RATE
	var first := int(at * RATE)
	var n := int(dur * RATE)
	# Every note ends in silence, so none ends in a click.
	var fall := attack if decay == 0.0 else 0.05
	for k in range(n):
		var time := float(k) / RATE
		var env := minf(1.0, time / attack) * minf(1.0, (dur - time) / fall) * exp(-decay * time)
		var s := 0.0
		for h in range(harmonics.size()):
			s += float(harmonics[h]) * sin(step * (h + 1) * k)
		_mix[(first + k) % _mix.size()] += s * env * vol

func _drum(at: float, vol: float) -> void:
	var first := int(at * RATE)
	var phase := 0.0
	for k in range(int(0.3 * RATE)):
		var time := float(k) / RATE
		phase += TAU * (48.0 + 70.0 * exp(-30.0 * time)) / RATE
		_mix[(first + k) % _mix.size()] += sin(phase) * exp(-12.0 * time) * (1.0 - time / 0.3) * vol

func _hat(at: float, vol: float) -> void:
	var first := int(at * RATE)
	var last := 0.0
	for k in range(int(0.06 * RATE)):
		var hiss := _noise.randf_range(-1.0, 1.0)
		# The difference between neighbors leaves only the high end.
		_mix[(first + k) % _mix.size()] += (hiss - last) * exp(-70.0 * k / RATE) * (1.0 - k / (0.06 * RATE)) * vol
		last = hiss

func _write(path: String) -> void:
	var peak := 0.0
	var power := 0.0
	for s in _mix:
		peak = maxf(peak, absf(s))
	var data := PackedByteArray()
	data.resize(_mix.size() * 2)
	for k in range(_mix.size()):
		var s := _mix[k] / peak * PEAK
		power += s * s
		data.encode_s16(k * 2, int(s * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	wav.save_to_wav(path)
	print("%s: %.1f seconds, average level %.3f, step over the loop %.4f (largest anywhere %.4f)" % [
		path, float(_mix.size()) / RATE, sqrt(power / _mix.size()),
		absf(_mix[0] - _mix[-1]) / peak * PEAK, _largest_step() / peak * PEAK])

func _largest_step() -> float:
	var most := 0.0
	for k in range(1, _mix.size()):
		most = maxf(most, absf(_mix[k] - _mix[k - 1]))
	return most
