class_name TestRunner
extends SceneTree
## Thin test runner. Each suite exposes run(t: TestRunner) and reports through
## t.check(). Exits with code 1 on any failed check, and also on any engine or
## script error/warning logged during the run (see quietly() for deliberate
## ones): a runtime error aborts the test function it happens
## in, silently skipping its remaining checks, so a logged error must fail.
##
## Run: godot --headless --path sudoku --script res://tests/run_tests.gd
## Options (after `--`):
##   --sample=N     dates per difficulty in the generator sample (default 10;
##                  the stage gate uses 30)
##   --watchdog=S   watchdog seconds (default WATCHDOG_SECONDS)
##   --suites=A,B   run only these suite paths (comma-separated)
##
## Watchdog: a suite whose script declares `const RUN_ON_THREAD := true` (pure
## logic, no nodes, no awaits) runs on a worker thread while the main thread
## keeps looping, so a hung suite is caught by the per-frame deadline check in
## _process(); since a stuck thread cannot be stopped, the run then aborts
## (nonzero exit) via OS.crash. Other suites run on the main
## thread so they can await frames; while they await, the same per-frame check
## covers them. If the main thread itself stops looping (a suite stuck in a
## busy loop), a separate watchdog thread aborts the process after a grace
## period. The watchdog is disarmed as soon as the suites finish.

## Suites are loaded at runtime (not preloaded) so a broken game script fails
## its suite instead of the runner itself, which would otherwise never quit.
const SUITES: PackedStringArray = [
	"res://tests/test_grid.gd",
	"res://tests/test_solver.gd",
	"res://tests/test_generator.gd",
	"res://tests/test_game_state.gd",
	"res://tests/test_clock.gd",
	"res://tests/test_board_input.gd",
	"res://tests/test_game_screen.gd",
	"res://tests/test_save.gd",
	"res://tests/test_leaderboard.gd",
	"res://tests/test_screens.gd",
	"res://tests/test_polish.gd",
	"res://tests/test_phone.gd",
	"res://tests/test_visual.gd",
	"res://tests/test_feel.gd",
]
## Hard cap on the suites' total run time.
const WATCHDOG_SECONDS: float = 120.0
## Extra time the main-thread-hang watchdog allows beyond the deadline before
## aborting the process (the per-frame check normally fires first).
const HANG_GRACE_SECONDS: float = 10.0
## Pause before quitting; see _finish().
const SETTLE_SECONDS: float = 0.2
const DEFAULT_SAMPLE: int = 10

## Dates per difficulty for the generator sample suite.
var sample_size: int = DEFAULT_SAMPLE

var _mutex: Mutex = Mutex.new()
var _failures: int = 0
var _count: int = 0
var _error_counter: ErrorCounter = ErrorCounter.new()
var _watchdog_seconds: float = WATCHDOG_SECONDS
var _suites: PackedStringArray = SUITES
var _deadline_msec: int = 0
var _armed: bool = true
var _timed_out: bool = false
# A suite is running on a worker thread (see _run_all).
var _worker_busy: bool = false
var _hang_watchdog: Thread = Thread.new()
var _hang_mutex: Mutex = Mutex.new()
var _hang_disarmed: bool = false


## Counts every error and warning the engine logs (push_error/push_warning,
## script runtime errors, engine ERR_* and WARN_* macros). Loggers may be
## called from any thread, hence the mutex.
class ErrorCounter extends Logger:
	var _mutex: Mutex = Mutex.new()
	var _count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		# Every ErrorType counts: ERROR, WARNING, SCRIPT (and SHADER).
		_mutex.lock()
		_count += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func get_count() -> int:
		_mutex.lock()
		var n: int = _count
		_mutex.unlock()
		return n


func _init() -> void:
	OS.add_logger(_error_counter)
	_parse_args()
	_deadline_msec = Time.get_ticks_msec() + int(_watchdog_seconds * 1000.0)
	_hang_watchdog.start(_hang_watch.bind(_deadline_msec + int(HANG_GRACE_SECONDS * 1000.0)))
	# Suites may await frames, which needs the main loop running; start deferred.
	_run_all.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sample="):
			sample_size = maxi(1, arg.trim_prefix("--sample=").to_int())
		elif arg.begins_with("--watchdog="):
			_watchdog_seconds = maxf(1.0, arg.trim_prefix("--watchdog=").to_float())
		elif arg.begins_with("--suites="):
			_suites = PackedStringArray(arg.trim_prefix("--suites=").split(",", false))


## Runs every frame on the main thread; the deadline check needs no timer.
func _process(_delta: float) -> bool:
	if _armed and not _timed_out and Time.get_ticks_msec() > _deadline_msec:
		_on_watchdog()
	return false


func _run_all() -> void:
	# The headless window's size is arbitrary (64x64, or Main's minimum size
	# once a Main has run), so the project's "expand" aspect would give a
	# canvas of any shape. Suites work on the 1280x720 design canvas ("keep");
	# test_polish switches to "expand" itself to check that layout.
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	# Dates follow the OS locale; suites expect day-first text regardless of
	# the machine (test_grid checks both styles).
	Daily.date_style = Daily.DateStyle.DAY_FIRST
	_remove_temp_files()
	for path in _suites:
		if _timed_out:
			return
		var suite_script := load(path) as GDScript
		if suite_script == null or not suite_script.can_instantiate():
			check("load " + path, false, "script failed to compile")
			continue
		var suite: Variant = suite_script.new()
		if suite_script.get_script_constant_map().get("RUN_ON_THREAD", false):
			var worker := Thread.new()
			_worker_busy = true
			worker.start(Callable(suite, "run").bind(self))
			while worker.is_alive():
				await process_frame
				if _timed_out:
					return  # unreachable in practice: the watchdog aborts
			worker.wait_to_finish()
			_worker_busy = false
		else:
			await suite.run(self)
			# A suite that fails mid-pause must not freeze the next one.
			paused = false
	if _timed_out:
		return
	_remove_temp_files()
	_disarm()
	await _finish()


## Delete TestUtil.TEMP_ROOT (left over by an aborted run, or by a suite).
func _remove_temp_files() -> void:
	var util: GDScript = load("res://tests/test_util.gd")
	if util != null and util.can_instantiate():
		util.call("remove_tree", util.get_script_constant_map()["TEMP_ROOT"])


func _on_watchdog() -> void:
	_timed_out = true
	_disarm()
	_hang_watchdog.wait_to_finish()
	push_error("Test watchdog: run exceeded %d s" % int(_watchdog_seconds))
	print("FAIL  watchdog timeout after %d checks" % _count)
	if _worker_busy:
		# A worker thread is stuck inside a suite and cannot be stopped; a
		# normal quit would tear the engine down under it and crash anyway.
		# Abort deliberately (nonzero exit) with a clear message instead.
		OS.crash("Test watchdog: suite thread hung")
		return
	OS.remove_logger(_error_counter)
	quit(1)


func _disarm() -> void:
	_armed = false
	_hang_mutex.lock()
	_hang_disarmed = true
	_hang_mutex.unlock()


## Watchdog thread for a main thread that has stopped looping: past
## `abort_msec` it aborts the process (nonzero exit), since quit() needs the
## main loop. Polls in small slices so disarming ends it promptly.
func _hang_watch(abort_msec: int) -> void:
	while true:
		_hang_mutex.lock()
		var disarmed: bool = _hang_disarmed
		_hang_mutex.unlock()
		if disarmed:
			return
		if Time.get_ticks_msec() > abort_msec:
			print("FAIL  watchdog: main thread hung; aborting")
			OS.crash("Test watchdog: main thread hung")
			return
		OS.delay_msec(50)


## Record one test result and print PASS/FAIL. Safe from worker threads.
func check(test_name: String, condition: bool, detail: String = "") -> void:
	_mutex.lock()
	_count += 1
	if not condition:
		_failures += 1
	_mutex.unlock()
	if condition:
		print("PASS  " + test_name)
	else:
		print("FAIL  " + test_name + ("" if detail == "" else "  (" + detail + ")"))


## Run `body` with engine error printing (and so error logging) switched off,
## for tests that feed invalid input to code that reports it with push_error.
## Keep `body` minimal: any other error raised meanwhile is hidden too.
func quietly(body: Callable) -> Variant:
	Engine.print_error_messages = false
	var result: Variant = body.call()
	Engine.print_error_messages = true
	return result


func _finish() -> void:
	_hang_watchdog.wait_to_finish()
	print("%d/%d tests passed" % [_count - _failures, _count])
	await create_timer(SETTLE_SECONDS).timeout
	# Counted after the settle, so late errors count too.
	var errors: int = _error_counter.get_count()
	OS.remove_logger(_error_counter)
	var error_ok: bool = errors == 0
	if not error_ok:
		print("FAIL  %d engine/script errors logged during tests" % errors)
		print("RUN FAILED (checks above may have been skipped by the errors)")
	quit(1 if _failures > 0 or not error_ok else 0)
