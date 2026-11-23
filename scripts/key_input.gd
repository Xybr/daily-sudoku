class_name KeyInput
extends RefCounted
## Key helpers shared by the screens. Static, pure.


## 0-9 for a digit key (logical keycode, else the physical top-row key, so
## layouts such as AZERTY work), else -1.
static func digit(key: InputEventKey) -> int:
	var d: int = _digit(key.keycode)
	return d if d >= 0 else _digit(key.physical_keycode)


## 0-9 for a top-row or numpad digit key, else -1.
static func _digit(code: Key) -> int:
	if code >= KEY_0 and code <= KEY_9:
		return code - KEY_0
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return code - KEY_KP_0
	return -1
