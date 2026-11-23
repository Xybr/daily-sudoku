extends RefCounted
## Unit tests for scripts/game_state.gd: selection, highlight toggle rules,
## filling, overwrite, erase, undo, mistakes and penalties, pad counts,
## completion, signals, and to_dict / from_dict.

## Pure logic: runs on a worker thread (see run_tests.gd).
const RUN_ON_THREAD: bool = true

const U := preload("res://tests/test_util.gd")


## Counts signal emissions of a GameState, and records their order.
class Spy extends RefCounted:
	var changed: int = 0
	var moves: int = 0
	var mistakes: Array[int] = []
	var completed: int = 0
	var order: Array[String] = []
	var _game: GameState
	## For each signal, whether the game was complete when it fired.
	var complete_when: Dictionary[String, bool] = {}

	func _init(game: GameState) -> void:
		_game = game
		game.changed.connect(_on_changed)
		game.move_made.connect(_on_move_made)
		game.mistake_made.connect(_on_mistake_made)
		game.completed.connect(_on_completed)

	func _on_changed() -> void:
		changed += 1
		_log("changed")

	func _on_move_made() -> void:
		moves += 1
		_log("move_made")

	func _on_mistake_made(cell: int) -> void:
		mistakes.append(cell)
		_log("mistake_made")

	func _on_completed() -> void:
		completed += 1
		_log("completed")

	func _log(signal_name: String) -> void:
		order.append(signal_name)
		complete_when[signal_name] = _game.is_complete()


func run(t: TestRunner) -> void:
	_test_fresh(t)
	_test_selection(t)
	_test_given_click(t)
	_test_pad_toggle(t)
	_test_pad_fill(t)
	_test_selected_given(t)
	_test_move_selection(t)
	_test_mistakes(t)
	_test_overwrite_and_undo(t)
	_test_erase(t)
	_test_undo_floor(t)
	_test_remaining(t)
	_test_completion(t)
	_test_signal_order(t)
	_test_cursor(t)
	_test_hint_model(t)
	_test_time_format(t)
	_test_serialization(t)
	_test_corrupt(t)


func _test_fresh(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	t.check("state: fresh has no selection, highlight, mistakes or history",
		g.selected == GameState.NO_CELL and g.highlight == GameState.NO_DIGIT and g.mistakes == 0
		and g.history.is_empty() and not g.can_undo() and not g.is_complete() and g.penalty_seconds() == 0)
	t.check("state: givens locked, empties open", g.is_given(0) and g.is_locked(0) and not g.is_locked(2)
		and g.value_at(0) == 5 and g.value_at(2) == 0)


func _test_selection(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	g.click_cell(2)
	t.check("select: click empty cell selects it", g.selected == 2 and spy.changed == 1)
	t.check("select: area covers row, column, box", g.is_in_selection_area(8) and g.is_in_selection_area(74)
		and g.is_in_selection_area(19) and not g.is_in_selection_area(40))
	g.click_cell(3)
	t.check("select: click another cell moves selection", g.selected == 3)
	g.click_cell(3)
	t.check("select: click selected cell again deselects", g.selected == GameState.NO_CELL)
	g.click_cell(3)
	g.deselect()
	t.check("select: deselect()", g.selected == GameState.NO_CELL)
	var before: int = spy.changed
	g.deselect()
	t.check("select: deselect with nothing selected emits nothing", spy.changed == before)
	g.click_cell(-1)
	g.click_cell(81)
	t.check("select: out-of-range clicks ignored", g.selected == GameState.NO_CELL and spy.changed == before)
	# A filled player cell is selectable too.
	g.click_cell(2)
	g.press_digit(4)
	g.click_cell(2)
	t.check("select: filled player cell selectable", g.selected == 2)
	t.check("select: no moves from selection alone", spy.moves == 1)


func _test_given_click(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.click_cell(0)  # given 5
	t.check("given click: highlights its digit, no selection", g.highlight == 5 and g.selected == GameState.NO_CELL)
	g.click_cell(0)
	t.check("given click: again turns highlight off", g.highlight == GameState.NO_DIGIT)
	g.click_cell(0)
	g.click_cell(1)  # given 3
	t.check("given click: other digit switches highlight", g.highlight == 3)
	g.click_cell(2)
	g.click_cell(4)  # given 7, while r1c3 selected
	t.check("given click: clears an existing selection", g.selected == GameState.NO_CELL and g.highlight == 7)


func _test_pad_toggle(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.press_digit(4)
	t.check("pad toggle: on", g.highlight == 4)
	g.press_digit(4)
	t.check("pad toggle: off", g.highlight == GameState.NO_DIGIT)
	g.press_digit(4)
	g.press_digit(9)
	t.check("pad toggle: switch to another digit", g.highlight == 9)
	g.press_digit(0)
	g.press_digit(10)
	t.check("pad toggle: out-of-range digits ignored", g.highlight == 9)
	t.check("pad toggle: never fills or moves", g.history.is_empty() and g.entries.count(0) == 81)


func _test_pad_fill(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	g.press_digit(7)  # highlight 7 first
	g.click_cell(2)
	var changes: int = spy.changed
	g.press_digit(4)
	t.check("pad fill: fills, deselects, highlights the digit",
		g.entries[2] == 4 and g.selected == GameState.NO_CELL and g.highlight == 4)
	t.check("pad fill: one changed and one move_made", spy.changed == changes + 1 and spy.moves == 1)
	g.press_digit(4)
	t.check("pad fill: next press is a plain toggle", g.highlight == GameState.NO_DIGIT and g.entries[2] == 4)
	# Re-entering the digit already there: no move, but still deselects and highlights.
	g.click_cell(2)
	g.press_digit(4)
	t.check("pad fill: same digit again is a no-op move",
		spy.moves == 1 and g.history.size() == 1 and g.selected == GameState.NO_CELL and g.highlight == 4)


func _test_selected_given(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.select(0)  # keyboard cursor on a given
	g.press_digit(8)
	t.check("cursor on given: digit toggles highlight, keeps cursor, no fill",
		g.highlight == 8 and g.selected == 0 and g.value_at(0) == 5 and g.history.is_empty())
	t.check("cursor on given: erase does nothing", not g.can_erase() and not g.erase())


func _test_move_selection(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.move_selection(0, 1)
	t.check("move: no selection selects r5c5", g.selected == GameState.CENTER_CELL)
	g.move_selection(-1, 0)
	t.check("move: up", g.selected == 31)
	g.move_selection(0, -1)
	t.check("move: left", g.selected == 30)
	g.select(0)
	g.move_selection(-1, 0)
	g.move_selection(0, -1)
	t.check("move: top-left edge clamps", g.selected == 0)
	g.select(80)
	g.move_selection(1, 0)
	g.move_selection(0, 1)
	t.check("move: bottom-right edge clamps", g.selected == 80)
	g.select(8)
	g.move_selection(0, 1)
	t.check("move: no wrap at row end", g.selected == 8)


func _test_mistakes(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	var cell: int = 2  # solution 4
	g.click_cell(cell)
	g.press_digit(9)
	t.check("mistake: wrong entry counted, red, +30 s",
		g.is_wrong(cell) and g.mistakes == 1 and g.penalty_seconds() == 30 and spy.mistakes == [cell])
	g.click_cell(cell)
	g.press_digit(9)
	t.check("mistake: same digit again is a no-op", g.mistakes == 1 and g.history.size() == 1)
	g.click_cell(cell)
	g.erase()
	g.press_digit(9)
	t.check("mistake: same wrong digit after erase not penalised twice", g.mistakes == 1 and g.entries[cell] == 9)
	g.click_cell(cell)
	g.press_digit(8)
	t.check("mistake: a different wrong digit counts", g.mistakes == 2 and g.penalty_seconds() == 60)
	while g.undo():
		pass
	t.check("mistake: undo never refunds", g.mistakes == 2 and g.entries[cell] == 0)
	g.click_cell(cell)
	g.press_digit(8)
	t.check("mistake: re-entering an undone wrong digit not penalised again", g.mistakes == 2)
	g.click_cell(cell)
	g.press_digit(4)
	t.check("mistake: correct overwrite clears red", not g.is_wrong(cell) and g.mistakes == 2)
	g.click_cell(5)
	g.press_digit(U.wrong_digit(g, 5))
	t.check("mistake: per-cell, another cell counts", g.mistakes == 3 and spy.mistakes.size() == 3)


func _test_overwrite_and_undo(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(9)
	g.click_cell(2)
	g.press_digit(4)
	t.check("overwrite: player cell overwritten", g.entries[2] == 4 and g.history.size() == 2)
	t.check("undo: returns true", g.undo())
	t.check("undo: after overwrite restores the previous digit", g.entries[2] == 9 and g.is_wrong(2))
	g.undo()
	t.check("undo: back to empty", g.entries[2] == 0 and not g.can_undo())
	t.check("undo: empty stack returns false", not g.undo())


func _test_erase(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	t.check("erase: nothing selected", not g.erase())
	g.click_cell(2)
	t.check("erase: empty cell is a no-op", not g.erase() and spy.moves == 0)
	g.press_digit(4)
	g.click_cell(2)
	t.check("erase: clears a player cell", g.erase() and g.entries[2] == 0)
	t.check("erase: keeps the selection", g.selected == 2)
	t.check("erase: counts as a move", spy.moves == 2)
	g.undo()
	t.check("erase: undo restores the digit", g.entries[2] == 4)


func _test_undo_floor(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(4)
	g.click_cell(3)
	g.press_digit(6)
	g.undo_floor = 1  # as a Stage 3 hint would after its move
	t.check("undo floor: undo above the floor works", g.undo() and g.entries[3] == 0)
	t.check("undo floor: cannot cross the floor", not g.can_undo() and not g.undo() and g.entries[2] == 4)


func _test_remaining(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var ok: bool = true
	for d in range(1, 10):
		var givens_of_d: int = 0
		for i in 81:
			if g.puzzle.givens[i] == d:
				givens_of_d += 1
		if g.remaining(d) != 9 - givens_of_d or g.remaining_counts()[d] != 9 - givens_of_d:
			ok = false
	t.check("remaining: 9 minus givens on a fresh board", ok)
	var cell: int = U.empty_cell_for(g, 4)
	var before: int = g.remaining(4)
	g.click_cell(cell)
	g.press_digit(4)
	t.check("remaining: correct entry counts", g.remaining(4) == before - 1)
	var other: int = U.empty_cell_for(g, 4)
	g.click_cell(other)
	g.press_digit(4)  # correct too
	var wrong_cell: int = U.empty_cell_for(g, 1)
	g.click_cell(wrong_cell)
	g.press_digit(4)  # wrong 4
	t.check("remaining: wrong entries don't count", g.remaining(4) == before - 2)


func _fill_all(g: GameState) -> void:
	for i in 81:
		if not g.is_locked(i) and g.entries[i] != g.puzzle.solution[i]:
			g.click_cell(i)
			g.press_digit(g.puzzle.solution[i])


func _test_completion(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	var counts_done: bool = true
	# One wrong entry along the way, later overwritten.
	g.click_cell(2)
	g.press_digit(9)
	_fill_all(g)
	t.check("complete: completed emitted once", g.is_complete() and spy.completed == 1)
	for d in range(1, 10):
		if g.remaining(d) != 0:
			counts_done = false
	t.check("complete: every pad count at 0", counts_done)
	t.check("complete: selection cleared", g.selected == GameState.NO_CELL)
	var moves: int = spy.moves
	g.click_cell(2)
	t.check("complete: clicks only toggle highlight", g.selected == GameState.NO_CELL and g.highlight == 4)
	g.select(2)
	g.move_selection(1, 0)
	t.check("complete: no selection by keyboard", g.selected == GameState.NO_CELL)
	t.check("complete: undo frozen", not g.can_undo() and not g.undo() and spy.moves == moves)
	g.press_digit(7)
	t.check("complete: digits toggle highlight", g.highlight == 7 and spy.moves == moves)
	t.check("complete: mistakes kept", g.mistakes == 1)


func _json_round_trip(g: GameState) -> GameState:
	var text: String = JSON.stringify(g.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	return GameState.from_dict(parsed) if parsed is Dictionary else null


## A game with entries, a wrong digit, an erase and an overwrite.
func _played_game() -> GameState:
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(9)
	g.click_cell(2)
	g.press_digit(4)
	g.click_cell(3)
	g.press_digit(6)
	g.click_cell(5)
	g.press_digit(U.wrong_digit(g, 5))
	g.click_cell(3)
	g.erase()
	return g


func _test_serialization(t: TestRunner) -> void:
	var g: GameState = _played_game()
	var back: GameState = _json_round_trip(g)
	t.check("save: JSON round trip restores", back != null)
	if back == null:
		return
	var hist_ok: bool = back.history.size() == g.history.size()
	if hist_ok:
		for k in g.history.size():
			var a: GameState.Move = g.history[k]
			var b: GameState.Move = back.history[k]
			if a.cell != b.cell or a.before != b.before or a.after != b.after:
				hist_ok = false
	t.check("save: entries, marks, mistakes, floor equal",
		back.entries == g.entries and back.wrong_marks == g.wrong_marks and back.mistakes == g.mistakes
		and back.undo_floor == g.undo_floor and back.hint_cells == g.hint_cells)
	t.check("save: history equal", hist_ok)
	t.check("save: puzzle equal", back.puzzle.givens == g.puzzle.givens
		and back.puzzle.solution == g.puzzle.solution and back.puzzle.date == g.puzzle.date)
	t.check("save: selection and highlight not restored",
		back.selected == GameState.NO_CELL and back.highlight == GameState.NO_DIGIT)
	back.undo()
	back.undo()
	t.check("save: restored history undoes", back.entries[3] == 6 and back.entries[5] == 0 and back.mistakes == 2)
	var f: GameState = U.fixed_game()
	_fill_all(f)
	var done: GameState = _json_round_trip(f)
	t.check("save: completed game restores as complete", done != null and done.is_complete())
	var fresh: GameState = _json_round_trip(U.fixed_game())
	t.check("save: fresh game round trip", fresh != null and fresh.history.is_empty() and not fresh.is_complete())


func _test_corrupt(t: TestRunner) -> void:
	var good: Dictionary = _played_game().to_dict()
	var cases: Array[String] = ["empty dict", "wrong version", "version string", "missing puzzle",
		"bad puzzle", "entries short", "entry on a given", "entries not matching history",
		"marks wrong size", "mark on the solution digit", "mark on a given", "mark out of range", "mistakes mismatch",
		"mistakes fractional", "unpenalised wrong entry", "history not array", "history record short",
		"history broken chain", "history on a given", "history digit out of range", "history no-op record",
		"undo floor too high", "undo floor negative", "hint cell on a given", "hint cell not filled",
		"hint cell out of range", "hint cell duplicate"]
	for case_name in cases:
		var broken: Dictionary = _corrupt(case_name, good.duplicate(true))
		t.check("save corrupt: %s rejected" % case_name, GameState.from_dict(broken) == null)
	t.check("save corrupt: untouched copy still loads", GameState.from_dict(good.duplicate(true)) != null)


## `d` (a copy of _played_game().to_dict()) broken in the way `case_name` says.
## In that game: r1c3 (cell 2) = 4 correct after a wrong 9, cell 5 holds a
## wrong digit, cell 3 was filled then erased, cell 7 is empty.
func _corrupt(case_name: String, d: Dictionary) -> Dictionary:
	var marks: Array = d["wrong_marks"]
	var hist: Array = d["history"]
	var e: String = d["entries"]
	match case_name:
		"empty dict":
			return {}
		"wrong version":
			d["version"] = 99
		"version string":
			d["version"] = "1"
		"missing puzzle":
			d.erase("puzzle")
		"bad puzzle":
			(d["puzzle"] as Dictionary)["solution"] = "123"
		"entries short":
			d["entries"] = "12"
		"entry on a given":
			d["entries"] = "1" + e.substr(1)
		"entries not matching history":
			d["entries"] = e.substr(0, 7) + "9" + e.substr(8)
		"marks wrong size":
			marks.pop_back()
		"mark on the solution digit":
			marks[2] = int(marks[2]) | SudokuGrid.bit(4)
		"mark on a given":
			marks[0] = SudokuGrid.bit(1)
			d["mistakes"] = int(d["mistakes"]) + 1
		"mark out of range":
			marks[7] = 512
			d["mistakes"] = int(d["mistakes"]) + 1
		"mistakes mismatch":
			d["mistakes"] = 0
		"mistakes fractional":
			d["mistakes"] = 2.5
		"unpenalised wrong entry":
			marks[5] = 0
			d["mistakes"] = 1
		"history not array":
			d["history"] = "x"
		"history record short":
			hist[0] = [2, 0]
		"history broken chain":
			hist.remove_at(0)
		"history on a given":
			hist.append([0, 0, 5])
		"history digit out of range":
			hist.append([7, 0, 10])
		"history no-op record":
			hist.append([7, 0, 0])
		"undo floor too high":
			d["undo_floor"] = 99
		"undo floor negative":
			d["undo_floor"] = -1
		"hint cell on a given":
			d["hint_cells"] = [0]
		"hint cell not filled":
			d["hint_cells"] = [7]
		"hint cell out of range":
			d["hint_cells"] = [81]
		"hint cell duplicate":
			d["hint_cells"] = [2, 2]
		_:
			assert(false, "unknown case " + case_name)
	return d


func _test_signal_order(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	var spy := Spy.new(g)
	g.click_cell(2)
	spy.order.clear()
	g.press_digit(U.wrong_digit(g, 2))
	t.check("signals: wrong entry fires changed, mistake_made, move_made in that order",
		spy.order == ["changed", "mistake_made", "move_made"], str(spy.order))
	_fill_all(g)
	var tail: Array[String] = spy.order.slice(spy.order.size() - 3)
	t.check("signals: final move fires changed, completed, move_made", tail == ["changed", "completed", "move_made"],
		str(tail))
	t.check("signals: final move_made already sees the game complete", spy.complete_when.get("move_made", false))


func _test_cursor(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	t.check("cursor: none on a fresh game", g.cursor == GameState.NO_CELL)
	g.click_cell(2)
	g.press_digit(4)
	t.check("cursor: fill deselects but keeps the cursor", g.selected == GameState.NO_CELL and g.cursor == 2)
	g.move_selection(0, 1)
	t.check("cursor: arrow after a fill moves on from the filled cell", g.selected == 3)
	g.deselect()
	g.move_selection(1, 0)
	t.check("cursor: arrow after deselect moves on from the last cell", g.selected == 12)
	g.click_cell(0)  # given: clears the selection, cursor stays
	g.move_selection(0, -1)
	t.check("cursor: clicking a given doesn't move the cursor", g.selected == 11)
	g.select(80)
	g.deselect()
	g.move_selection(1, 1)
	t.check("cursor: resuming at an edge reselects the cursor cell", g.selected == 80)


## What a Stage 3 hint will do: push the move, lock the cell, raise the floor.
func _fake_hint(g: GameState, cell: int) -> void:
	var sol: int = g.puzzle.solution[cell]
	g.history.append(GameState.Move.new(cell, g.entries[cell], sol))
	g.entries[cell] = sol
	g.hint_cells.append(cell)
	g.undo_floor = g.history.size()


func _test_hint_model(t: TestRunner) -> void:
	var g: GameState = U.fixed_game()
	g.click_cell(2)
	g.press_digit(U.wrong_digit(g, 2))
	_fake_hint(g, 2)  # hint over a wrong entry
	t.check("hint: locked, counted, +60 s", g.is_locked(2) and g.hints() == 1
		and g.penalty_seconds() == GameState.MISTAKE_PENALTY_SECONDS + GameState.HINT_PENALTY_SECONDS)
	t.check("hint: undo can't cross it", not g.can_undo() and not g.undo() and g.entries[2] == 4)
	g.click_cell(2)
	t.check("hint: click on a hinted cell toggles its digit", g.selected == GameState.NO_CELL and g.highlight == 4)
	g.click_cell(3)
	g.press_digit(6)
	t.check("hint: moves after it still undo", g.undo() and g.entries[3] == 0 and g.entries[2] == 4)
	g.click_cell(3)
	g.press_digit(6)
	var back: GameState = _json_round_trip(g)
	t.check("hint: round trip keeps hint, floor and history", back != null and back.hint_cells == g.hint_cells
		and back.undo_floor == g.undo_floor and back.history.size() == g.history.size() and back.is_locked(2))
	var d: Dictionary = g.to_dict()
	d["undo_floor"] = 0
	t.check("hint: save with an undoable move on a hinted cell rejected", GameState.from_dict(d) == null)


func _test_time_format(t: TestRunner) -> void:
	t.check("time: mm:ss", TimeFormat.format_time(0) == "00:00" and TimeFormat.format_time(252) == "04:12"
		and TimeFormat.format_time(3599) == "59:59")
	t.check("time: h:mm:ss from one hour", TimeFormat.format_time(3600) == "1:00:00"
		and TimeFormat.format_time(3723) == "1:02:03")
	t.check("time: short minutes", TimeFormat.format_time(60, true) == "1:00"
		and TimeFormat.format_time(30, true) == "0:30" and TimeFormat.format_time(3660, true) == "1:01:00")
	t.check("time: negative clamps to 0", TimeFormat.format_time(-5) == "00:00")
