class_name Feedback
extends Node
## Sound and haptics (Stage 10). Main owns one, made before the screens; it
## registers itself as Feedback.instance, so views reach it through the
## static cue_*() helpers, which do nothing (and return false) when there
## is none (a screen tested on its own). Never touches a game or its clock.
##
## Instances: the one that entered the tree last is `instance`; when it
## leaves, the most recent earlier one still in the tree takes over (two
## Mains in one tree only happen in tests).
##
## Sound: the Synth sounds (built once, shared), one AudioStreamPlayer per
## sound (a repeat restarts its own voice instead of stacking), at most
## MAX_VOICES different sounds at once (more are skipped; the fanfare stops
## the others), a sound restarted within MIN_RETRIGGER_MSEC is skipped (held
## keys), every voice at VOLUME_DB. PLACE is pitched by digit
## (Synth.place_pitch) so runs of placements don't tire. Off when
## `sound_enabled` is false (Settings).
##
## Haptics: Input.vibrate_handheld, only on phones and tablets (`mobile_fn`,
## OS.has_feature("mobile")) and only when `vibration_enabled` (Settings): a
## tick for a button tap, a light pulse for a placed digit, a stronger one
## for a mistake, and a pattern on a solve, its pulses on the fanfare's
## notes. On iOS (`ios_fn`) only the mistake and the solve vibrate: iPhones
## without Core Haptics turn every pulse into a long buzz. Android needs the
## VIBRATE permission (export preset); iOS needs none. Going to the
## background (or losing focus) stops the pattern and every voice.
##
## Test seams: mobile_fn, ios_fn, vibrate_fn (duration_ms: int, amplitude:
## float), now_fn (msec; the solve pattern is timed by it: flush_pattern()
## sends the pulses that are due, _process calls it every frame);
## `played` and `pulses` log the last LOG_LIMIT sounds started and pulses
## sent.

enum Haptic { TAP, PLACE, MISTAKE, SOLVE }

## Volume of every voice; Synth.GAIN sets the mix between the sounds.
const VOLUME_DB: float = -10.0
## Different sounds playing at once, at most.
const MAX_VOICES: int = 3
## The same sound again within this many ms is skipped.
const MIN_RETRIGGER_MSEC: int = 35
## [duration ms, amplitude] per single-pulse Haptic.
const PULSES: Dictionary = {
	Haptic.TAP: [12, 0.3],
	Haptic.PLACE: [14, 0.35],
	Haptic.MISTAKE: [45, 0.85],
}
## The solve pattern: one pulse per fanfare note (the last, the chord,
## longer), SOLVE_GAP_MSEC apart (start to start), at SOLVE_AMPLITUDE.
const SOLVE_PULSES: Array[int] = [25, 25, 25, 90]
const SOLVE_GAP_MSEC: int = 110  # = Synth.FANFARE_STEP (a test keeps them equal)
const SOLVE_AMPLITUDE: float = 0.7
## Haptics iOS keeps (see the class docs).
const IOS_HAPTICS: Array[int] = [Haptic.MISTAKE, Haptic.SOLVE]
## Entries kept in `played` and `pulses`.
const LOG_LIMIT: int = 64

static var instance: Feedback
static var _live: Array[Feedback] = []

var sound_enabled: bool = true
var vibration_enabled: bool = true
## Returns whether this is a phone or tablet (vibration is offered there only).
var mobile_fn: Callable = _system_mobile
## Returns whether this is iOS (only MISTAKE and SOLVE vibrate).
var ios_fn: Callable = _system_ios
## (duration_ms: int, amplitude: float) -> void.
var vibrate_fn: Callable = _system_vibrate
## Milliseconds now (retrigger, voice and pattern timing).
var now_fn: Callable = _system_now
## The last sounds started (Synth.Sound) and pulses sent (ms, amplitude).
var played: Array[int] = []
var pulses: Array[Vector2] = []

## Per Synth.Sound: its player, when it was last started and when it ends.
var _players: Array[AudioStreamPlayer] = []
var _started: PackedInt64Array = PackedInt64Array()
var _ends: PackedInt64Array = PackedInt64Array()
## Solve-pattern pulses still to send: [due msec, duration ms].
var _pending: Array[Vector2i] = []


func _enter_tree() -> void:
	_live.erase(self)
	_live.append(self)
	instance = self


func _exit_tree() -> void:
	_live.erase(self)
	stop_all()
	if instance == self:
		instance = null
		for i in range(_live.size() - 1, -1, -1):
			if is_instance_valid(_live[i]) and _live[i].is_inside_tree():
				instance = _live[i]
				break


func _ready() -> void:
	set_process(false)
	for kind: int in Synth.Sound.values():
		var p := AudioStreamPlayer.new()
		p.name = "Voice%d" % kind
		p.stream = Synth.stream(kind as Synth.Sound)
		p.volume_db = VOLUME_DB
		p.max_polyphony = 1
		add_child(p)
		_players.append(p)
	_started.resize(_players.size())
	_started.fill(-1000000)
	_ends.resize(_players.size())
	_ends.fill(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop_all()


## Play `kind` (Synth.Sound) at `pitch` (pitch_scale) if sound is on and the
## voice limits allow it. Returns whether it started.
func play(kind: Synth.Sound, pitch: float = 1.0) -> bool:
	if not sound_enabled or kind < 0 or kind >= _players.size():
		return false
	var now: int = now_fn.call()
	if now - _started[kind] < MIN_RETRIGGER_MSEC:
		return false
	if kind == Synth.Sound.FANFARE:
		for k in _players.size():
			if k != kind and _ends[k] > now:
				_players[k].stop()
				_ends[k] = now
	elif voices_playing(kind, now) >= MAX_VOICES:
		return false
	var player: AudioStreamPlayer = _players[kind]
	player.pitch_scale = pitch
	player.play()
	_started[kind] = now
	_ends[kind] = now + ceili(Synth.length_msec(kind) / pitch)
	_log(played, kind)
	return true


## Other sounds than `except` still sounding at `now` (default: now_fn).
func voices_playing(except: int = -1, now: int = -1) -> int:
	if now < 0:
		now = now_fn.call()
	var n: int = 0
	for k in _ends.size():
		if k != except and _ends[k] > now:
			n += 1
	return n


## Stop every voice and a running solve pattern.
func stop_all() -> void:
	_pending.clear()
	set_process(false)
	for k in _players.size():
		_players[k].stop()
		_ends[k] = 0


## Vibration is offered on this device (a phone or tablet).
func can_vibrate_here() -> bool:
	return mobile_fn.call()


## Vibrate for `kind` if this is a phone, vibration is on and the platform
## keeps it (iOS: MISTAKE and SOLVE only). Returns whether anything was sent.
func vibrate(kind: Haptic) -> bool:
	if not vibration_enabled or not can_vibrate_here():
		return false
	if ios_fn.call() and not IOS_HAPTICS.has(kind):
		return false
	if kind == Haptic.SOLVE:
		_pending.clear()
		var now: int = now_fn.call()
		_pulse(SOLVE_PULSES[0], SOLVE_AMPLITUDE)
		for i in range(1, SOLVE_PULSES.size()):
			_pending.append(Vector2i(now + SOLVE_GAP_MSEC * i, SOLVE_PULSES[i]))
		set_process(true)
		return true
	var p: Array = PULSES[kind]
	_pulse(p[0], p[1])
	return true


## Send the pattern pulses that are due (every frame while some are
## pending). A pattern is dropped if vibration was switched off meanwhile.
func flush_pattern() -> void:
	if not vibration_enabled:
		_pending.clear()
	var now: int = now_fn.call()
	while not _pending.is_empty() and _pending[0].x <= now:
		_pulse(_pending[0].y, SOLVE_AMPLITUDE)
		_pending.remove_at(0)
	if _pending.is_empty():
		set_process(false)


## Pattern pulses still to come.
func pending_pulses() -> int:
	return _pending.size()


func _process(_delta: float) -> void:
	flush_pattern()


func _pulse(ms: int, amplitude: float) -> void:
	_log(pulses, Vector2(ms, amplitude))
	vibrate_fn.call(ms, amplitude)


static func _log(entries: Array, item: Variant) -> void:
	entries.append(item)
	if entries.size() > LOG_LIMIT:
		entries.remove_at(0)


# --- Static entry points (no-ops without an instance; return whether one ran) ----

## A button was pressed (UiTheme's button seam): a tap and a light tick.
static func cue_tap() -> bool:
	if instance == null:
		return false
	instance.play(Synth.Sound.TAP)
	instance.vibrate(Haptic.TAP)
	return true


static func cue_sound(kind: Synth.Sound, pitch: float = 1.0) -> bool:
	if instance == null:
		return false
	instance.play(kind, pitch)
	return true


static func cue_haptic(kind: Haptic) -> bool:
	if instance == null:
		return false
	instance.vibrate(kind)
	return true


# --- Defaults for the seams ------------------------------------------------------

static func _system_mobile() -> bool:
	return OS.has_feature("mobile")


static func _system_ios() -> bool:
	return OS.has_feature("ios")


static func _system_vibrate(ms: int, amplitude: float) -> void:
	Input.vibrate_handheld(ms, amplitude)


static func _system_now() -> int:
	return Time.get_ticks_msec()
