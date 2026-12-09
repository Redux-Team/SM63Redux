@tool
class_name DialogPopEffect
extends RichTextEffect

const POP_TIME: float = 0.09
const RISE: float = 3.0
const START_SCALE: float = 0.6
const OVERSHOOT: float = 1.2
const GLYPH_MIDDLE: Vector2 = Vector2(3.0, -4.0)

var bbcode: String = "pop"
var reveal_times: PackedFloat64Array = []


static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func _process_custom_fx(char_fx: CharFXTransform) -> bool:
	var index: int = char_fx.range.x
	if index < 0 or index >= reveal_times.size():
		return true
	
	var age: float = clampf((now() - reveal_times[index]) / POP_TIME, 0.0, 1.0)
	if age >= 1.0:
		return true
	
	var settle: float = 1.0 - pow(1.0 - age, 3.0)
	char_fx.offset.y += RISE * (1.0 - settle)
	var size: float = lerpf(START_SCALE, 1.0, _spring(age))
	char_fx.transform *= Transform2D(0.0, Vector2.ONE * size, 0.0, GLYPH_MIDDLE * (1.0 - size))
	return true


func _spring(t: float) -> float:
	var back: float = t - 1.0
	return 1.0 + (OVERSHOOT + 1.0) * back * back * back + OVERSHOOT * back * back
