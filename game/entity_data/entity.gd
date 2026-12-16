## Base entity class, can hold [EntityComponent]s as well as
@warning_ignore_start("unused_parameter", "unused_private_class_variable")
@abstract class_name Entity
extends CharacterBody2D

const STEP_EPSILON: float = 0.05
const WEDGE_ANGLE_MARGIN: float = 0.01
const WEDGE_PRESS: float = 60.0

@export var sprite: SpriteRig2D
@export var components_root: Node
@export var collision_shapes: Array[CollisionShape2D]
@export var machine: StateMachine
@export var water_check: WaterCheckArea
@export var step_height: float = 8.0
## Objects off screen are suspended by [LevelCuller]. Turn this off for anything
## that must keep running out of view, such as a platform carrying the player or
## a timed hazard.
@export var cull_when_offscreen: bool = true


var object: GameObject
var components: Array[EntityComponent]
var drops_rewards: bool = true
var last_move_velocity: Vector2 = Vector2.ZERO

## Helper variable which takes into account the [member sprite]'s flip_h
## property.
var local_velocity: Vector2:
	get():
		if not sprite:
			return velocity
		
		return Vector2(velocity.x * (-1 if sprite.flip_h else 1), velocity.y)
	set(lv):
		if not sprite:
			velocity = lv
			return
		
		velocity = Vector2(lv.x * (-1 if sprite.flip_h else 1), lv.y)
var _velocity_lock: bool = false
var _dropped: bool = false
var _gravity: GravityComponent
var _step_hit: KinematicCollision2D = KinematicCollision2D.new()
var _step_params: PhysicsTestMotionParameters2D = PhysicsTestMotionParameters2D.new()
var _step_result: PhysicsTestMotionResult2D = PhysicsTestMotionResult2D.new()


func _ready() -> void:
	floor_snap_length = 7
	floor_constant_speed = true
	if components_root:
		for child: Node in components_root.get_children():
			if child is EntityComponent:
				child.entity = self
	
	_gravity = get_component(GravityComponent) as GravityComponent
	object = _find_object()
	if object:
		object.value_changed.connect(_on_property_changed)
	_on_init()


func _physics_process(delta: float) -> void:
	_on_tick(delta)
	if Engine.is_editor_hint():
		return
	
	last_move_velocity = velocity
	if _velocity_lock or (velocity == Vector2.ZERO and collision_mask == 0 and (not _gravity or not _gravity.enabled)):
		return
	
	_try_step()
	if _gravity:
		move_and_slide_with_gravity()
	else:
		move_and_slide()


func get_property(key: StringName) -> Variant:
	return object.get_value(key) if object else null


func set_property(key: StringName, value: Variant) -> void:
	if object:
		object.set_value(key, value)


func get_component(type: Script) -> EntityComponent:
	if not components_root:
		return null
	for child: Node in components_root.get_children():
		if is_instance_of(child, type):
			return child as EntityComponent
	return null


func has_component(type: Script) -> bool:
	return get_component(type) != null


func is_in_air() -> bool:
	return not (is_on_floor() or is_on_wall() or is_on_ceiling())


func is_on_anything() -> bool:
	return is_on_floor() or is_on_wall() or is_on_ceiling()


func is_dead() -> bool:
	if not has_component(HealthComponent):
		push_warning("is_dead() checked against entity without health component!")
		return false
	else:
		var health: HealthComponent = get_component(HealthComponent) as HealthComponent
		return health.get_hp() <= 0


func is_path_blocked(direction: float, ledge_l: RayCast2D, ledge_r: RayCast2D) -> bool:
	if is_zero_approx(direction):
		return false
	if is_on_wall() and get_wall_normal().x * direction < 0.0:
		return true
	if not is_on_floor():
		return false
	
	var ledge: RayCast2D = ledge_r if direction > 0.0 else ledge_l
	return ledge != null and not ledge.is_colliding()


func get_terrain() -> StringName:
	return &""


func get_sound_terrain() -> StringName:
	return get_terrain()


func redirect_state(_from: State, to: StringName) -> StringName:
	return to


func get_debug_text() -> String:
	return ""


func is_in_water() -> bool:
	if not water_check:
		push_error("Tried checking if submerged without water check area!")
		return false
	
	return water_check.is_in_water()


func get_attribute_scale(_attribute: StringName) -> float:
	return 1.0


func is_intangible() -> bool:
	return false


func is_harmless() -> bool:
	return false


func ignores_hit(_hitbox: HitBox) -> bool:
	return false


func bounce_off_squish() -> void:
	velocity.y = HitBox.SQUISH_BOUNCE_VELOCITY


func damage(amount: float, type: HitBox.DamageType, source: Node2D = null) -> void:
	var invulnerability: InvulnerabilityComponent = get_component(InvulnerabilityComponent)
	if not invulnerability or invulnerability.can_receive(type):
		force_damage(amount, type, source)


func force_damage(amount: float, type: HitBox.DamageType, source: Node2D = null) -> void:
	var health: HealthComponent = get_component(HealthComponent)
	if not health:
		return
	health.damage(amount, type)
	_on_damage(amount, type, source)
	if health.hp <= 0.0:
		_on_death(type, source)


func kill() -> void:
	var health: HealthComponent = get_component(HealthComponent)
	if not health:
		return
	health.hp = 0.0
	_on_death(HitBox.DamageType.GENERIC)


func disable() -> void:
	_velocity_lock = true
	_set_components_enabled(false)


func enable() -> void:
	_velocity_lock = false
	_set_components_enabled(true)


func is_disabled() -> bool:
	return _velocity_lock


func get_active_state_uptime() -> float:
	return machine.get_state().time if machine and machine.get_state() else 0.0


func move_and_slide_with_gravity() -> void:
	if not _gravity:
		return
	var angle: float = _gravity.get_angle()
	velocity = velocity.rotated(angle)
	move_and_slide()
	_settle_in_wedge()
	velocity = velocity.rotated(-angle)
	if sprite:
		up_direction = Vector2.UP.rotated(angle)
		if rotation != angle:
			rotation = angle


func drop() -> void:
	if _dropped:
		return
	
	_dropped = true
	Drop.release_all(self, drops_rewards)


func die() -> void:
	drop()
	queue_free()


func _find_object() -> GameObject:
	var current: Node = get_parent()
	while current:
		if current is GameObject:
			return current
		current = current.get_parent()
	
	return null


func _set_components_enabled(value: bool) -> void:
	if not components_root:
		return
	for child: Node in components_root.get_children():
		var component: EntityComponent = child as EntityComponent
		if component:
			component.enabled = value


func _settle_in_wedge() -> void:
	if is_on_floor() or velocity.dot(up_direction) > 0.0:
		return
	
	var side_axis: Vector2 = up_direction.orthogonal()
	var one_side: Vector2 = Vector2.ZERO
	var other_side: Vector2 = Vector2.ZERO
	for i: int in get_slide_collision_count():
		var normal: Vector2 = get_slide_collision(i).get_normal()
		if normal.dot(up_direction) <= 0.0:
			continue
		if normal.dot(side_axis) > 0.0:
			one_side = normal
		elif normal.dot(side_axis) < 0.0:
			other_side = normal
	if one_side == Vector2.ZERO or other_side == Vector2.ZERO:
		return
	var together: Vector2 = (one_side + other_side).normalized()
	if absf(together.angle_to(up_direction)) > floor_max_angle:
		return
	
	var limit: float = floor_max_angle
	var kept: Vector2 = velocity
	floor_max_angle = maxf(
			absf(one_side.angle_to(up_direction)), absf(other_side.angle_to(up_direction))
	) + WEDGE_ANGLE_MARGIN
	velocity = -up_direction * WEDGE_PRESS
	move_and_slide()
	floor_max_angle = limit
	velocity = kept - up_direction * minf(kept.dot(up_direction), 0.0)


func _try_step() -> void:
	if is_zero_approx(velocity.x) or not is_on_floor():
		return
	
	var reach: Vector2 = Vector2(
			(signf(velocity.x) * maxf(absf(velocity.x) * get_physics_process_delta_time(), 1.0)), 0.0
	)
	if not test_move(global_transform, reach, _step_hit) or _step_hit.get_angle(up_direction) <= floor_max_angle:
		return
	
	var lift: Vector2 = up_direction * (step_height + safe_margin * 2.0)
	if test_move(global_transform, lift):
		return
	
	var lifted: Transform2D = global_transform.translated(lift)
	if test_move(lifted, reach):
		return
	
	_step_params.from = lifted.translated(reach)
	_step_params.motion = -lift
	if (
			not PhysicsServer2D.body_test_motion(get_rid(), _step_params, _step_result)
			or (absf(_step_result.get_collision_normal().angle_to(up_direction)) > floor_max_angle)
	):
		return
	
	var rise: float = lift.length() - _step_result.get_travel().length() + safe_margin
	if rise > STEP_EPSILON:
		global_position += up_direction * rise


func _on_init() -> void:
	pass


func _on_tick(delta: float) -> void:
	pass


func _on_death(type: HitBox.DamageType, source: Node2D = null) -> void:
	die()


func _on_damage(amount: float, type: HitBox.DamageType, source: Node2D = null) -> void:
	pass


func _on_property_changed(_key: StringName, _value: Variant) -> void:
	pass
