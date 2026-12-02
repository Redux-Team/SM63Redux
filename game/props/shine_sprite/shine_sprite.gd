extends Prop

@export var sprite: SpriteRig2D
@export var sfx_player: AudioStreamPlayer2D
@export var particle_emitter: CPUParticles2D
@export var light: PointLight2D

var _collected: bool = false


func _on_init() -> void:
	sprite.play(&"spin")
	_apply_spin()


func _on_property_changed(key: StringName, _value: Variant) -> void:
	if key == &"kickout":
		_apply_spin()


func _on_area_2d_body_entered(colliding_body: Node2D) -> void:
	if _collected or not colliding_body is Player:
		return
	
	var player: Player = colliding_body as Player
	if player.is_dead():
		return
	
	_collected = true
	light.enabled = false
	sfx_player.stop()
	particle_emitter.emitting = false
	particle_emitter.hide()
	var level: Level = Level.of(self)
	if level:
		level.collect_shine(get_property(&"scenario_id", 0))
	player.celebrate_shine(get_property(&"kickout", true), sprite)


func _apply_spin() -> void:
	sprite.speed_scale = 1.0 if get_property(&"kickout", true) else -1.0
