class_name Toad
extends MoodyNPC

const TALKS_LIKE: Dictionary[StringName, StringName] = { &"rage": &"angry" }
const RAGE_SHAKE: float = 0.5
const RAGE_SHAKE_SPEED: float = 45.0
const RAGE_SWELL: float = 0.07
const RAGE_SWELL_TIME: float = 0.15
const HEAD_TOP: float = 13.0

@export var talk_sheets: Dictionary[StringName, Texture2D]
@export var rage_material: Material
@export_custom(PROPERTY_HINT_NONE, "suffix:fps") var talk_fps: float = 8.0

var _shake: Vector2 = Vector2.ZERO
var _swell: float = 0.0
var _swell_tween: Tween


func _wear_face() -> void:
	var raging: bool = _mood == &"rage"
	head.material = rage_material if raging else null
	if not raging:
		_shake = Vector2.ZERO
	_swell_to(RAGE_SWELL if raging else 0.0)
	
	var talk: StringName = TALKS_LIKE.get(_mood, _mood)
	if _talking and talk_sheets.has(talk):
		head.texture = talk_sheets[talk]
		@warning_ignore("integer_division")
		head.hframes = maxi(head.texture.get_width() / head.texture.get_height(), 1)
		head.frame = 0
		return
	super()


func _animate(_delta: float) -> void:
	if head.hframes > 1 and _talking and head.texture != head_sheet:
		head.frame = int(_clock * talk_fps) % head.hframes
	if _mood == &"rage":
		var t: float = _clock * RAGE_SHAKE_SPEED
		_shake = Vector2(
				sin(t) + sin(t * 1.7 + 1.3) * 0.6,
				sin(t * 1.3 + 2.1) + sin(t * 2.3 + 0.4) * 0.5,
		) / 1.6 * RAGE_SHAKE
	head.scale = Vector2.ONE * (1.0 + _swell)


func _head_offset() -> Vector2:
	return Vector2(0.0, HEAD_TOP * _swell) + _shake


func _swell_to(amount: float) -> void:
	if is_equal_approx(amount, _swell):
		return
	if _swell_tween and _swell_tween.is_valid():
		_swell_tween.kill()
	_swell_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_swell_tween.tween_property(self, ^"_swell", amount, RAGE_SWELL_TIME)
