class_name Leaderboard
extends RefCounted
## The local leaderboard (user://leaderboard.json by default; the path is
## injectable for tests): every submitted result, with top-N queries per day
## and all-time for a difficulty.
##
## Ordering: lower score first; ties go to fewer mistakes, then the earlier
## finish (finished_at), then the name, so the order is total and stable.
##
## Difficulty is the daily's slot (the title card the player chose: the
## puzzle's requested difficulty), not its measured grade. The two differ only
## for a generator fallback, which practically never happens, and keying by
## slot keeps one tab per card.
##
## One player per machine (no profiles), and a daily can be solved once, so
## the board holds at most ONE entry per daily (date + slot): add() refuses a
## second one whatever its finish time. That holds even if the save is lost,
## pruned (e.g. after the OS clock was moved forward) or reset: Main also
## refuses to regenerate a daily that is already on the board.
##
## Streaks: per difficulty, the days in a row that have a result on the
## board (streak()). Nothing extra is stored; they are counted from the
## entries, so they survive with the board and need no migration.
##
## File format (VERSION 1): {"version": 1, "entries": [Entry.to_dict(), ...]}.
## Same robustness as SaveStore (JsonFile): missing -> empty; older versions
## migrated through MIGRATIONS; corrupt, newer or unmigratable -> backed up to
## leaderboard.json.bad, empty; invalid entries dropped (and the file then
## copied to .bad first). Numbers must be whole and within MAX_NUMBER (the
## finish time within JsonFile.MAX_SAFE_INT), so a huge value can't wrap
## around and rank first. Main thread only.

const DEFAULT_PATH: String = "user://leaderboard.json"
const VERSION: int = 1
## See SaveStore.MIGRATIONS.
const MIGRATIONS: Dictionary = {}
## Upper bound for times and counts read from the file.
const MAX_NUMBER: float = 1000000000.0
const TOP_N: int = 10


## Days in a row with a result, for one difficulty (see streak()).
class Streak extends RefCounted:
	## The run that ends today, or yesterday while today's daily is still
	## open; 0 once a day has been missed.
	var current: int = 0
	## The longest run ever (at least `current`).
	var best: int = 0


## One submitted result.
class Entry extends RefCounted:
	var name: String = ""
	var date: String = ""
	## Daily.Difficulty (the slot).
	var difficulty: int = Daily.Difficulty.EASY
	## elapsed_s + 30 s per mistake + 60 s per hint.
	var score_s: int = 0
	var elapsed_s: int = 0
	var mistakes: int = 0
	var hints: int = 0
	## Unix time the puzzle was completed.
	var finished_at: int = 0

	## An entry for a completed `game` (its puzzle's date and slot).
	static func from_game(game: GameState, player: String, finished: int) -> Entry:
		var e := Entry.new()
		e.name = SaveStore.clean_name(player)
		e.date = game.puzzle.date
		e.difficulty = game.puzzle.difficulty
		e.score_s = game.score_seconds()
		e.elapsed_s = game.elapsed_seconds()
		e.mistakes = game.mistakes
		e.hints = game.hints()
		e.finished_at = finished
		return e

	func to_dict() -> Dictionary:
		return {
			"name": name,
			"date": date,
			"difficulty": Daily.key(difficulty),
			"score_s": score_s,
			"elapsed_s": elapsed_s,
			"mistakes": mistakes,
			"hints": hints,
			"finished_at": finished_at,
		}

	## null if anything is missing, mistyped or out of range (no logging).
	static func from_dict(d: Dictionary) -> Entry:
		for k: String in ["name", "date", "difficulty"]:
			if typeof(d.get(k)) != TYPE_STRING:
				return null
		for k: String in ["score_s", "elapsed_s", "mistakes", "hints"]:
			if not JsonFile.is_int(d.get(k), MAX_NUMBER) or float(d[k]) < 0.0:
				return null
		if not JsonFile.is_int(d.get("finished_at")) or float(d["finished_at"]) < 0.0:
			return null
		var e := Entry.new()
		e.name = SaveStore.clean_name(d["name"])
		e.date = d["date"]
		e.difficulty = Daily.KEYS.find(d["difficulty"])
		e.score_s = int(d["score_s"])
		e.elapsed_s = int(d["elapsed_s"])
		e.mistakes = int(d["mistakes"])
		e.hints = int(d["hints"])
		e.finished_at = int(d["finished_at"])
		if not Daily.is_valid_date_string(e.date) or e.difficulty < 0:
			return null
		return e

	## "date:slot", the board's one-entry-per-daily key.
	func daily_key() -> String:
		return Leaderboard.key_of(date, difficulty)


var path: String = DEFAULT_PATH
## How the last load_file() went (JsonFile.Status).
var load_status: JsonFile.Status = JsonFile.Status.MISSING
## The file exists but couldn't be read (JsonFile UNREADABLE, e.g. locked):
## save_file() refuses to write it for this session, so the only copy is
## never replaced by an empty one.
var read_only: bool = false
var entries: Array[Entry] = []
## Entries the last load_file() dropped (invalid or a second one per daily).
var dropped_entries: int = 0


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


func load_file() -> void:
	entries.clear()
	dropped_entries = 0
	var res: JsonFile.Result = JsonFile.read(path, VERSION, MIGRATIONS)
	load_status = res.status
	read_only = res.status == JsonFile.Status.UNREADABLE
	if not res.ok() or not res.data.get("entries") is Array:
		return
	var seen: Dictionary = {}
	for d: Variant in res.data["entries"]:
		var e: Entry = Entry.from_dict(d) if d is Dictionary else null
		if e == null or seen.has(e.daily_key()):
			dropped_entries += 1
			continue
		seen[e.daily_key()] = true
		entries.append(e)
	if dropped_entries > 0:
		if JsonFile.back_up_bad(path):
			push_warning("%s: %d unreadable or duplicate entr(ies) skipped (file copied to %s)" % [path,
				dropped_entries, path + JsonFile.BAD_SUFFIX])
		else:
			read_only = true  # no copy kept: never overwrite the only one
			push_warning("%s: %d unreadable or duplicate entr(ies) skipped and no copy could be kept; not saving this session"
				% [path, dropped_entries])


func save_file() -> bool:
	if read_only:
		return false
	var list: Array = []
	for e in entries:
		list.append(e.to_dict())
	return JsonFile.write(path, {"version": VERSION, "entries": list})


## Add `entry` unless its daily (date + slot) is already on the board: one
## result per daily, ever. Returns the stored entry (the existing one if
## refused).
func add(entry: Entry) -> Entry:
	var existing: Entry = find_daily(entry.date, entry.difficulty)
	if existing != null:
		return existing
	entries.append(entry)
	return entry


## The entry for this daily, or null.
func find_daily(date: String, difficulty: int) -> Entry:
	for e in entries:
		if e.date == date and e.difficulty == difficulty:
			return e
	return null


static func key_of(date: String, difficulty: int) -> String:
	return "%s:%d" % [date, difficulty]


## The entry for this daily finished at `finished`, or null.
func find(date: String, difficulty: int, finished: int) -> Entry:
	for e in entries:
		if e.date == date and e.difficulty == difficulty and e.finished_at == finished:
			return e
	return null


## Entries for `difficulty` on `date` ("" = every date), best first, at most
## `n` (n < 0 = all).
func top(difficulty: int, date: String = "", n: int = TOP_N) -> Array[Entry]:
	var out: Array[Entry] = []
	for e in entries:
		if e.difficulty == difficulty and (date == "" or e.date == date):
			out.append(e)
	out.sort_custom(ranks_before)
	if n >= 0 and out.size() > n:
		out.resize(n)
	return out


## 1-based rank of `entry` among its difficulty's entries on its date, or
## all-time; 0 if it isn't on the board.
func rank_of(entry: Entry, all_time: bool) -> int:
	var list: Array[Entry] = top(entry.difficulty, "" if all_time else entry.date, -1)
	return list.find(entry) + 1


## The streak for `difficulty` as of `today` ("YYYY-MM-DD"): consecutive
## dates that have a result on the board. The current run may end today or
## yesterday (today's daily not finished yet doesn't break it). Results dated
## after `today` (a clock moved back) count towards `best` only.
func streak(difficulty: int, today: String) -> Streak:
	var out := Streak.new()
	var days: Dictionary = {}
	for e in entries:
		if e.difficulty == difficulty and Daily.is_valid_date_string(e.date):
			days[e.date] = true
	var sorted: Array = days.keys()
	sorted.sort()
	var run: int = 0
	var prev: String = ""
	for d: String in sorted:
		run = run + 1 if prev != "" and Daily.add_days(prev, 1) == d else 1
		out.best = maxi(out.best, run)
		prev = d
	var day: String = today
	if not days.has(day):
		day = Daily.add_days(today, -1)
	while day != "" and days.has(day):
		out.current += 1
		day = Daily.add_days(day, -1)
	return out


## What `entry` would show once added, without changing the board: its
## all-time rank on its difficulty ("rank"), the best score there with it
## ("best_s"), whether it is that best ("new_best") and the current streak
## with it as of `today` ("streak"). An entry for a daily already on the
## board previews that stored one (add() refuses a second).
func preview(entry: Entry, today: String) -> Dictionary:
	var tmp := Leaderboard.new("")
	tmp.entries = entries.duplicate()
	var stored: Entry = tmp.add(entry)
	var best: Entry = tmp.top(entry.difficulty, "", 1)[0]
	return {"rank": tmp.rank_of(stored, true), "best_s": best.score_s, "new_best": best == stored,
		"streak": tmp.streak(entry.difficulty, today).current}


## The ordering: score, then mistakes, then earlier finish, then name.
static func ranks_before(a: Entry, b: Entry) -> bool:
	if a.score_s != b.score_s:
		return a.score_s < b.score_s
	if a.mistakes != b.mistakes:
		return a.mistakes < b.mistakes
	if a.finished_at != b.finished_at:
		return a.finished_at < b.finished_at
	return a.name < b.name
