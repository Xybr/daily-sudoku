class_name GameState
extends RefCounted
## The rules of one game in progress: the puzzle, the player's entries,
## mistakes and their penalties, the undo history, the selected cell and the
## highlighted digit. Plain data plus signals; never touches nodes, so every
## rule is unit-testable headless (tests/test_game_state.gd). Views read it and
## call the intent methods (click_cell, press_digit, erase, undo, ...).
##
## Rules (PLAN.md "Rules and behaviour"), plus the decisions PLAN.md left open:
## - Cell first. Clicking an empty or player cell selects it; clicking the
##   selected cell again deselects. Clicking a locked cell (a given, or later a
##   hinted cell) toggles the highlight of its digit and clears the selection,
##   so the next pad press can never fill a cell the player is not looking at.
## - press_digit(d) with no selection toggles the highlight of d (one digit at a
##   time). With a selected open cell it fills the cell, deselects and
##   highlights d. With a locked cell selected (reachable by keyboard: the
##   arrow-key cursor may rest on givens) it behaves as if nothing were
##   selected: toggles the highlight and keeps the cursor where it is.
## - Entering the digit already in a cell is a no-op (no history, no penalty),
##   though the pad still deselects and highlights as usual.
## - Mistakes: an entry that differs from the solution adds one mistake (+30 s)
##   the first time that wrong digit goes into that cell. Entering the same
##   wrong digit in the same cell again (after erase, overwrite or undo) does
##   not penalise twice; a different wrong digit does. `wrong_marks` records the
##   penalised (cell, digit) pairs. Undo never refunds.
## - Undo reverts the last entry or erase, without depth limit, but never
##   below `undo_floor`. Undo leaves the selection alone; erase keeps it.
## - Hints (Stage 3) are ordinary Moves in `history`: a hint pushes its move,
##   adds the cell to `hint_cells` and raises undo_floor to history.size(),
##   which is how "undo can't reach past a hint" works. No move above the
##   floor may touch a hinted cell (from_dict checks this).
## - Keyboard cursor: `cursor` remembers the last selected cell (not saved).
##   An arrow with no selection moves on from the cursor, so typing a digit
##   (which deselects) and then an arrow continues from where you were; only a
##   game that never had a selection starts at r5c5.
## - Once complete, the board is frozen: entries, erase, undo and selection are
##   ignored; clicking any cell or pressing a digit only toggles the highlight.

## Signals fire only after the state is fully updated, in this order:
## changed, mistake_made, completed, move_made.

## Anything a view draws changed (entries, selection, highlight). Emitted once
## per intent that changed something.
signal changed
## A wrong entry was penalised (+MISTAKE_PENALTY_SECONDS) in `cell`.
signal mistake_made(cell: int)
## Every cell now matches the solution. Emitted once, before the final
## move_made, so an autosave on move_made already sees the game complete.
signal completed
## Persistent state changed (an entry, erase or undo): the autosave hook.
signal move_made

const SAVE_VERSION: int = 1
const MISTAKE_PENALTY_SECONDS: int = 30
const HINT_PENALTY_SECONDS: int = 60
const NO_CELL: int = -1
const NO_DIGIT: int = 0
## r5c5, where the keyboard cursor starts.
const CENTER_CELL: int = 40


## One undo step: `cell` went from `before` to `after` (0 = empty).
class Move extends RefCounted:
	var cell: int
	var before: int
	var after: int

	func _init(p_cell: int, p_before: int, p_after: int) -> void:
		cell = p_cell
		before = p_before
		after = p_after


var puzzle: Puzzle
## Player digits per cell (0 = empty). Always 0 on givens.
var entries: PackedInt32Array = PackedInt32Array()
## Per cell, a bitmask (SudokuGrid.bit) of wrong digits already penalised there.
var wrong_marks: PackedInt32Array = PackedInt32Array()
## Penalised wrong entries (== total bits in wrong_marks).
var mistakes: int = 0
## Cells filled by hints (Stage 3). Locked like givens.
var hint_cells: PackedInt32Array = PackedInt32Array()
## Undo stack, oldest first.
var history: Array[Move] = []
## undo() never pops below this many moves (raised by hints in Stage 3).
var undo_floor: int = 0
## Selected cell or NO_CELL. Not saved.
var selected: int = NO_CELL
## Highlighted digit 1-9 or NO_DIGIT. Not saved.
var highlight: int = NO_DIGIT
## Last selected cell (where arrows resume after a deselect) or NO_CELL. Not
## saved.
var cursor: int = NO_CELL

var _complete: bool = false
## Cell penalised by the current intent, emitted by _after_change.
var _pending_mistake: int = NO_CELL


## A fresh game of `p` (must be a valid Puzzle with givens and solution).
func _init(p: Puzzle) -> void:
	puzzle = p
	entries.resize(SudokuGrid.SIZE)
	entries.fill(0)
	wrong_marks.resize(SudokuGrid.SIZE)
	wrong_marks.fill(0)
	_complete = _all_correct()


# --- Queries -----------------------------------------------------------------

func is_given(i: int) -> bool:
	return puzzle.givens[i] != 0


func is_hinted(i: int) -> bool:
	return hint_cells.has(i)


## Cells the player can never change: givens and hinted cells.
func is_locked(i: int) -> bool:
	return is_given(i) or is_hinted(i)


## The digit shown in cell `i` (given or entry), 0 if empty.
func value_at(i: int) -> int:
	return puzzle.givens[i] if puzzle.givens[i] != 0 else entries[i]


## A player entry that differs from the solution.
func is_wrong(i: int) -> bool:
	return entries[i] != 0 and entries[i] != puzzle.solution[i]


## How many of digit `d` (1-9) are still missing: 9 minus the cells correctly
## showing `d` (givens, hints and correct entries).
func remaining(d: int) -> int:
	var placed: int = 0
	for i in SudokuGrid.SIZE:
		if puzzle.solution[i] == d and value_at(i) == d:
			placed += 1
	return 9 - placed


## remaining() for every digit; index 0 unused (always 0).
func remaining_counts() -> PackedInt32Array:
	var counts := PackedInt32Array()
	counts.resize(10)
	counts.fill(9)
	counts[0] = 0
	for i in SudokuGrid.SIZE:
		var v: int = value_at(i)
		if v != 0 and v == puzzle.solution[i]:
			counts[v] -= 1
	return counts


func hints() -> int:
	return hint_cells.size()


## Total time penalty: 30 s per mistake plus 60 s per hint.
func penalty_seconds() -> int:
	return mistakes * MISTAKE_PENALTY_SECONDS + hints() * HINT_PENALTY_SECONDS


func is_complete() -> bool:
	return _complete


func can_undo() -> bool:
	return not _complete and history.size() > undo_floor


## True if erase() would clear something (a selected, filled player cell).
func can_erase() -> bool:
	return not _complete and selected != NO_CELL and not is_locked(selected) and entries[selected] != 0


## True if `i` shares a row, column or box with the selected cell (or is it).
func is_in_selection_area(i: int) -> bool:
	if selected == NO_CELL:
		return false
	return i == selected or SudokuGrid.is_peer(i, selected)


# --- Intents -----------------------------------------------------------------

## A click on cell `i` (board view).
func click_cell(i: int) -> void:
	if i < 0 or i >= SudokuGrid.SIZE:
		return
	if _complete or is_locked(i):
		var d: int = value_at(i)
		_set_highlight(NO_DIGIT if highlight == d else d)
		selected = NO_CELL
	elif i == selected:
		selected = NO_CELL
	else:
		_set_selected(i)
	changed.emit()


## Select cell `i` (any cell, including givens, as the keyboard cursor may).
## Ignored once complete.
func select(i: int) -> void:
	if _complete or i < 0 or i >= SudokuGrid.SIZE or i == selected:
		return
	_set_selected(i)
	changed.emit()


func deselect() -> void:
	if selected == NO_CELL:
		return
	selected = NO_CELL
	changed.emit()


## Move the selection by (`d_row`, `d_col`), stopping at the edges. With no
## selection it moves on from `cursor` (the last selected cell), or selects
## CENTER_CELL if there never was one. The cursor may rest on givens.
func move_selection(d_row: int, d_col: int) -> void:
	if _complete:
		return
	var from: int = selected if selected != NO_CELL else cursor
	if from == NO_CELL:
		select(CENTER_CELL)
		return
	var r: int = clampi(SudokuGrid.row_of(from) + d_row, 0, 8)
	var c: int = clampi(SudokuGrid.col_of(from) + d_col, 0, 8)
	var target: int = SudokuGrid.index(r, c)
	if target == selected:
		return
	_set_selected(target)
	changed.emit()


## Toggle the highlight of digit `d`: on, off, or moved from another digit.
func toggle_highlight(d: int) -> void:
	if d < 1 or d > 9:
		return
	_set_highlight(NO_DIGIT if highlight == d else d)
	changed.emit()


## A pad button or digit key. See the class docs for the rules.
func press_digit(d: int) -> void:
	if d < 1 or d > 9:
		return
	if _complete or selected == NO_CELL or is_locked(selected):
		toggle_highlight(d)
		return
	var moved: bool = _place(selected, d)
	selected = NO_CELL
	_set_highlight(d)
	_after_change(moved)


## Clear the selected player cell. Keeps the selection. Returns true if
## something was erased.
func erase() -> bool:
	if not can_erase():
		return false
	_place(selected, 0)
	_after_change(true)
	return true


## Revert the last entry or erase (never below undo_floor). Penalties stay.
## Returns true if something was undone.
func undo() -> bool:
	if not can_undo():
		return false
	var m: Move = history.pop_back()
	entries[m.cell] = m.before
	_after_change(true)
	return true


# --- Internals ---------------------------------------------------------------

## Put `d` (0 = clear) in open cell `i`, recording it for undo and
## penalising a new wrong digit. Returns false (and does nothing) if the cell
## already holds `d`.
func _place(i: int, d: int) -> bool:
	var before: int = entries[i]
	if before == d:
		return false
	entries[i] = d
	history.append(Move.new(i, before, d))
	if d != 0 and d != puzzle.solution[i]:
		var b: int = SudokuGrid.bit(d)
		if wrong_marks[i] & b == 0:
			wrong_marks[i] |= b
			mistakes += 1
			_pending_mistake = i
	return true


func _set_highlight(d: int) -> void:
	highlight = d


func _set_selected(i: int) -> void:
	selected = i
	cursor = i


## Finish an intent: settle completion, then emit changed, mistake_made,
## completed, move_made (see the signal docs).
func _after_change(moved: bool) -> void:
	var just_completed: bool = false
	if moved and not _complete and _all_correct():
		_complete = true
		selected = NO_CELL
		just_completed = true
	var mistake_cell: int = _pending_mistake
	_pending_mistake = NO_CELL
	changed.emit()
	if mistake_cell != NO_CELL:
		mistake_made.emit(mistake_cell)
	if just_completed:
		completed.emit()
	if moved:
		move_made.emit()


func _all_correct() -> bool:
	for i in SudokuGrid.SIZE:
		if value_at(i) != puzzle.solution[i]:
			return false
	return true


# --- Serialization -----------------------------------------------------------

## JSON-safe snapshot for the save file (selection and highlight are UI state
## and not saved).
func to_dict() -> Dictionary:
	var marks: Array = []
	for m in wrong_marks:
		marks.append(m)
	var hist: Array = []
	for m in history:
		hist.append([m.cell, m.before, m.after])
	return {
		"version": SAVE_VERSION,
		"puzzle": puzzle.to_dict(),
		"entries": SudokuGrid.to_text(entries),
		"wrong_marks": marks,
		"mistakes": mistakes,
		"hint_cells": Array(hint_cells),
		"history": hist,
		"undo_floor": undo_floor,
	}


## Rebuild a game from to_dict() output (numbers may be floats after JSON).
## Returns null, without logging, if anything is missing, mistyped or
## inconsistent: entries on givens, history that doesn't replay to the
## entries, unpenalised wrong entries, marks on givens or on solution digits,
## a mistake count that doesn't match the marks, hinted cells that aren't
## correct, an out-of-range undo floor, or an undoable move on a hinted cell.
static func from_dict(data: Dictionary) -> GameState:
	if not _is_int(data.get("version")) or int(data["version"]) != SAVE_VERSION:
		return null
	if typeof(data.get("puzzle")) != TYPE_DICTIONARY or typeof(data.get("entries")) != TYPE_STRING \
			or typeof(data.get("wrong_marks")) != TYPE_ARRAY or not _is_int(data.get("mistakes")) \
			or typeof(data.get("hint_cells")) != TYPE_ARRAY or typeof(data.get("history")) != TYPE_ARRAY \
			or not _is_int(data.get("undo_floor")):
		return null
	var p: Puzzle = Puzzle.from_dict(data["puzzle"])
	if p == null:
		return null
	var gs := GameState.new(p)
	var sol: PackedInt32Array = p.solution

	var ent: PackedInt32Array = SudokuGrid.from_string(data["entries"])
	if ent.is_empty():
		return null
	for i in SudokuGrid.SIZE:
		if ent[i] != 0 and p.givens[i] != 0:
			return null
	gs.entries = ent

	var marks: Array = data["wrong_marks"]
	if marks.size() != SudokuGrid.SIZE:
		return null
	var mark_bits: int = 0
	for i in SudokuGrid.SIZE:
		if not _is_int(marks[i]):
			return null
		var m: int = int(marks[i])
		if m < 0 or m > SudokuGrid.ALL_DIGITS or m & SudokuGrid.bit(sol[i]) != 0 \
				or (m != 0 and p.givens[i] != 0):
			return null
		gs.wrong_marks[i] = m
		mark_bits += SudokuGrid.popcount(m)
	gs.mistakes = int(data["mistakes"])
	if gs.mistakes != mark_bits:
		return null

	for c: Variant in data["hint_cells"]:
		if not _is_int(c):
			return null
		var cell: int = int(c)
		if cell < 0 or cell >= SudokuGrid.SIZE or p.givens[cell] != 0 or gs.hint_cells.has(cell) \
				or ent[cell] != sol[cell]:
			return null
		gs.hint_cells.append(cell)

	# Replay the history from an empty board: every step must start from the
	# cell's current value, and must end at the saved entries. Hints are moves
	# like any other, so hinted cells replay too.
	var replay := PackedInt32Array()
	replay.resize(SudokuGrid.SIZE)
	replay.fill(0)
	for rec: Variant in data["history"]:
		if typeof(rec) != TYPE_ARRAY or (rec as Array).size() != 3:
			return null
		var r: Array = rec
		if not (_is_int(r[0]) and _is_int(r[1]) and _is_int(r[2])):
			return null
		var cell: int = int(r[0])
		var before: int = int(r[1])
		var after: int = int(r[2])
		if cell < 0 or cell >= SudokuGrid.SIZE or p.givens[cell] != 0 or before < 0 or before > 9 \
				or after < 0 or after > 9 or before == after or replay[cell] != before:
			return null
		if after != 0 and after != sol[cell] and gs.wrong_marks[cell] & SudokuGrid.bit(after) == 0:
			return null
		replay[cell] = after
		gs.history.append(Move.new(cell, before, after))
	if replay != ent:
		return null

	gs.undo_floor = int(data["undo_floor"])
	if gs.undo_floor < 0 or gs.undo_floor > gs.history.size():
		return null
	# Undo can't reach past a hint: nothing undoable may touch a hinted cell.
	for k in range(gs.undo_floor, gs.history.size()):
		if gs.hint_cells.has(gs.history[k].cell):
			return null
	gs._complete = gs._all_correct()
	return gs


static func _is_int(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and is_finite(v) and float(v) == floorf(v))
