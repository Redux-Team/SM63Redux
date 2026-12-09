class_name ReadState
extends PlayerState

@export var walk_animation: StringName = &"read_walk"
@export var read_animation: StringName = &"read"
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s") var walk_speed: float = 70.0

var _target_x: float = 0.0
var _reading: bool = false


func _enter() -> void:
	player.lock_flipping = true
	player.velocity = Vector2.ZERO
	sprite.speed_scale = 1.0


func _exit() -> void:
	player.lock_flipping = false
	_reading = false


func _tick(delta: float) -> void:
	var x: float = player.global_position.x
	if absf(_target_x - x) > 0.5:
		player.global_position.x = move_toward(x, _target_x, walk_speed * delta)
		_play(walk_animation)
	else:
		player.global_position.x = _target_x
		_play(read_animation)


func _next() -> StringName:
	return &"" if _reading else &"Idle"


func begin(x: float) -> void:
	_target_x = x
	_reading = true
	machine.change_state(&"Read")


func finish() -> void:
	_reading = false


func _play(animation: StringName) -> void:
	if sprite.current_animation != animation:
		sprite.play(animation)
