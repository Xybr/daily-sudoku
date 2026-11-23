extends RefCounted
## Unit tests for scripts/timer_clock.gd (an injected fake time source, no
## real time) and GameState's time accounting: add_elapsed, score_seconds.

## Pure logic: runs on a worker thread (see run_tests.gd).
const RUN_ON_THREAD: bool = true

const U := preload("res://tests/test_util.gd")


## A settable microsecond clock for TimerClock.time_source.
class FakeTime extends RefCounted:
	var usec: int = 1000000

	func now() -> int:
		return usec

	func advance(seconds: float) -> void:
		usec += roundi(seconds * 1000000.0)


func run(t: TestRunner) -> void:
	_test_clock_intervals(t)
	_test_clock_cap(t)
	_test_elapsed(t)
	_test_score(t)


func _clock(ft: FakeTime) -> TimerClock:
	var c := TimerClock.new()
	c.time_source = ft.now
	return c


func _test_clock_intervals(t: TestRunner) -> void:
	var ft := FakeTime.new()
	var c: TimerClock = _clock(ft)
	ft.advance(5.0)
	t.check("clock: the first sample only sets the reference", c.sample(true) == 0.0 and c.is_running())
	ft.advance(0.5)
	t.check("clock: a running interval is charged its wall time", is_equal_approx(c.sample(true), 0.5))
	ft.advance(0.25)
	t.check("clock: the interval is charged to the state at its start", is_equal_approx(c.sample(false), 0.25)
		and not c.is_running())
	ft.advance(10.0)
	t.check("clock: a held interval charges nothing", c.sample(true) == 0.0)
	ft.advance(1.0)
	c.set_running(false)
	t.check("clock: set_running changes the open interval's state", c.sample(false) == 0.0)
	c.set_running(true)
	ft.advance(2.0)
	t.check("clock: ... both ways", is_equal_approx(c.sample(true), 2.0))
	c.reset()
	ft.advance(3.0)
	t.check("clock: after reset the next sample charges nothing", c.sample(true) == 0.0)
	ft.advance(0.016)
	t.check("clock: then counts again", is_equal_approx(c.sample(true), 0.016))
	# Many small frames add up to the wall time exactly.
	var total: float = 0.0
	for _i in 640:
		ft.advance(1.0 / 64.0)  # exact in microseconds
		total += c.sample(true)
	t.check("clock: frames add up to wall time", is_equal_approx(total, 10.0), str(total))


func _test_clock_cap(t: TestRunner) -> void:
	var ft := FakeTime.new()
	var c: TimerClock = _clock(ft)
	c.sample(true)
	t.check("clock cap: one minute is the documented cap", TimerClock.MAX_GAP_SECONDS == 60.0)
	ft.advance(25.0)
	t.check("clock cap: a long stall with the board showing is charged in full", is_equal_approx(c.sample(true), 25.0))
	ft.advance(3600.0)
	t.check("clock cap: a gap over a minute (OS sleep) is charged the cap", c.sample(true) == 60.0)
	ft.usec -= 5000000
	t.check("clock cap: time going backwards charges nothing", c.sample(true) == 0.0)


func _test_elapsed(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	t.check("elapsed: fresh game at 0", g.elapsed == 0.0 and g.score_seconds() == 0)
	g.add_elapsed(1.25)
	g.add_elapsed(0.5)
	t.check("elapsed: adds positive time", is_equal_approx(g.elapsed, 1.75) and g.elapsed_seconds() == 1)
	g.add_elapsed(-10.0)
	g.add_elapsed(0.0)
	g.add_elapsed(NAN)
	g.add_elapsed(INF)
	t.check("elapsed: negative, zero, NaN and infinite ignored (time never goes down)",
		is_equal_approx(g.elapsed, 1.75))
	g.set_paused(true)
	g.add_elapsed(5.0)
	t.check("elapsed: ignored while paused", is_equal_approx(g.elapsed, 1.75))
	g.set_paused(false)
	g.add_elapsed(5.0)
	t.check("elapsed: counts again after resume", is_equal_approx(g.elapsed, 6.75))
	for i in 81:
		if not g.is_locked(i):
			g.click_cell(i)
			g.press_digit(g.puzzle.solution[i])
	g.add_elapsed(5.0)
	t.check("elapsed: ignored once complete", g.is_complete() and is_equal_approx(g.elapsed, 6.75))

	# timing_will_change fires while the old run state still holds, so time
	# added from it still counts.
	var h: GameState = U.fixed_game()
	var flushed: Array[bool] = []
	var flush := func() -> void:
		flushed.append(h.paused)
		h.add_elapsed(1.0)
	h.timing_will_change.connect(flush)
	h.set_paused(true)
	t.check("elapsed: time added on timing_will_change before a pause counts", flushed == [false]
		and is_equal_approx(h.elapsed, 1.0))
	h.set_paused(false)
	t.check("elapsed: ... and before a resume is refused (it was paused)", flushed == [false, true]
		and is_equal_approx(h.elapsed, 1.0))
	for i in 81:
		if not h.is_locked(i):
			h.click_cell(i)
			h.press_digit(h.puzzle.solution[i])
	t.check("elapsed: completion flushes before the game freezes", flushed.size() == 3
		and is_equal_approx(h.elapsed, 2.0) and h.is_complete())
	h.timing_will_change.disconnect(flush)  # the lambda holds `h`: break the cycle


func _test_score(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.add_elapsed(125.9)
	t.check("score: whole elapsed seconds without penalties", g.score_seconds() == 125)
	g.click_cell(2)
	g.press_digit(U.wrong_digit(g, 2))
	g.click_cell(3)
	g.press_digit(U.wrong_digit(g, 3))
	t.check("score: + 30 s per mistake", g.score_seconds() == 125 + 2 * 30 and g.penalty_seconds() == 60)
	g.hint()
	t.check("score: + 60 s per hint", g.score_seconds() == 125 + 2 * 30 + 60
		and g.penalty_seconds() == 2 * GameState.MISTAKE_PENALTY_SECONDS + GameState.HINT_PENALTY_SECONDS)
	t.check("score: shown time format", TimeFormat.format_time(g.score_seconds()) == "04:05"
		and TimeFormat.format_penalty(180) == "+3:00" and TimeFormat.format_penalty(0) == "")
