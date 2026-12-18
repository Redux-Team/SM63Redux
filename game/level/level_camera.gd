class_name LevelCamera
extends Camera2D

const MAX_SLIDES: int = 4
const DEPENETRATE_STEPS: int = 8
const PHYSICS_PRIORITY: int = 100
const BLOCK_EPSILON: float = 0.01
const LIMIT_REACH: float = 4096.0
const LN2: float = 0.6931472
const LIMIT_DIRECTIONS: Array[Vector2] = [
	Vector2.LEFT,
	Vector2.RIGHT,
	Vector2.UP,
	Vector2.DOWN,
]

@export var target: CharacterBody2D
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var follow_halflife: float = 0.14
@export_group("Look Ahead")
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var look_ahead_time: float = 0.45
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var look_ahead_max: float = 96.0
@export_custom(PROPERTY_HINT_NONE, "suffix:s")
var look_ahead_halflife: float = 0.35
@export_custom(PROPERTY_HINT_NONE, "suffix:s")
var turbo_look_ahead_time: float = 0.6
@export_custom(PROPERTY_HINT_NONE, "suffix:px")
var turbo_look_ahead_max: float = 200.0
@export_group("Vertical Bias")
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var ground_bias: float = -20.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var fall_bias: float = 56.0
@export_range(0.0, 1.0, 0.05) var fall_start_ratio: float = 0.4
@export_range(0.0, 1.0, 0.05) var fall_full_ratio: float = 1.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s")
var fall_reference_speed: float = 740.0
@export_range(0.0, 1.0, 0.05) var fall_catch_up: float = 0.4
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var fall_halflife: float = 0.5
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var fall_floor_margin: float = 48.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var fall_floor_softness: float = 40.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var fall_probe_length: float = 256.0
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var bias_halflife: float = 0.7
@export_group("Zoom")
@export var zoom_min: float = 1.0
@export var zoom_max: float = 3.0
@export var zoom_step: float = 0.5
@export var zoom_smoothing_speed: float = 10.0
@export_group("Stoppers")
@export_flags_2d_physics var stopper_mask: int = 4096
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var stopper_inset: float = 1.0
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var release_halflife: float = 0.12

var controls_locked: bool = false
var lowest_center: float = INF
var frozen: bool = false

var _previous: Vector2
var _current: Vector2
var _lead: Vector2
var _catch_up: float = 0.0
var _room: float = INF
var _focus: Vector2
var _desired: Vector2
var _resolved_previous: Vector2
var _resolved_current: Vector2
var _blocked: Vector2
var _correction: Vector2
var _limit_min: Vector2 = -Vector2.INF
var _limit_max: Vector2 = Vector2.INF
var _stopper: CharacterBody2D
var _view_box: RectangleShape2D
var _target_zoom: float = 0.0
var _smoothed_zoom: float = 1.0
var _zoom_scale: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _zoom_tween: Tween
var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0
var _shake_ease_out: float = 0.0
var _shake_ease_in: float = 0.0
var _locked: bool = false


func _ready() -> void:
	process_physics_priority = PHYSICS_PRIORITY
	_target_zoom = zoom.x
	_smoothed_zoom = zoom.x
	_view_box = RectangleShape2D.new()
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = _view_box
	_stopper = CharacterBody2D.new()
	_stopper.top_level = true
	_stopper.collision_layer = 0
	_stopper.collision_mask = stopper_mask
	_stopper.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stopper.add_child(collision)
	add_child(_stopper)


func _process(delta: float) -> void:
	_smoothed_zoom = lerpf(_smoothed_zoom, _target_zoom, 1.0 - exp(-zoom_smoothing_speed * delta))
	zoom = Vector2.ONE * _smoothed_zoom * _zoom_scale
	if not is_instance_valid(target):
		return
	
	offset = _shake_offset(delta) + _pan
	if _locked:
		return
	
	var followed: Vector2 = _previous.lerp(_current, Engine.get_physics_interpolation_fraction())
	_focus = Vector2(
			Motion.damp(_focus.x, followed.x, follow_halflife, delta),
			Motion.damp(_focus.y, followed.y, follow_halflife, delta),
	)
	var turbo: bool = target is Player and (target as Player).fludd.is_turbo_active()
	var reach: float = turbo_look_ahead_max if turbo else look_ahead_max
	var lead: float = clampf((target.velocity.x * (turbo_look_ahead_time if turbo else look_ahead_time)), -reach, reach)
	_lead.x = Motion.damp(_lead.x, lead, look_ahead_halflife, delta)
	var falling: float = _fall_amount()
	var halflife: float = bias_halflife if target.is_on_floor() else fall_halflife
	_lead.y = Motion.damp(_lead.y, _vertical_bias(falling), halflife, delta)
	var lag: float = maxf(target.velocity.y, 0.0) * follow_halflife / LN2
	_catch_up = Motion.damp(_catch_up, falling * fall_catch_up * lag, follow_halflife, delta)
	_desired = _focus + _lead + Vector2(0.0, _catch_up)
	var resolved: Vector2 = _resolved_previous.lerp(_resolved_current, Engine.get_physics_interpolation_fraction())
	var correction: Vector2 = Vector2(
			resolved.x - _desired.x if _blocked.x > 0.0 else 0.0, resolved.y - _desired.y if _blocked.y > 0.0 else 0.0
	)
	_correction = Vector2(_release(_correction.x, correction.x, delta), _release(_correction.y, correction.y, delta))
	var growth: Vector2 = (_view_size() - _view_box.size) / 2.0
	global_position = (_desired + _correction).clamp(_limit_min + growth, _limit_max - growth)
	global_position.y = minf(global_position.y, lowest_center)
	force_update_scroll()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(target):
		return
	
	_previous = _current
	_current = target.global_position
	if frozen:
		return
	
	_room = _measure_room()
	
	_resolved_previous = _resolved_current
	_resolved_current = _resolve(_desired)
	var correction: Vector2 = _resolved_current - _desired
	_blocked = Vector2(float(absf(correction.x) > BLOCK_EPSILON), float(absf(correction.y) > BLOCK_EPSILON))
	_measure_limits()


func _unhandled_input(event: InputEvent) -> void:
	if controls_locked:
		return
	if event.is_action_pressed(&"camera_zoom_in"):
		_target_zoom = clampf(_target_zoom + zoom_step, zoom_min, zoom_max)
	elif event.is_action_pressed(&"camera_zoom_out"):
		_target_zoom = clampf(_target_zoom - zoom_step, zoom_min, zoom_max)
	else:
		return
	
	get_viewport().set_input_as_handled()


func follow(body: CharacterBody2D) -> void:
	target = body
	_previous = body.global_position
	_current = body.global_position
	_focus = body.global_position
	_lead = Vector2(0.0, ground_bias)
	_catch_up = 0.0
	_room = INF
	_desired = _focus + _lead
	_resolved_previous = _desired
	_resolved_current = _desired
	_blocked = Vector2.ZERO
	_correction = Vector2.ZERO
	_limit_min = -Vector2.INF
	_limit_max = Vector2.INF
	_stopper.global_position = _desired
	global_position = _desired
	offset = Vector2.ZERO
	reset_smoothing()


func lock() -> void:
	_locked = true


func unlock() -> void:
	_locked = false


func tween_view(view_scale: float, pan: Vector2, duration: float, curve: Curve = null) -> void:
	if _zoom_tween:
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.tween_method(_apply_view.bind(_zoom_scale, view_scale, _pan, pan, curve), 0.0, 1.0, duration)


func shake(strength: float, duration: float, ease_out: float = INF, ease_in: float = 0.0) -> void:
	if not Settings.gameplay.screen_shake.current_value:
		return
	
	_shake_strength = strength
	_shake_duration = duration
	_shake_elapsed = 0.0
	_shake_ease_out = minf(ease_out, duration)
	_shake_ease_in = minf(ease_in, duration)


func _resolve(desired: Vector2) -> Vector2:
	_view_box.size = _view_size()
	for i: int in DEPENETRATE_STEPS:
		_stopper.move_and_collide(Vector2.ZERO)
	
	var motion: Vector2 = desired - _stopper.global_position
	for i: int in MAX_SLIDES:
		var hit: KinematicCollision2D = _stopper.move_and_collide(motion)
		if hit == null:
			break
		motion = hit.get_remainder().slide(hit.get_normal())
		if motion.is_zero_approx():
			break
	
	return _stopper.global_position


func _view_size() -> Vector2:
	return (get_viewport_rect().size / zoom - Vector2.ONE * stopper_inset * 2.0).maxf(1.0)


func _release(shown: float, target: float, delta: float) -> float:
	if absf(target) >= absf(shown) or target * shown < 0.0:
		return target
	
	return Motion.damp(shown, target, release_halflife, delta)


func _measure_limits() -> void:
	var origin: Vector2 = _stopper.global_position
	var reach: Dictionary[Vector2, float] = {}
	var hit: KinematicCollision2D = KinematicCollision2D.new()
	for direction: Vector2 in LIMIT_DIRECTIONS:
		var blocked: bool = _stopper.test_move(_stopper.global_transform, direction * LIMIT_REACH, hit)
		reach[direction] = hit.get_travel().length() if blocked else INF
	
	_limit_min = Vector2(origin.x - reach[Vector2.LEFT], origin.y - reach[Vector2.UP])
	_limit_max = Vector2(origin.x + reach[Vector2.RIGHT], origin.y + reach[Vector2.DOWN])


func _vertical_bias(falling: float) -> float:
	if target.is_on_floor():
		return ground_bias
	
	return lerpf(_lead.y, _fall_lean(), falling) if falling > 0.0 else _lead.y


func _measure_room() -> float:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			target.global_position, target.global_position + Vector2(0.0, fall_probe_length), target.collision_mask,
			[target.get_rid()]
	)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	
	return (hit["position"] as Vector2).y - target.global_position.y - fall_floor_margin


func _fall_lean() -> float:
	var gap: float = absf(fall_bias - _room)
	if gap >= fall_floor_softness:
		return maxf(minf(fall_bias, _room), ground_bias)
	
	var blend: float = (fall_floor_softness - gap) / fall_floor_softness
	var lean: float = minf(fall_bias, _room) - blend * blend * fall_floor_softness * 0.25
	return maxf(lean, ground_bias)


func _fall_amount() -> float:
	if target.is_on_floor():
		return 0.0
	
	var cap: float = fall_reference_speed
	if target is Player:
		cap = minf(cap, (target as Player).get_fall_speed_cap())
	return smoothstep(fall_start_ratio, fall_full_ratio, target.velocity.y / cap)


func _apply_view(progress: float, from_scale: float, to_scale: float, from_pan: Vector2, to_pan: Vector2, curve: Curve) -> void:
	var weight: float = curve.sample(progress) if curve else 1.0 - pow(1.0 - progress, 3.0)
	_zoom_scale = lerpf(from_scale, to_scale, weight)
	_pan = from_pan.lerp(to_pan, weight)


func _shake_offset(delta: float) -> Vector2:
	if _shake_elapsed >= _shake_duration:
		return Vector2.ZERO
	
	_shake_elapsed += delta
	var in_left: float = 1.0 - _fraction(_shake_elapsed, _shake_ease_in)
	var out_done: float = 1.0 - _fraction(_shake_duration - _shake_elapsed, _shake_ease_out)
	var decay: float = (1.0 - in_left * in_left) * (1.0 - out_done * out_done)
	var angle: float = _shake_elapsed * 60.0
	return Vector2(cos(angle * 1.3), sin(angle)) * _shake_strength * decay


func _fraction(time: float, window: float) -> float:
	return clampf(time / window, 0.0, 1.0) if window > 0.0 else 1.0
