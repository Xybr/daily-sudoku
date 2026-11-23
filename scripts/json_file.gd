class_name JsonFile
extends RefCounted
## Version-tagged JSON files for SaveStore and Leaderboard. Static, main
## thread only.
##
## write() is atomic-ish: the JSON goes to "<path>.tmp" first, which then
## replaces the real file by a rename. The engine's rename on Windows removes
## the target first, so a crash in that gap leaves only the finished temp
## file: read() recovers it (and promotes it to the real path), and write()
## promotes it before writing too, so it is never lost.
##
## read() never crashes and never logs an error for a missing file.
## - An older "version" is upgraded step by step through `migrations`
##   ({from_version: Callable(Dictionary) -> Dictionary}, each step returning
##   the data for from_version + 1); the original is first copied to
##   "<path>.v<old>.bak". A missing step or a step that fails counts as an
##   unsupported version.
## - A file that isn't valid JSON or isn't an object (CORRUPT), or has a
##   newer, missing or non-integer version, or can't be migrated
##   (WRONG_VERSION), is copied to "<path>.bad" (replacing an older backup)
##   and reported, so the caller can start fresh without losing it. If the
##   copy fails, the file is renamed to "<path>.bad" instead, so the next
##   write can never overwrite the only copy.
## - A file that exists but can't be opened (a transient lock: antivirus,
##   cloud sync) is retried a few times (IO_ATTEMPTS, IO_RETRY_MSEC apart);
##   if it still can't be opened it is UNREADABLE: nothing is backed up or
##   changed, and the owning store must not write it this session (its
##   `read_only`), so the only copy is never overwritten by an empty one.
##   Copies, renames and the temp-file open in write() are retried the same
##   way.

enum Status {
	## Parsed; `data` holds the object.
	OK,
	## No file (and no temp file): a first run.
	MISSING,
	## Parsed from the temp file left by an interrupted write.
	RECOVERED,
	## An older version, upgraded through the migrations.
	MIGRATED,
	## Unreadable, not JSON, or not an object (backed up to .bad).
	CORRUPT,
	## Newer, missing or unmigratable version (backed up to .bad).
	WRONG_VERSION,
	## Exists but couldn't be opened (locked): left alone, not to be written.
	UNREADABLE,
}

const VERSION_KEY: String = "version"
const TEMP_SUFFIX: String = ".tmp"
const BAD_SUFFIX: String = ".bad"
## Largest integer a JSON number (a double) holds exactly.
const MAX_SAFE_INT: float = 9007199254740991.0

## Attempts for an open, copy or rename that fails (a transient lock).
const IO_ATTEMPTS: int = 5
const IO_RETRY_MSEC: int = 40

## Test seam: when true, file copies fail (to exercise the rename fallback of
## back_up_bad()).
static var fail_copies: bool = false
## Test seam: when true, opening a file for reading fails (UNREADABLE).
static var fail_opens: bool = false


## Outcome of read().
class Result extends RefCounted:
	var status: Status = Status.MISSING
	## The parsed (and migrated) object for OK / RECOVERED / MIGRATED, else
	## empty.
	var data: Dictionary = {}

	func ok() -> bool:
		return status == Status.OK or status == Status.RECOVERED or status == Status.MIGRATED


## Read `path`, expecting a JSON object whose "version" is `version` (older
## versions go through `migrations`; see the class docs).
static func read(path: String, version: int, migrations: Dictionary = {}) -> Result:
	var res := Result.new()
	if not FileAccess.file_exists(path):
		# An interrupted write may have left only the finished temp file.
		var tmp: String = path + TEMP_SUFFIX
		if not FileAccess.file_exists(tmp):
			return res
		var tmp_bytes: Variant = _read_bytes(tmp)
		if tmp_bytes == null:
			res.status = Status.UNREADABLE  # maybe the only copy: leave it alone
			push_warning("%s: cannot open the temp file; not saving this session" % tmp)
			return res
		var parsed: Variant = _parse_bytes(tmp_bytes)
		if not parsed is Dictionary or _version_of(parsed) != version:
			return res  # unfinished temp: never trusted, overwritten by the next write
		if _rename(tmp, path) != OK:
			push_warning("%s: cannot promote the recovered temp file" % path)
		res.status = Status.RECOVERED
		res.data = parsed
		return res
	var bytes: Variant = _read_bytes(path)
	if bytes == null:
		res.status = Status.UNREADABLE
		push_warning("%s: cannot open (locked?); left as is, not saving this session" % path)
		return res
	var data: Variant = _parse_bytes(bytes)
	if not data is Dictionary:
		res.status = Status.CORRUPT
		_back_up(path, "unreadable or not a JSON object")
		return res
	var found: int = _version_of(data)
	if found == version:
		res.status = Status.OK
		res.data = data
		return res
	if found >= 0 and found < version:
		var upgraded: Variant = _migrate(data, found, version, migrations)
		if upgraded is Dictionary:
			var bak: String = "%s.v%d.bak" % [path, found]
			if not _copy(path, bak):
				_rename(path, bak)  # never overwrite the only copy
			res.status = Status.MIGRATED
			res.data = upgraded
			return res
	res.status = Status.WRONG_VERSION
	_back_up(path, "unsupported version %s" % str(data.get(VERSION_KEY)))
	return res


## Write `data` (which should contain "version") to `path` via a temp file
## and a rename. Creates the directory if needed. Returns false (with a
## warning) on failure; the previous file is then left as it was.
static func write(path: String, data: Dictionary) -> bool:
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp: String = path + TEMP_SUFFIX
	if not FileAccess.file_exists(path) and FileAccess.file_exists(tmp):
		# A finished temp from an interrupted write: keep it as the real file
		# until the new one is complete.
		if _version_of_file(tmp) >= 0:
			_rename(tmp, path)
	var f: FileAccess = null
	for _attempt in IO_ATTEMPTS:
		f = FileAccess.open(tmp, FileAccess.WRITE)
		if f != null:
			break
		OS.delay_msec(IO_RETRY_MSEC)
	if f == null:
		push_warning("%s: cannot write (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	var stored: bool = f.store_string(JSON.stringify(data, "", false))
	f.close()
	if not stored:
		push_warning("%s: write failed" % tmp)
		DirAccess.remove_absolute(tmp)
		return false
	var err: Error = _rename(tmp, path)
	if err != OK:
		push_warning("%s: cannot replace (%s)" % [path, error_string(err)])
		return false
	return true


## Keep `path` as "<path>.bad" so the caller can start fresh: a copy, or if
## copying fails, a rename (the original is then gone, but never lost).
## Returns false only if neither worked.
static func back_up_bad(path: String) -> bool:
	if _copy(path, path + BAD_SUFFIX):
		return true
	return _rename(path, path + BAD_SUFFIX) == OK


## True for a JSON number holding a whole value no larger than `max_abs`
## (which defaults to the largest exactly representable integer).
static func is_int(v: Variant, max_abs: float = MAX_SAFE_INT) -> bool:
	if typeof(v) == TYPE_INT:
		return absf(float(v)) <= max_abs
	return typeof(v) == TYPE_FLOAT and is_finite(v) and float(v) == floorf(v) and absf(v) <= max_abs


static func _back_up(path: String, reason: String) -> void:
	var saved: bool = back_up_bad(path)
	push_warning("%s: %s; starting fresh (%s)" % [path, reason,
		"copy kept as " + path + BAD_SUFFIX if saved else "could not keep a copy"])


## Copy a file by reading and writing it (retrying a locked open), so a
## failure is quiet (DirAccess.copy_absolute logs an engine error).
static func _copy(from: String, to: String) -> bool:
	if fail_copies:
		return false
	var bytes: Variant = _read_bytes(from)
	if bytes == null:
		return false
	for _attempt in IO_ATTEMPTS:
		var f: FileAccess = FileAccess.open(to, FileAccess.WRITE)
		if f != null:
			var stored: bool = f.store_buffer(bytes)
			f.close()
			return stored
		OS.delay_msec(IO_RETRY_MSEC)
	return false


## DirAccess.rename_absolute, retried while it fails (a transient lock).
static func _rename(from: String, to: String) -> Error:
	var err: Error = FAILED
	for _attempt in IO_ATTEMPTS:
		err = DirAccess.rename_absolute(from, to)
		if err == OK:
			return OK
		OS.delay_msec(IO_RETRY_MSEC)
	return err


## The file's bytes, or null if it can't be opened (retried IO_ATTEMPTS
## times). Never logs.
static func _read_bytes(path: String) -> Variant:
	for _attempt in IO_ATTEMPTS:
		if not fail_opens:
			var f: FileAccess = FileAccess.open(path, FileAccess.READ)
			if f != null:
				var bytes: PackedByteArray = f.get_buffer(f.get_length())
				f.close()
				return bytes
		OS.delay_msec(IO_RETRY_MSEC)
	return null


static func _migrate(data: Dictionary, found: int, version: int, migrations: Dictionary) -> Variant:
	var current: Dictionary = data.duplicate(true)
	for v in range(found, version):
		var step: Variant = migrations.get(v)
		if not step is Callable:
			return null
		var next: Variant = (step as Callable).call(current)
		if not next is Dictionary:
			return null
		current = next
		current[VERSION_KEY] = v + 1
	return current


## The file's JSON value, or null if it can't be read or parsed. Never logs.
static func _parse(path: String) -> Variant:
	var bytes: Variant = _read_bytes(path)
	return null if bytes == null else _parse_bytes(bytes)


## JSON value of `bytes`, or null if empty or not JSON.
static func _parse_bytes(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return json.data


## The object's integer "version", or -1.
static func _version_of(data: Dictionary) -> int:
	var v: Variant = data.get(VERSION_KEY)
	return int(v) if is_int(v, 1000000.0) and float(v) >= 0.0 else -1


static func _version_of_file(path: String) -> int:
	var data: Variant = _parse(path)
	return _version_of(data) if data is Dictionary else -1
