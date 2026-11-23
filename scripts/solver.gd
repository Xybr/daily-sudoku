class_name SudokuSolver
extends RefCounted
## Backtracking solution counter on bitmasks.
##
## Each call works on its own SudokuSolver instance (no shared mutable
## state), so the static entry points are safe to call from any thread.
## Search uses minimum-remaining-values cell choice over a compact list of
## empty cells, and stops as soon as `cap` solutions have been found.

## Short alias for the grid tables used in the hot loop. A `const X :=
## ClassName` alias is rejected as "not a constant expression" in Godot 4.7,
## so the alias has to be a preload. Candidate masks are computed inline here
## (rather than via SudokuGrid.candidates()) because this is the innermost loop.
const G := preload("res://scripts/sudoku_grid.gd")

var _cells: PackedInt32Array      # digit bit per cell (0 = empty)
var _rows: PackedInt32Array       # used-digit masks per row
var _cols: PackedInt32Array
var _boxes: PackedInt32Array
var _empties: PackedInt32Array    # cells still empty live in [depth, size)
var _cap: int = 2
var _found: int = 0
var _first_solution: PackedInt32Array


## Number of solutions of `grid`, counting no further than `cap` (so the
## answer is 0, 1, ..., cap). An inconsistent grid has 0 solutions.
static func count_solutions(grid: PackedInt32Array, cap: int = 2) -> int:
	var s := SudokuSolver.new()
	if not s._setup(grid, cap):
		return 0
	s._search(0)
	return s._found


## The first solution found, or an empty array if there is none.
static func solve(grid: PackedInt32Array) -> PackedInt32Array:
	var s := SudokuSolver.new()
	if not s._setup(grid, 1):
		return PackedInt32Array()
	s._search(0)
	return s._first_solution


## True if `grid` has exactly one solution.
static func has_unique_solution(grid: PackedInt32Array) -> bool:
	return count_solutions(grid, 2) == 1


func _setup(grid: PackedInt32Array, cap: int) -> bool:
	if not G.is_consistent(grid):
		return false
	_cap = maxi(cap, 1)
	_found = 0
	_cells = PackedInt32Array()
	_cells.resize(G.SIZE)
	_rows = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	_cols = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	_boxes = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
	_empties = PackedInt32Array()
	for i in G.SIZE:
		var v: int = grid[i]
		if v == 0:
			_cells[i] = 0
			_empties.append(i)
		else:
			var b: int = 1 << (v - 1)
			_cells[i] = b
			_rows[G.ROW[i]] |= b
			_cols[G.COL[i]] |= b
			_boxes[G.BOX[i]] |= b
	return true


func _search(depth: int) -> void:
	var n: int = _empties.size()
	if depth == n:
		_found += 1
		if _found == 1:
			_record_solution()
		return
	# Minimum remaining values: pick the empty cell with fewest candidates.
	var best_pos: int = -1
	var best_mask: int = 0
	var best_count: int = 10
	for p in range(depth, n):
		var i: int = _empties[p]
		var m: int = G.ALL_DIGITS & ~(_rows[G.ROW[i]] | _cols[G.COL[i]] | _boxes[G.BOX[i]])
		var c: int = G.POPCOUNT[m]
		if c < best_count:
			if c == 0:
				return
			best_count = c
			best_pos = p
			best_mask = m
			if c == 1:
				break
	var cell: int = _empties[best_pos]
	_empties[best_pos] = _empties[depth]
	_empties[depth] = cell
	var r: int = G.ROW[cell]
	var c2: int = G.COL[cell]
	var bx: int = G.BOX[cell]
	var m2: int = best_mask
	while m2 != 0:
		var b: int = m2 & -m2
		m2 ^= b
		_cells[cell] = b
		_rows[r] |= b
		_cols[c2] |= b
		_boxes[bx] |= b
		_search(depth + 1)
		_rows[r] ^= b
		_cols[c2] ^= b
		_boxes[bx] ^= b
		if _found >= _cap:
			break
	_cells[cell] = 0


func _record_solution() -> void:
	_first_solution = PackedInt32Array()
	_first_solution.resize(G.SIZE)
	for i in G.SIZE:
		_first_solution[i] = G.digit_of_bit(_cells[i])
