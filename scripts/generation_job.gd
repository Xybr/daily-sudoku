class_name GenerationJob
extends RefCounted
## One puzzle generation on a Thread, cancellable (SudokuGenerator
## CancelToken). The owner polls it every frame: poll() joins the thread only
## once it has finished, so the UI never waits on generation. cancel() never
## waits either; stop() cancels and joins (exit / quit: the generator checks
## the token before every attempt, so that takes at most one attempt).
##
## Only one run at a time: start() first joins a cancelled run that is still
## winding down.

## The daily of the current (or last) run.
var date: String = ""
var difficulty: int = -1

var _thread: Thread
var _token: SudokuGenerator.CancelToken


## Run `fn(date, difficulty, token) -> Puzzle` on a new thread. `fn` must
## touch no nodes.
func start(fn: Callable, p_date: String, p_difficulty: int) -> void:
	stop()
	date = p_date
	difficulty = p_difficulty
	_token = SudokuGenerator.CancelToken.new()
	_thread = Thread.new()
	_thread.start(_run.bind(fn, p_date, p_difficulty, _token))


static func _run(fn: Callable, p_date: String, p_difficulty: int, token: SudokuGenerator.CancelToken) -> Puzzle:
	return fn.call(p_date, p_difficulty, token)


## True while a run is under way and not cancelled.
func is_busy() -> bool:
	return _thread != null and not _token.is_cancelled()


## True while a thread exists (busy, or cancelled and not yet joined).
func is_alive() -> bool:
	return _thread != null


## Ask the run to stop; returns at once.
func cancel() -> void:
	if _token != null:
		_token.cancel()


## Join the thread if it has finished. Returns its puzzle if the run finished
## uncancelled with one, else null (also while still running).
func poll() -> Puzzle:
	if _thread == null or _thread.is_alive():
		return null
	var cancelled: bool = _token.is_cancelled()
	var puzzle: Puzzle = _thread.wait_to_finish() as Puzzle
	_thread = null
	_token = null
	return null if cancelled else puzzle


## Cancel and join now (no-op if idle).
func stop() -> void:
	if _thread == null:
		return
	_token.cancel()
	_thread.wait_to_finish()
	_thread = null
	_token = null
