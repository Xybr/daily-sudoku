class_name Synth
extends RefCounted
## The game's sounds, synthesised in code into AudioStreamWAV (no audio
## files). Pure: no nodes, no audio server, so it runs (and is tested)
## headless. Feedback plays them.
##
## Every sound is mono 16-bit PCM at MIX_RATE, short, with a few-millisecond
## attack and a decay that ends in silence (no click at either end). It is
## normalised, then scaled to its own GAIN (the mix: the tap quietest, the
## fanfare loudest), so even the three loudest at once (Feedback's
## MAX_VOICES) stay clear of clipping at the player's volume.
##
## stream() builds each sound once and keeps it (static, shared by every
## Feedback); length_msec() reads the kept stream, so nothing is ever
## synthesised at play time.

enum Sound { TAP, PLACE, MISTAKE, HINT, ERASE, FANFARE }

const MIX_RATE: int = 22050
## Peak amplitude of each sound after normalising (fraction of full scale),
## index = Sound.
const GAIN: Array[float] = [0.25, 0.4, 0.55, 0.45, 0.35, 0.6]
## Linear attack at the start of every note (avoids a click).
const ATTACK_SECONDS: float = 0.004
## Notes of the solve fanfare (C5 E5 G5 C6): played one by one FANFARE_STEP
## apart, then together as a held chord (FANFARE_CHORD_DECAY).
const FANFARE_NOTES: Array[float] = [523.25, 659.25, 783.99, 1046.5]
const FANFARE_STEP: float = 0.11
const FANFARE_CHORD_DECAY: float = 0.45
const FANFARE_CHORD_SECONDS: float = 0.95
## PLACE is pitched by digit (Feedback sets pitch_scale): A minor pentatonic
## steps around the root, in semitones, for digits 1-9 (cycling), so a run
## of placements doesn't repeat one note.
const PLACE_SEMITONES: Array[int] = [-5, -2, 0, 2, 5]

static var _streams: Dictionary = {}
static var _lengths: Dictionary = {}


## The stream of `kind` (built on first use, then shared).
static func stream(kind: Sound) -> AudioStreamWAV:
	if not _streams.has(kind):
		var s: AudioStreamWAV = to_stream(samples(kind))
		_streams[kind] = s
		_lengths[kind] = roundi((s.data.size() >> 1) * 1000.0 / MIX_RATE)
	return _streams[kind]


## Length of `kind` in milliseconds (at pitch 1).
static func length_msec(kind: Sound) -> int:
	stream(kind)
	return _lengths[kind]


## A new stream of `kind` (tests; the game uses stream()).
static func make(kind: Sound) -> AudioStreamWAV:
	return to_stream(samples(kind))


## The pitch scale of PLACE for digit `d` (1-9).
static func place_pitch(d: int) -> float:
	return pow(2.0, PLACE_SEMITONES[posmod(d - 1, PLACE_SEMITONES.size())] / 12.0)


## The raw samples of `kind` (-1..1), normalised to GAIN[kind].
static func samples(kind: Sound) -> PackedFloat32Array:
	var out: PackedFloat32Array
	match kind:
		Sound.TAP:
			out = _buffer(0.05)
			_tone(out, 0.0, 0.05, 1320.0, 1320.0, 0.022, 0.0)
		Sound.PLACE:
			out = _buffer(0.12)
			_tone(out, 0.0, 0.12, 880.0, 880.0, 0.045, 0.25)
		Sound.MISTAKE:
			# Low enough to sound "wrong", high and rich enough for a phone
			# speaker.
			out = _buffer(0.22)
			_tone(out, 0.0, 0.22, 330.0, 262.0, 0.1, 0.6, 0.25)
		Sound.HINT:
			out = _buffer(0.3)
			_tone(out, 0.0, 0.16, 659.25, 659.25, 0.06, 0.15)
			_tone(out, 0.09, 0.21, 987.77, 987.77, 0.08, 0.15)
		Sound.ERASE:
			out = _buffer(0.09)
			_tone(out, 0.0, 0.09, 700.0, 430.0, 0.035, 0.1)
		Sound.FANFARE:
			var chord_at: float = FANFARE_STEP * (FANFARE_NOTES.size() - 1)
			out = _buffer(chord_at + FANFARE_CHORD_SECONDS)
			for i in FANFARE_NOTES.size() - 1:
				var f: float = FANFARE_NOTES[i]
				_tone(out, FANFARE_STEP * i, 0.3, f, f, 0.09, 0.2)
			for f: float in FANFARE_NOTES:  # the held C major chord
				_tone(out, chord_at, FANFARE_CHORD_SECONDS, f, f, FANFARE_CHORD_DECAY, 0.2)
	_normalise(out, GAIN[kind])
	return out


## 16-bit mono PCM stream of `data` (-1..1; clamped).
static func to_stream(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(roundf(clampf(data[i], -1.0, 1.0) * 32767.0)))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = MIX_RATE
	s.stereo = false
	s.data = bytes
	return s


## The 16-bit samples of a stream made by to_stream() (for tests).
static func pcm(s: AudioStreamWAV) -> PackedInt32Array:
	var out := PackedInt32Array()
	var bytes: PackedByteArray = s.data
	out.resize(bytes.size() >> 1)
	for i in out.size():
		out[i] = bytes.decode_s16(i * 2)
	return out


static func _buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(ceilf(seconds * MIX_RATE)))
	return b


## Add a note to `out`: from `start` for `length` seconds, the pitch gliding
## from `f0` to `f1` Hz, an exponential decay with time constant `decay`
## seconds, and `h2` / `h3` of the second and third harmonics. The last 15%
## fades linearly to zero so the note ends in silence.
static func _tone(out: PackedFloat32Array, start: float, length: float, f0: float, f1: float, decay: float,
		h2: float, h3: float = 0.0) -> void:
	var first: int = int(start * MIX_RATE)
	var n: int = mini(int(length * MIX_RATE), out.size() - first)
	var phase: float = 0.0
	for k in n:
		var t: float = float(k) / MIX_RATE
		var x: float = float(k) / maxf(1.0, n - 1)
		phase += TAU * lerpf(f0, f1, x) / MIX_RATE
		var env: float = minf(1.0, t / ATTACK_SECONDS) * exp(-t / decay)
		if x > 0.85:
			env *= (1.0 - x) / 0.15
		out[first + k] += env * (sin(phase) + h2 * sin(phase * 2.0) + h3 * sin(phase * 3.0))


static func _normalise(out: PackedFloat32Array, peak_to: float) -> void:
	var peak: float = 0.0
	for v in out:
		peak = maxf(peak, absf(v))
	if peak <= 0.0:
		return
	var k: float = peak_to / peak
	for i in out.size():
		out[i] *= k
