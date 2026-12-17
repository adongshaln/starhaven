extends RefCounted

const OPEN_DURATION := 0.30
const CLOSE_DURATION := 0.50


static func approach(value: float, opened: bool, delta: float, immediate: bool = false) -> float:
	var target: float = 1.0 if opened else 0.0
	if immediate:
		return target
	var current: float = 0.0 if is_nan(value) else clampf(value, 0.0, 1.0)
	if is_nan(delta) or delta <= 0.0:
		return current
	var duration: float = OPEN_DURATION if opened else CLOSE_DURATION
	return clampf(move_toward(current, target, delta / duration), 0.0, 1.0)
