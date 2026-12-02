class_name Settings
extends RefCounted
## Player settings in their own file (user://settings.json by default; the
## path is injectable for tests), separate from the save, so a corrupt
## save.json can never reset them. Main loads them before any screen is
## created.
##
## File format (VERSION 2, Stage 10):
##   {"version": 2, "player_name": "Ann", "sound": true, "vibration": true,
##    "theme": "system"}
## `theme` is "system" (follow the OS light / dark mode; the default),
## "light" or "dark". Version 1 files ({"version": 1, "player_name": ...})
## are migrated: the name is kept, the new fields get their defaults, and
## the original is kept as settings.json.v1.bak (JsonFile). Files from
## before the theme followed the OS also hold "dark_mode"; it is ignored,
## and dropped on the next save.
##
## Loading is forgiving (JsonFile): a missing file is a first run; a corrupt,
## newer or unmigratable file is kept as settings.json.bad and the defaults
## are used. A field of the wrong type (or an unknown theme name) falls back
## to its default; unknown keys are ignored. Main thread only.
##
## The player name used to live in save.json ("settings.player_name"). Main
## moves it here once: when this file has no name, it takes the save's
## (SaveStore.legacy_player_name) and writes this file.

enum ThemeMode { SYSTEM, LIGHT, DARK }

const DEFAULT_PATH: String = "user://settings.json"
const VERSION: int = 2
## The file's names for ThemeMode (index = ThemeMode).
const THEME_NAMES: Array[String] = ["system", "light", "dark"]

var path: String = DEFAULT_PATH
## How the last load_file() went (JsonFile.Status).
var load_status: JsonFile.Status = JsonFile.Status.MISSING
## The file exists but couldn't be read (JsonFile UNREADABLE, e.g. locked):
## save_file() refuses to write it for this session, so the only copy is
## never replaced by an empty one.
var read_only: bool = false
## The name last used on the results screen ("" until the first submit).
var player_name: String = ""
## Sounds on (quiet by default; see Feedback).
var sound: bool = true
## Vibration on (phones and tablets only; see Feedback).
var vibration: bool = true
## Light / dark: follow the OS (SYSTEM) or fixed.
var theme: ThemeMode = ThemeMode.SYSTEM


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


## {from_version: Callable(Dictionary) -> Dictionary}; see JsonFile.read.
static func migrations() -> Dictionary:
	return {1: _from_v1}


## Version 1 -> 2: the name stays; sound, vibration and theme are new (their
## defaults).
static func _from_v1(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if data.has("player_name"):
		out["player_name"] = data["player_name"]
	out["sound"] = true
	out["vibration"] = true
	out["theme"] = THEME_NAMES[ThemeMode.SYSTEM]
	return out


## Replace the values with the file's (defaults if it is missing or bad).
func load_file() -> void:
	player_name = ""
	sound = true
	vibration = true
	theme = ThemeMode.SYSTEM
	var res: JsonFile.Result = JsonFile.read(path, VERSION, migrations())
	load_status = res.status
	read_only = res.status == JsonFile.Status.UNREADABLE
	if not res.ok():
		return
	var n: Variant = res.data.get("player_name")
	if typeof(n) == TYPE_STRING:
		player_name = SaveStore.clean_name(n, "")
	var s: Variant = res.data.get("sound")
	if typeof(s) == TYPE_BOOL:
		sound = s
	var v: Variant = res.data.get("vibration")
	if typeof(v) == TYPE_BOOL:
		vibration = v
	var th: Variant = res.data.get("theme")
	if typeof(th) == TYPE_STRING and THEME_NAMES.has(th):
		theme = THEME_NAMES.find(th) as ThemeMode


## Write the settings (atomically, see JsonFile). Returns success.
func save_file() -> bool:
	if read_only:
		return false
	return JsonFile.write(path, {
		"version": VERSION,
		"player_name": player_name,
		"sound": sound,
		"vibration": vibration,
		"theme": THEME_NAMES[theme],
	})
