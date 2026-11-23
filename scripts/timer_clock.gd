class_name TimerClock
extends RefCounted
## Wall-clock play-time accounting. The owner (GameScreen) samples it every
## frame and whenever the run state is about to change; each sample returns
## the wall time since the previous sample, charged only if the game was
## running at the START of that interval (`running` as given to the previous
## sample). The seconds go into GameState.elapsed, the one stored total.
##
## Wall time (not frame deltas) means a stall with the board visible (a
## blocking system menu, a suspended process, a slow frame) is charged in
## full: there is no per-frame cap to exploit. A single gap is capped at
## MAX_GAP_SECONDS only so that an OS sleep that never delivered a focus-out
## doesn't charge hours; a minute of a frozen board is the most that can be
## lost that way, and it is charged, not free.
##
## The time source is injectable (`time_source`, microseconds), so tests
## never depend on real time.

## Most seconds one interval between samples may charge.
const MAX_GAP_SECONDS: float = 60.0
const NO_SAMPLE: int = -1

## Returns the current time in microseconds (monotonic).
var time_source: Callable = Callable(Time, &"get_ticks_usec")

var _last_usec: int = NO_SAMPLE
var _running: bool = false


## Close the interval since the last sample: returns its seconds if the game
## was running during it (capped at MAX_GAP_SECONDS), else 0. `running_now`
## says whether the interval that starts now counts. The first sample (or
## the first after reset()) only sets the reference point.
func sample(running_now: bool) -> float:
	var now: int = time_source.call()
	var charged: float = 0.0
	if _last_usec != NO_SAMPLE and _running:
		charged = clampf((now - _last_usec) / 1000000.0, 0.0, MAX_GAP_SECONDS)
	_last_usec = now
	_running = running_now
	return charged


## Whether the interval running since the last sample will be charged.
func is_running() -> bool:
	return _running


## Change whether the current interval counts, without closing it (used
## right after the run state flipped, the interval having just been closed).
func set_running(running_now: bool) -> void:
	_running = running_now


## Forget the reference point: the next sample charges nothing.
func reset() -> void:
	_last_usec = NO_SAMPLE
	_running = false
