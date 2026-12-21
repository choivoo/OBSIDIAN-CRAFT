class_name DayCycle
## Shared day/night curve. t in [0,1): 0 dawn, 0.25 noon, 0.5 dusk, 0.75 midnight.
const DAY_SECONDS := 1200.0
static func daylight(t: float) -> float:
	return clampf(sin(t * TAU) * 2.2 + 0.45, 0.08, 1.0)
static func is_night(t: float) -> bool: return t > 0.52 and t < 0.97
