class_name PlayerWater
extends Node

@export var player: Player
## Multiplier on gravity while the water check reports the player as submerged.
@export var gravity_scale: float = 0.1
@export_flags_2d_physics var surface_layers: int = 8192
## Audio effects added to [member effect_buses] while underwater and removed on exit.
@export var bus_effects: Array[AudioEffect]
@export var effect_buses: Array[StringName] = [&"SFX", &"Player"]
@export_group("Splash", "splash_")
@export var splash_scene: PackedScene
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s") var splash_min_speed: float = 60.0
@export_group("Skim", "skim_")
@export var skim_particles: CPUParticles2D
@export_custom(PROPERTY_HINT_NONE, "suffix:px/s") var skim_min_speed: float = 120.0
@export var skim_strength: float = 4.0


func _physics_process(delta: float) -> void:
	var below: CollisionObject2D = _get_surface()
	var skimming: bool = below != null and absf(player.velocity.x) >= skim_min_speed
	skim_particles.emitting = skimming
	var water: WaterSurface = WaterSurface.of(below) if skimming else null
	if water:
		water.disturb(skim_particles.global_position, player.velocity, 0.0, skim_strength * delta)


func _exit_tree() -> void:
	_remove_bus_effects()


func set_surface_solid(solid: bool) -> void:
	if solid:
		player.collision_mask |= surface_layers
		player.floor_raycast.collision_mask |= surface_layers
	else:
		player.collision_mask &= ~surface_layers
		player.floor_raycast.collision_mask &= ~surface_layers


func is_on_surface() -> bool:
	return _get_surface() != null


func _on_water_entered() -> void:
	_splash()
	if player.has_cap(&"ignores_water"):
		player.velocity *= player.get_attribute_scale(&"water_entry_damping")
	_remove_bus_effects()
	for bus: StringName in effect_buses:
		for effect: AudioEffect in bus_effects:
			AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), effect)


func _on_water_exited() -> void:
	_splash()
	_remove_bus_effects()


func _remove_bus_effects() -> void:
	for bus: StringName in effect_buses:
		var index: int = AudioServer.get_bus_index(bus)
		for i: int in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			if AudioServer.get_bus_effect(index, i) in bus_effects:
				AudioServer.remove_bus_effect(index, i)


func _get_surface() -> CollisionObject2D:
	if not player.is_on_floor():
		return null
	
	var below: CollisionObject2D = player.floor_raycast.get_collider() as CollisionObject2D
	if below and below.collision_layer & surface_layers:
		return below
	
	for i: int in player.get_slide_collision_count():
		var collision: KinematicCollision2D = player.get_slide_collision(i)
		var body: CollisionObject2D = collision.get_collider() as CollisionObject2D
		if body and body.collision_layer & surface_layers:
			return body
	
	return null


func _splash() -> void:
	if not splash_scene or absf(player.velocity.y) < splash_min_speed:
		return
	
	var splash: WaterSplash = splash_scene.instantiate() as WaterSplash
	splash.speed = absf(player.velocity.y)
	Spawner.spawn_near(player.water_check, splash)
