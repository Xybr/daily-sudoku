class_name Daily
extends RefCounted
## Daily puzzle identity: date strings, difficulty parameters and the seed for
## a (date, difficulty) pair. Pure and static; safe from any thread.

enum Difficulty { EASY, MEDIUM, HARD }

const DIFFICULTIES: Array[int] = [Difficulty.EASY, Difficulty.MEDIUM, Difficulty.HARD]

## Lower-case keys used in seeds (and later in save files). Never change these:
## doing so changes every daily puzzle.
const KEYS: Array[String] = ["easy", "medium", "hard"]
const NAMES: Array[String] = ["Easy", "Medium", "Hard"]
## Clue count range [min, max] per difficulty (PLAN.md).
const CLUE_MIN: Array[int] = [36, 29, 25]
const CLUE_MAX: Array[int] = [40, 34, 28]

## Index = Time.Weekday (0 = Sunday) / month - 1.
const WEEKDAY_NAMES: Array[String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTH_NAMES: Array[String] = ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]

const FNV32_OFFSET: int = 0x811C9DC5
const FNV32_PRIME: int = 0x01000193
const MASK32: int = 0xFFFFFFFF


## "YYYY-MM-DD" from a dictionary with year, month and day keys (as returned
## by Time.get_date_dict_from_system()).
static func date_string(date: Dictionary) -> String:
	return "%04d-%02d-%02d" % [int(date.get("year", 0)), int(date.get("month", 0)), int(date.get("day", 0))]


## Today's local date as "YYYY-MM-DD". Pass `system_date` (a date dict) to
## override the clock, e.g. in tests.
static func today_string(system_date: Dictionary = {}) -> String:
	if system_date.is_empty():
		return date_string(Time.get_date_dict_from_system())
	return date_string(system_date)


## True for a real calendar date written exactly as "YYYY-MM-DD".
static func is_valid_date_string(text: String) -> bool:
	if text.length() != 10 or text[4] != "-" or text[7] != "-":
		return false
	var y: String = text.substr(0, 4)
	var m: String = text.substr(5, 2)
	var d: String = text.substr(8, 2)
	for part in [y, m, d]:
		for ch: String in part:
			if ch < "0" or ch > "9":
				return false
	var month: int = m.to_int()
	var day: int = d.to_int()
	return y.to_int() >= 1 and month >= 1 and month <= 12 and day >= 1 \
			and day <= days_in_month(y.to_int(), month)


static func days_in_month(year: int, month: int) -> int:
	if month == 2:
		var leap: bool = (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
		return 29 if leap else 28
	return 30 if month in [4, 6, 9, 11] else 31


## The date `days` days after (or before, if negative) a valid "YYYY-MM-DD".
## Returns "" for an invalid date.
static func add_days(date_str: String, days: int) -> String:
	if not is_valid_date_string(date_str):
		return ""
	var unix: int = Time.get_unix_time_from_datetime_string(date_str)
	return Time.get_date_string_from_unix_time(unix + days * 86400)


## "Monday 23 November 2026" for a valid "YYYY-MM-DD" (else the text as is).
static func long_date(date_str: String) -> String:
	if not is_valid_date_string(date_str):
		return date_str
	var d: Dictionary = Time.get_date_dict_from_unix_time(Time.get_unix_time_from_datetime_string(date_str))
	return "%s %d %s %d" % [WEEKDAY_NAMES[d["weekday"]], d["day"], MONTH_NAMES[d["month"] - 1], d["year"]]


## "Sun 22 Nov" for a valid "YYYY-MM-DD" (else the text as is).
static func short_date(date_str: String) -> String:
	if not is_valid_date_string(date_str):
		return date_str
	var d: Dictionary = Time.get_date_dict_from_unix_time(Time.get_unix_time_from_datetime_string(date_str))
	return "%s %d %s" % [WEEKDAY_NAMES[d["weekday"]].left(3), d["day"], MONTH_NAMES[d["month"] - 1].left(3)]


static func key(difficulty: int) -> String:
	return KEYS[difficulty]


static func display_name(difficulty: int) -> String:
	return NAMES[difficulty]


static func clue_min(difficulty: int) -> int:
	return CLUE_MIN[difficulty]


static func clue_max(difficulty: int) -> int:
	return CLUE_MAX[difficulty]


static func is_valid_difficulty(difficulty: int) -> bool:
	return difficulty >= Difficulty.EASY and difficulty <= Difficulty.HARD


## The string a puzzle's seed is derived from, e.g. "2026-11-23:medium".
static func seed_key(date_str: String, difficulty: int) -> String:
	return "%s:%s" % [date_str, key(difficulty)]


## Seed for (date, difficulty): 32-bit FNV-1a of the UTF-8 bytes of
## seed_key(). Implemented here (not String.hash()) so it can never change
## between engine versions or platforms.
static func seed_for(date_str: String, difficulty: int) -> int:
	return fnv1a32(seed_key(date_str, difficulty).to_utf8_buffer())


## 32-bit FNV-1a. The product of a 32-bit value and the 25-bit prime fits in
## 64 bits, so masking after each step keeps the arithmetic exact.
static func fnv1a32(bytes: PackedByteArray) -> int:
	var h: int = FNV32_OFFSET
	for byte in bytes:
		h = ((h ^ byte) * FNV32_PRIME) & MASK32
	return h
