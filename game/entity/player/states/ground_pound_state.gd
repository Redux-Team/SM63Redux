class_name GroundPoundState
extends PlayerState

@export var hitbox: HitBox
@export var fall: GroundPoundFallState
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var cancel_cooldown: float = 0.4
## Fraction of vertical speed kept when cancelling a ground pound.
@export_range(0.0, 1.0, 0.05) var cancel_speed_scale: float = 0.75
## How long a cancel press is remembered before the fall can be cancelled.
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var cancel_buffer: float = 0.15

## Allows a ground pound to start from the air.
var enabled: bool = true

var _armed: bool = false
var _ready_frame: int = 0
var _elapsed: float = 0.0


func _enter() -> void:
	_armed = false
	_elapsed = 0.0
	_sync_hitbox()


func _tick(delta: float) -> void:
	_elapsed += delta
	_sync_hitbox()
	if _wants_cancel():
		controls.consume(&"jump")
		controls.consume(&"glide_up")
		controls.consume(&"swim_up")
		var cooldown_frames: int = ceili(cancel_cooldown * Engine.physics_ticks_per_second)
		_ready_frame = Engine.get_physics_frames() + cooldown_frames
		player.velocity.y *= cancel_speed_scale
		machine.change_state(&"Fall")


func _exit() -> void:
	_armed = false
	hitbox.disable()


func _next() -> StringName:
	return &"GroundPoundStart" if is_current() else &""


func is_striking() -> bool:
	return _armed


func wants_start() -> bool:
	return (
			not player.is_on_floor()
			and controls.is_held(&"ground_pound")
			and enabled
			and Engine.get_physics_frames() >= _ready_frame
			and not player.carry.is_holding()
	)


func is_impacting() -> bool:
	return player.velocity.y > 0.0 or fall.is_active() or machine.is_active(&"GroundPoundSlam")


func pierce() -> void:
	if not is_active():
		return
	
	if not fall.is_active():
		machine.change_state(&"GroundPoundFall")
	fall.pierce()


func _sync_hitbox() -> void:
	var armed: bool = (
			not player.is_swimming()
			and (fall.is_active() or machine.is_active(&"GroundPoundSlam"))
	)
	if armed == _armed:
		return
	
	_armed = armed
	if armed:
		hitbox.enable()
	else:
		hitbox.disable()


func _wants_cancel() -> bool:
	if not fall.is_active() or player.is_swimming():
		return false
	var window: float = minf(_elapsed, cancel_buffer)
	return (
			controls.was_pressed_within(&"jump", window)
			or controls.was_pressed_within(&"glide_up", window)
			or controls.was_pressed_within(&"swim_up", window)
	)
