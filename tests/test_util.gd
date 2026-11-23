class_name TestUtil
extends RefCounted
## Shared helpers for the test suites (static, no state): grid checks, a
## fixed test game, and real input events.
## Rule: every press sent through Input.parse_input_event must be paired with
## a release, or Input keeps the key or button held for the rest of the run.

## A classic puzzle with its unique solution (51 empty cells).
const FIXED_GIVENS: String = "53..7....6..195....98....6.8...6...34..8.3..17...2...6.6....28....419..5....8..79"
const FIXED_SOLUTION: String = "534678912672195348198342567859761423426853791713924856961537284287419635345286179"


## True if every given in `puzzle` matches `solution`.
static func givens_match(puzzle: PackedInt32Array, solution: PackedInt32Array) -> bool:
	if puzzle.size() != SudokuGrid.SIZE or solution.size() != SudokuGrid.SIZE:
		return false
	for i in SudokuGrid.SIZE:
		if puzzle[i] != 0 and puzzle[i] != solution[i]:
			return false
	return true


## A full candidate-mask array (every cell may hold every digit).
static func full_candidates() -> PackedInt32Array:
	var cand := PackedInt32Array()
	cand.resize(SudokuGrid.SIZE)
	cand.fill(SudokuGrid.ALL_DIGITS)
	return cand


## Mask for a list of digits.
static func mask_of(digits: Array[int]) -> int:
	var m: int = 0
	for d in digits:
		m |= SudokuGrid.bit(d)
	return m


## Microseconds -> "12.3 ms".
static func ms(usec: int) -> String:
	return "%.1f ms" % (usec / 1000.0)


## Result of trace().
class Trace extends RefCounted:
	## No step ever placed a wrong digit or removed a cell's true digit.
	var sound: bool = true
	## Steps per LogicSolver.Technique, counted independently of analyze().
	var steps: PackedInt32Array = PackedInt32Array()
	var stalls: int = 0
	## The grid where the trace stopped.
	var values: PackedInt32Array = PackedInt32Array()
	## analyze() reported the same steps, stalls, final grid and outcome.
	var matches_analyze: bool = false


## Step through `givens` one technique application at a time (simplest first,
## via LogicSolver.apply_technique), checking every step against `solution`.
## An independent re-implementation of analyze()'s loop, used to cross-check
## it.
static func trace(givens: PackedInt32Array, solution: PackedInt32Array) -> Trace:
	var tr := Trace.new()
	tr.steps.resize(LogicSolver.Technique.size())
	tr.steps.fill(0)
	var values: PackedInt32Array = givens.duplicate()
	var cand: PackedInt32Array = SudokuGrid.candidate_masks(values)
	var after_single: bool = true
	while SudokuGrid.count_clues(values) < SudokuGrid.SIZE and tr.sound:
		var used: int = -1
		for tech in LogicSolver.Technique.size():
			var res: LogicSolver.StepResult = LogicSolver.apply_technique(values, cand, tech)
			if res.progress:
				used = tech
				values = res.values
				cand = res.candidates
				if res.contradiction:
					tr.sound = false
				break
		if used < 0:
			break
		tr.steps[used] += 1
		if used >= LogicSolver.Technique.LOCKED_CANDIDATES:
			if after_single:
				tr.stalls += 1
			after_single = false
		else:
			after_single = true
		for i in SudokuGrid.SIZE:
			if values[i] != 0:
				if values[i] != solution[i]:
					tr.sound = false
			elif (cand[i] & SudokuGrid.bit(solution[i])) == 0:
				tr.sound = false
	tr.values = values
	var report: LogicSolver.Report = LogicSolver.analyze(givens)
	tr.matches_analyze = report.steps == tr.steps and report.stalls == tr.stalls \
			and report.grid == values and report.solved == (values == solution)
	return tr


## A Puzzle built from FIXED_GIVENS / FIXED_SOLUTION (no generation).
static func fixed_puzzle() -> Puzzle:
	var p := Puzzle.new()
	p.date = "2026-01-02"
	p.seed_value = 12345
	p.difficulty = Daily.Difficulty.MEDIUM
	p.grade = Daily.Difficulty.MEDIUM
	p.givens = SudokuGrid.from_string(FIXED_GIVENS)
	p.solution = SudokuGrid.from_string(FIXED_SOLUTION)
	p.clues = SudokuGrid.count_clues(p.givens)
	p.attempts = 1
	p.exact = true
	return p


## A fresh GameState on fixed_puzzle().
static func fixed_game() -> GameState:
	return GameState.new(fixed_puzzle())


## First empty open cell (in index order) whose solution is `digit`, or -1.
static func empty_cell_for(game: GameState, digit: int) -> int:
	for i in SudokuGrid.SIZE:
		if not game.is_locked(i) and game.entries[i] == 0 and game.puzzle.solution[i] == digit:
			return i
	return -1


## A digit that is wrong for cell `i` (not its solution).
static func wrong_digit(game: GameState, i: int) -> int:
	return 1 if game.puzzle.solution[i] != 1 else 2


# --- Input events --------------------------------------------------------------

## A keyboard event with both keycode and physical keycode set.
static func key(keycode: Key, pressed: bool = true, echo: bool = false, ctrl: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	event.ctrl_pressed = ctrl
	return event


## Feed one key event through Input (as a real keyboard would).
static func send_key(keycode: Key, pressed: bool, echo: bool = false, ctrl: bool = false) -> void:
	Input.parse_input_event(key(keycode, pressed, echo, ctrl))
	Input.flush_buffered_events()


## Feed a key whose logical `keycode` and `physical` keycode differ (a
## non-QWERTY layout).
static func send_key_codes(keycode: Key, physical: Key, pressed: bool, ctrl: bool = false) -> void:
	var event: InputEventKey = key(keycode, pressed, false, ctrl)
	event.physical_keycode = physical
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Press and release a key with differing logical and physical codes.
static func tap_key_codes(keycode: Key, physical: Key) -> void:
	send_key_codes(keycode, physical, true)
	send_key_codes(keycode, physical, false)


## Press and release a key through Input.
static func tap_key(keycode: Key) -> void:
	send_key(keycode, true)
	send_key(keycode, false)


## Ctrl+`keycode`: Ctrl down, key down and up (with ctrl held), Ctrl up.
static func tap_ctrl_key(keycode: Key) -> void:
	send_key(KEY_CTRL, true, false, true)
	send_key(keycode, true, false, true)
	send_key(keycode, false, false, true)
	send_key(KEY_CTRL, false)


## Window position that the root's stretch transform maps to canvas position
## `canvas_pos` (headless, the root window need not be 1280x720).
static func window_pos(tree: SceneTree, canvas_pos: Vector2) -> Vector2:
	return tree.root.get_final_transform() * canvas_pos


## Move the mouse to canvas position `canvas_pos`, then press and release the
## left button there, all through Input.
static func click(tree: SceneTree, canvas_pos: Vector2) -> void:
	var at: Vector2 = window_pos(tree, canvas_pos)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		Input.flush_buffered_events()


## Click the centre of `control`.
static func click_control(tree: SceneTree, control: Control) -> void:
	click(tree, control.get_global_rect().get_center())


## Type `text` through Input, one key press and release per character (with
## its unicode, as a keyboard would send; digits and letters get their
## keycodes too).
static func type_text(text: String) -> void:
	for ch: String in text:
		var code: Key = KEY_NONE
		var upper: String = ch.to_upper()
		if (upper >= "A" and upper <= "Z") or (ch >= "0" and ch <= "9"):
			code = upper.unicode_at(0) as Key
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = code
			event.physical_keycode = code
			event.unicode = ch.unicode_at(0) if pressed else 0
			event.pressed = pressed
			Input.parse_input_event(event)
			Input.flush_buffered_events()


# --- Files -----------------------------------------------------------------------

## Root of every test's files (removed when a suite finishes).
const TEMP_ROOT: String = "user://test_tmp"


## A fresh, empty directory TEMP_ROOT/<name> for file tests.
static func temp_dir(dir_name: String) -> String:
	var dir: String = TEMP_ROOT.path_join(dir_name)
	remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


## Attempts remove_tree() makes (Windows: a just-written file can be held
## briefly by antivirus or indexing), REMOVE_RETRY_MSEC apart.
const REMOVE_ATTEMPTS: int = 10
const REMOVE_RETRY_MSEC: int = 50


## Delete `path` and everything under it (no-op if missing), retrying while
## something is still there. Returns what is left (empty on success).
static func remove_tree(path: String) -> PackedStringArray:
	for _attempt in REMOVE_ATTEMPTS:
		_remove_once(path)
		if not DirAccess.dir_exists_absolute(path):
			return PackedStringArray()
		OS.delay_msec(REMOVE_RETRY_MSEC)
	return leftovers(path)


static func _remove_once(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_remove_once(path.path_join(d))
	DirAccess.remove_absolute(path)


## Every file and directory still under `path` (for a failure message).
static func leftovers(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(path):
		return out
	out.append(path)
	for f in DirAccess.get_files_at(path):
		out.append(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		out.append_array(leftovers(path.path_join(d)))
	return out


static func write_text(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


static func read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


## A fixed puzzle as the daily for `date` / `difficulty` (graded as asked), for
## a fast stand-in generator.
static func daily_puzzle(date: String, difficulty: int) -> Puzzle:
	var p: Puzzle = fixed_puzzle()
	p.date = date
	p.difficulty = difficulty
	p.grade = difficulty
	p.seed_value = Daily.seed_for(date, difficulty)
	return p


## A game of daily_puzzle() with every open cell filled correctly (complete).
static func solved_daily(date: String, difficulty: int, extra_seconds: float = 100.0) -> GameState:
	var g := GameState.new(daily_puzzle(date, difficulty))
	g.add_elapsed(extra_seconds)
	for i in SudokuGrid.SIZE:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			g.click_cell(i)
			g.press_digit(g.puzzle.solution[i])
	return g
