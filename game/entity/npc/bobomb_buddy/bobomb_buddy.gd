class_name BobombBuddy
extends MoodyNPC

const KEY_TURN: Array[int] = [0, 1, 2, 1]
const KEY_BOB: Array[int] = [0, 0, -1]

@export var key: Sprite2D
@export_custom(PROPERTY_HINT_NONE, "suffix:fps") var key_fps: float = 10.0

var _key_x: float = 0.0
var _key_y: float = 0.0


func _ready() -> void:
	_key_x = absf(key.position.x)
	_key_y = key.position.y
	super()


func _animate(_delta: float) -> void:
	key.frame = KEY_TURN[int(_clock * key_fps) % KEY_TURN.size()]
	key.position.y = _key_y + KEY_BOB.get(body.frame % KEY_BOB.size())


func _face(flipped: bool) -> void:
	super(flipped)
	key.flip_h = flipped
	key.position.x = _key_x if flipped else -_key_x
