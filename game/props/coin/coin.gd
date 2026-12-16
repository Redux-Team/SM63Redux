class_name Coin
extends Entity

const EXPLODE_SPREAD: float = 15.0
const EXPLODE_STRENGTH: float = 200.0
const HIT_BOX_LAYER: int = 5
const SHELL_HIT_ID: String = "koopa_shell"

@export var particle_emitter: ParticleEmitter
@export var sfx_player: AudioStreamPlayer2D
@export var entity_check_area: EntityCheckArea
@export var gravity_component: GravityComponent
@export var explode_on_spawn: bool

var spawn_direction: float = NAN


func _on_init() -> void:
	scale = Vector2.ONE
	sprite.play(&"default")
	entity_check_area.set_collision_mask_value(HIT_BOX_LAYER, true)
	if not entity_check_area.area_entered.is_connected(_on_check_area_area_entered):
		entity_check_area.area_entered.connect(_on_check_area_area_entered)
	if explode_on_spawn:
		var spread: float = (
				randf_range(-EXPLODE_SPREAD, EXPLODE_SPREAD)
				if is_nan(spawn_direction)
				else spawn_direction * EXPLODE_SPREAD
		)
		explode(spread, EXPLODE_STRENGTH)


func explode(strength_x: float = 0.0, strength_y: float = 0.0) -> void:
	velocity = Vector2(
			strength_x * randf_range(0.5, 6.0), -strength_y * randf_range(0.5, 1.5)
	) / (10.0 if is_in_water() else 1.0)
	gravity_component.enabled = true


func reward(player: Player, coins: int, power: int, fludd_power: float) -> void:
	var level: Level = Level.of(self)
	if level:
		level.collect_coin(&"yellow", coins)
	(player.get_component(HealthComponent) as HealthComponent).power += power
	player.fludd.power += fludd_power


func _spawn_collect_particles() -> void:
	if particle_emitter == null:
		return
	
	var emitter: ParticleEmitter = particle_emitter
	particle_emitter = null
	emitter.get_parent().remove_child(emitter)
	emitter.emitting = true
	Spawner.spawn_near(self, emitter)


func _hide_and_disable() -> void:
	sprite.hide()
	entity_check_area.disable()


func _on_check_area_area_entered(area: Area2D) -> void:
	var hitbox: HitBox = area as HitBox
	if hitbox == null or not hitbox.hitbox_ids.has(SHELL_HIT_ID) or not hitbox.is_valid():
		return
	var level: Level = Level.of(self)
	var player: Player = level.get_player() if level else null
	if player:
		entity_check_area.player_entered.emit(player)
