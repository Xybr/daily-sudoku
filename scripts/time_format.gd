class_name TimeFormat
extends RefCounted
## Time display (PLAN.md: `mm:ss`, `h:mm:ss` from one hour). Static, pure.


## Whole seconds as "mm:ss" (e.g. "04:12"), or "h:mm:ss" from one hour.
## Negative input counts as 0. With `short_minutes`, minutes below an hour
## aren't zero-padded ("1:00", for penalties such as "+1:00").
static func format_time(seconds: int, short_minutes: bool = false) -> String:
	var s: int = maxi(0, seconds)
	var h: int = floori(s / 3600.0)
	var m: int = floori((s % 3600) / 60.0)
	var sec: int = s % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, sec]
	return ("%d:%02d" if short_minutes else "%02d:%02d") % [m, sec]


## A penalty as "+m:ss" (e.g. "+1:30"), or "" for none.
static func format_penalty(seconds: int) -> String:
	return "" if seconds <= 0 else "+" + format_time(seconds, true)
