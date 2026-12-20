extends Prop

@export var sprite: SpriteRig2D
@export var sfx_player: AudioStreamPlayer2D
@export var particle_emitter: CPUParticles2D
@export var light: PointLight2D

var _collected: bool = false


func _on_init() -> void:
	sprite.play(&"spin")
	var level: Level = Level.of(self)
	if level and level.is_collected(_shine()):
		_collected = true
		sfx_player.stop()
		light.enabled = false
		hide()
		disabled = true
		return
	
	sprite.speed_scale = 1.0 if _kicks_out() else -1.0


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
		level.collect_shine(_shine())
	player.celebrate_shine(_kicks_out(), sprite)


func _shine() -> StringName:
	return object.uuid if object else &""


func _kicks_out() -> bool:
	var level: Level = Level.of(self)
	return level == null or level.is_kickout()
