class_name Settings
extends RefCounted
## Player settings in their own file (user://settings.json by default; the
## path is injectable for tests), separate from the save, so a corrupt
## save.json can never reset them. Main loads them before any screen is
## created.
##
## File format (VERSION 1):
##   {"version": 1, "player_name": "Ann"}
## Files from before the theme followed the OS also hold "dark_mode"; it is
## ignored, and dropped on the next save.
##
## Loading is forgiving (JsonFile): a missing file is a first run; a corrupt,
## newer or unmigratable file is kept as settings.json.bad and the defaults
## are used. A field of the wrong type falls back to its default; unknown
## keys are ignored. Main thread only.
##
## The player name used to live in save.json ("settings.player_name"). Main
## moves it here once: when this file has no name, it takes the save's
## (SaveStore.legacy_player_name) and writes this file.

const DEFAULT_PATH: String = "user://settings.json"
const VERSION: int = 1
## {from_version: Callable(Dictionary) -> Dictionary}; see JsonFile.read.
const MIGRATIONS: Dictionary = {}

var path: String = DEFAULT_PATH
## How the last load_file() went (JsonFile.Status).
var load_status: JsonFile.Status = JsonFile.Status.MISSING
## The file exists but couldn't be read (JsonFile UNREADABLE, e.g. locked):
## save_file() refuses to write it for this session, so the only copy is
## never replaced by an empty one.
var read_only: bool = false
## The name last used on the results screen ("" until the first submit).
var player_name: String = ""


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


## Replace the values with the file's (defaults if it is missing or bad).
func load_file() -> void:
	player_name = ""
	var res: JsonFile.Result = JsonFile.read(path, VERSION, MIGRATIONS)
	load_status = res.status
	read_only = res.status == JsonFile.Status.UNREADABLE
	if not res.ok():
		return
	var n: Variant = res.data.get("player_name")
	if typeof(n) == TYPE_STRING:
		player_name = SaveStore.clean_name(n, "")


## Write the settings (atomically, see JsonFile). Returns success.
func save_file() -> bool:
	if read_only:
		return false
	return JsonFile.write(path, {
		"version": VERSION,
		"player_name": player_name,
	})
