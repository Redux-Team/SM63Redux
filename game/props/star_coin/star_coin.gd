extends Prop

const OFFSCREEN_MARGIN: float = 48.0

@export var sprite: AnimatedSprite2D
@export var area: Area2D
@export var burst: ParticleEmitter
@export var sparkle: ParticleEmitter
@export var animation_player: AnimationPlayer
@export var collected_z: int = 100
@export var hop_height: float = 22.0
@export var gravity: float = 560.0
@export var pickup_sfx: AudioStreamPlayer2D

var _collected: bool = false
var _velocity: float = 0.0


func _on_init() -> void:
	set_process(false)
	sprite.play(&"spin")
	var level: Level = Level.of(self)
	if level and level.is_collected(_star_coin()):
		_collected = true
		hide()
		disabled = true
		return
	
	area.body_entered.connect(_on_body_entered)
	animation_player.animation_finished.connect(_finish.unbind(1))


func _process(delta: float) -> void:
	sprite.position.y += (_velocity + gravity * delta * 0.5) * delta
	_velocity += gravity * delta
	var bottom: float = get_viewport_rect().size.y + OFFSCREEN_MARGIN
	if _velocity > 0.0 and sprite.get_global_transform_with_canvas().origin.y > bottom:
		_finish()


func _finish() -> void:
	set_process(false)
	hide()


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body is Player or (body as Player).is_dead():
		return
	
	_collected = true
	area.set_deferred(&"monitoring", false)
	var level: Level = Level.of(self)
	if level:
		level.collect_star_coin(_star_coin())
	sparkle.emitting = false
	_burst()
	z_index = collected_z
	_velocity = -sqrt(2.0 * gravity * hop_height)
	set_process(true)
	animation_player.play(&"collect")


func _burst() -> void:
	var emitter: ParticleEmitter = burst
	pickup_sfx.play()
	burst = null
	emitter.get_parent().remove_child(emitter)
	Spawner.spawn_near(self, emitter)
	emitter.global_position = global_position
	emitter.restart()


func _star_coin() -> StringName:
	return object.uuid if object else &""
