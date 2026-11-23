class_name SaveStore
extends RefCounted
## Saved progress (user://save.json by default; the path is injectable for
## tests). One record per daily (date + difficulty slot): the GameState
## snapshot (which includes the generated Puzzle, so each daily is generated
## only once), whether its result was submitted to the leaderboard, and when
## it was finished. Settings (player name, dark mode) live in their own file
## (Settings).
##
## File format (VERSION 1):
##   {"version": 1,
##    "games": [{"date": "2026-11-23", "difficulty": "medium",
##               "game": {GameState.to_dict()}, "submitted": false,
##               "finished_at": 0}, ...]}
## Older files also hold "settings": {"player_name": ...};
## it is read into legacy_player_name and written back unchanged until Main
## has moved it to Settings (and cleared it), so a failed settings write
## never loses it.
## Records are keyed by the requested difficulty slot (the title card), not
## the puzzle's measured grade.
##
## Loading is forgiving: a missing file is a first run; an older version is
## upgraded through MIGRATIONS (none yet: VERSION 1 is the first); a corrupt,
## newer or unmigratable file is backed up to save.json.bad and the store
## starts empty (JsonFile). Records that don't validate (bad date, unknown
## difficulty, a GameState that doesn't parse, e.g. another GameState
## SAVE_VERSION, or one whose puzzle belongs to another date or slot) are
## dropped, and then the whole file is first copied to save.json.bad, so
## nothing is lost for good when the next save overwrites it. Unknown keys are
## ignored. Nothing here logs an error, so a bad file never stops the game.
##
## Holds snapshots, not live games: get_game() returns a fresh GameState
## parsed from the stored dict, and put_game() stores a new snapshot. Main
## thread only.

const DEFAULT_PATH: String = "user://save.json"
const VERSION: int = 1
## {from_version: Callable(Dictionary) -> Dictionary} upgrading the file one
## version at a time (see JsonFile.read). Add a step whenever VERSION grows.
const MIGRATIONS: Dictionary = {}
const MAX_NAME_LENGTH: int = 12
## Days of history kept by prune() (older records are dropped, unfinished or
## not, so the file stays bounded).
const KEEP_DAYS: int = 30

var path: String = DEFAULT_PATH
## How the last load_file() went (JsonFile.Status).
var load_status: JsonFile.Status = JsonFile.Status.MISSING
## The file exists but couldn't be read (JsonFile UNREADABLE, e.g. locked):
## save_file() refuses to write it for this session, so the only copy is
## never replaced by an empty one.
var read_only: bool = false
## "settings.player_name" from an older file ("" if none). Settings owns the
## player name; Main clears this once the name is safely in settings.json.
var legacy_player_name: String = ""
## Records the last load_file() dropped as invalid (the file was backed up).
var dropped_records: int = 0

## "date:key" -> record Dictionary (see the file format above).
var _records: Dictionary = {}


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


## Replace the contents with the file's (or nothing, if it is missing or bad).
func load_file() -> void:
	_records.clear()
	legacy_player_name = ""
	dropped_records = 0
	var res: JsonFile.Result = JsonFile.read(path, VERSION, MIGRATIONS)
	load_status = res.status
	read_only = res.status == JsonFile.Status.UNREADABLE
	if not res.ok():
		return
	var settings: Variant = res.data.get("settings")
	if settings is Dictionary and typeof(settings.get("player_name")) == TYPE_STRING:
		legacy_player_name = clean_name(settings["player_name"], "")
	var games: Variant = res.data.get("games")
	if not games is Array:
		return
	for rec: Variant in games:
		if not (rec is Dictionary and _load_record(rec)):
			dropped_records += 1
	if dropped_records > 0:
		# Keep what couldn't be read: the next save overwrites the file. If no
		# copy can be kept, don't save this session.
		if JsonFile.back_up_bad(path):
			push_warning("%s: %d unreadable record(s) skipped (file copied to %s)" % [path, dropped_records,
				path + JsonFile.BAD_SUFFIX])
		else:
			read_only = true
			push_warning("%s: %d unreadable record(s) skipped and no copy could be kept; not saving this session"
				% [path, dropped_records])


## Validate and keep one record; false if it is dropped.
func _load_record(rec: Dictionary) -> bool:
	var date: Variant = rec.get("date")
	var diff_key: Variant = rec.get("difficulty")
	if typeof(date) != TYPE_STRING or not Daily.is_valid_date_string(date) or typeof(diff_key) != TYPE_STRING:
		return false
	var difficulty: int = Daily.KEYS.find(diff_key)
	if difficulty < 0 or not rec.get("game") is Dictionary:
		return false
	var game: GameState = GameState.from_dict(rec["game"])
	if game == null or game.puzzle.date != date or game.puzzle.difficulty != difficulty:
		return false
	var submitted: Variant = rec.get("submitted")
	var finished: Variant = rec.get("finished_at")
	_records[_key(date, difficulty)] = {
		"date": date,
		"difficulty": diff_key,
		"game": rec["game"],
		"submitted": typeof(submitted) == TYPE_BOOL and submitted and game.is_complete(),
		"finished_at": int(finished) if JsonFile.is_int(finished) and float(finished) >= 0.0 else 0,
	}
	return true


## Write everything to `path` (atomically, see JsonFile). Returns success.
func save_file() -> bool:
	if read_only:
		return false
	var games: Array = []
	for k: String in _sorted_keys():
		games.append(_records[k])
	var data: Dictionary = {"version": VERSION, "games": games}
	if legacy_player_name != "":
		data["settings"] = {"player_name": legacy_player_name}  # not yet moved to Settings
	return JsonFile.write(path, data)


## True if a game is stored for this daily.
func has_game(date: String, difficulty: int) -> bool:
	return _records.has(_key(date, difficulty))


## A fresh GameState from the stored snapshot, or null if there is none.
func get_game(date: String, difficulty: int) -> GameState:
	var rec: Variant = _records.get(_key(date, difficulty))
	return null if rec == null else GameState.from_dict(rec["game"])


## Store a snapshot of `game` under its puzzle's date and difficulty slot,
## keeping the record's submitted flag and finish time.
func put_game(game: GameState) -> void:
	var p: Puzzle = game.puzzle
	var k: String = _key(p.date, p.difficulty)
	var rec: Dictionary = _records.get(k, {
		"date": p.date,
		"difficulty": Daily.key(p.difficulty),
		"submitted": false,
		"finished_at": 0,
	})
	rec["game"] = game.to_dict()
	_records[k] = rec


## True once this daily's result went to the leaderboard (it can't go twice).
func is_submitted(date: String, difficulty: int) -> bool:
	return _records.get(_key(date, difficulty), {}).get("submitted", false)


func set_submitted(date: String, difficulty: int) -> void:
	var k: String = _key(date, difficulty)
	if _records.has(k):
		_records[k]["submitted"] = true


## Unix time the daily was completed (0 = not recorded).
func finished_at(date: String, difficulty: int) -> int:
	return _records.get(_key(date, difficulty), {}).get("finished_at", 0)


func set_finished_at(date: String, difficulty: int, unix_time: int) -> void:
	var k: String = _key(date, difficulty)
	if _records.has(k):
		_records[k]["finished_at"] = maxi(0, unix_time)


## [date, difficulty] of every stored daily, oldest first.
func dailies() -> Array[Array]:
	var out: Array[Array] = []
	for k: String in _sorted_keys():
		var rec: Dictionary = _records[k]
		out.append([rec["date"], Daily.KEYS.find(rec["difficulty"])])
	return out


## Drop records more than `keep_days` days before `today`. Returns how many
## were dropped.
func prune(today: String, keep_days: int = KEEP_DAYS) -> int:
	var oldest: String = Daily.add_days(today, -keep_days)
	if oldest == "":
		return 0
	var dropped: int = 0
	for k: String in _records.keys():
		if (_records[k]["date"] as String) < oldest:
			_records.erase(k)
			dropped += 1
	return dropped


## A name for the leaderboard: trimmed, control characters removed, at most
## MAX_NAME_LENGTH characters; `fallback` if nothing is left.
static func clean_name(text: String, fallback: String = "Player") -> String:
	var out: String = ""
	for ch: String in text.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.strip_edges().left(MAX_NAME_LENGTH).strip_edges()
	return fallback if out == "" else out


static func _key(date: String, difficulty: int) -> String:
	return "%s:%s" % [date, Daily.key(difficulty)] if Daily.is_valid_difficulty(difficulty) else date + ":?"


func _sorted_keys() -> Array:
	var keys: Array = _records.keys()
	keys.sort()
	return keys
