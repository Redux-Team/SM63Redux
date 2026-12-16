extends Prop

const MIN_HEAL_SPEED: float = 170.0
const SPIN_BURST_SCALE: float = 60.0
const SPIN_DECAY: float = 0.04
const HEAL_DURATION: float = 0.5

@export var healing_curve: Curve
@export var sprite: SpriteRig2D
@export var heal_sfx: AudioStreamPlayer2D

var _spin_speed: float = 1.0


func _physics_process(_delta: float) -> void:
	_spin_speed = lerpf(_spin_speed, 1.0, SPIN_DECAY)
	if is_equal_approx(_spin_speed, 1.0):
		_spin_speed = 1.0
		set_physics_process(false)
	sprite.speed_scale = _spin_speed


func _on_init() -> void:
	sprite.play()


func _on_entity_check_area_player_entered(player: Player) -> void:
	var speed: float = absf(player.velocity.x)
	if speed < MIN_HEAL_SPEED:
		return
	
	var heal_percentage: float = healing_curve.sample(speed)
	var health_component: HealthComponent = player.get_component(HealthComponent)
	if health_component.get_hp() < health_component.max_hp:
		player.heal_particles.restart()
		heal_sfx.play()
	
	health_component.heal_percentage(heal_percentage, HEAL_DURATION)
	_spin_speed = heal_percentage * SPIN_BURST_SCALE
	set_physics_process(true)
