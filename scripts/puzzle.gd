class_name Puzzle
extends RefCounted
## A generated puzzle and how it was graded. Plain data, no nodes; serializes
## to and from a JSON-safe Dictionary for the save file.
##
## UI and leaderboard code must show `grade` (the honest, measured grade), not
## `difficulty` (the one requested). They differ only for a fallback puzzle
## (`exact == false`), which in practice never happens; see SudokuGenerator.

## Bump when a change to generation would make the same seed produce a
## different puzzle, so saved puzzles can be told apart.
const GENERATOR_VERSION: int = 1

## "YYYY-MM-DD" for a daily puzzle, "" otherwise.
var date: String = ""
var seed_value: int = 0
## Requested Daily.Difficulty.
var difficulty: int = Daily.Difficulty.EASY
## Starting grid (0 = empty).
var givens: PackedInt32Array = PackedInt32Array()
## The unique solution.
var solution: PackedInt32Array = PackedInt32Array()
var clues: int = 0
## Honest grade from LogicSolver.grade(): a Daily.Difficulty, or
## LogicSolver.UNGRADED (never produced by the generator; see its docs).
var grade: int = LogicSolver.UNGRADED
## Stall episodes: times the logic solver had to leave singles.
var stalls: int = 0
## Technique name -> steps the logic solver needed.
var techniques: Dictionary[String, int] = {}
## Attempts used (1-based).
var attempts: int = 0
## True if grade == difficulty and clues are within the difficulty's range.
var exact: bool = false
var generator_version: int = GENERATOR_VERSION


## The difficulty to show the player: the honest `grade`, or the requested
## `difficulty` if the puzzle somehow has no valid grade.
func display_difficulty() -> int:
	return grade if Daily.is_valid_difficulty(grade) else difficulty


func to_dict() -> Dictionary:
	var tech: Dictionary = {}
	for k: String in techniques:
		tech[k] = techniques[k]
	return {
		"generator_version": generator_version,
		"date": date,
		"seed": seed_value,
		"difficulty": Daily.key(difficulty),
		"givens": SudokuGrid.to_text(givens),
		"solution": SudokuGrid.to_text(solution),
		"grade": grade,
		"exact": exact,
		"stalls": stalls,
		"attempts": attempts,
		"techniques": tech,
	}


## Rebuild a Puzzle from to_dict() output (numbers may arrive as floats after
## a JSON round trip). Returns null, without logging, if anything is missing,
## mistyped or inconsistent (e.g. givens that don't fit the solution).
static func from_dict(data: Dictionary) -> Puzzle:
	if not _has_types(data):
		return null
	var p := Puzzle.new()
	p.generator_version = int(data["generator_version"])
	p.date = data["date"]
	if p.date != "" and not Daily.is_valid_date_string(p.date):
		return null
	p.seed_value = int(data["seed"])
	p.difficulty = Daily.KEYS.find(data["difficulty"])
	if p.difficulty < 0:
		return null
	p.givens = SudokuGrid.from_string(data["givens"])
	p.solution = SudokuGrid.from_string(data["solution"])
	if p.givens.is_empty() or p.solution.is_empty() or not SudokuGrid.is_solved(p.solution):
		return null
	for i in SudokuGrid.SIZE:
		if p.givens[i] != 0 and p.givens[i] != p.solution[i]:
			return null
	p.clues = SudokuGrid.count_clues(p.givens)
	p.grade = int(data["grade"])
	if p.grade < LogicSolver.UNGRADED or p.grade > Daily.Difficulty.GRANDMASTER:
		return null
	p.exact = data["exact"]
	p.stalls = int(data["stalls"])
	p.attempts = int(data["attempts"])
	if p.stalls < 0 or p.attempts < 0:
		return null
	var tech: Dictionary = data["techniques"]
	for k: Variant in tech:
		if typeof(k) != TYPE_STRING or LogicSolver.technique_index(k) < 0 or not _is_number(tech[k]):
			return null
		p.techniques[k] = int(tech[k])
	return p


static func _has_types(data: Dictionary) -> bool:
	var strings: Array[String] = ["date", "difficulty", "givens", "solution"]
	for k in strings:
		if typeof(data.get(k)) != TYPE_STRING:
			return false
	var numbers: Array[String] = ["generator_version", "seed", "grade", "stalls", "attempts"]
	for k in numbers:
		if not _is_number(data.get(k)):
			return false
	return typeof(data.get("exact")) == TYPE_BOOL and typeof(data.get("techniques")) == TYPE_DICTIONARY


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and is_finite(v) and float(v) == floorf(v))
