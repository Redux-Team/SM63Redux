extends Prop

const SQUASH_SCALE: Vector2 = Vector2(1.35, 0.65)
const STRETCH_SCALE: Vector2 = Vector2(0.75, 1.35)
const SQUASH_TIME: float = 0.04
const STRETCH_TIME: float = 0.05

@export var break_sfx: AudioStreamPlayer2D
@export var textures: Array[Texture2D]
@export var debris: AnimatedParticles
@export var sprite: Sprite2D
@export var collision_shape: CollisionShape2D
@export var hurt_box: HurtBox
@export var bonk_area: Area2D
@export var contents: Drop
@export var cleanup_delay: float = 2.0
@export var squash_on_break: bool = false
@export var break_from_below: bool = false
@export var break_from_spin_above: bool = true

var _broken: bool = false
var _rising: bool = false


func _physics_process(_delta: float) -> void:
	for body: Node2D in bonk_area.get_overlapping_bodies():
		var player: Player = body as Player
		if player == null:
			continue
		
		if player.is_on_ceiling() or (_rising and player.velocity.y >= 0.0):
			_bonk(player)
		else:
			_rising = player.velocity.y < 0.0
		return
	
	_rising = false


func _on_init() -> void:
	if not textures.is_empty():
		sprite.texture = textures.pick_random()
	contents.count = get_property(&"coin_amount", contents.count)
	bonk_area.monitoring = break_from_below
	set_physics_process(break_from_below)


func destroy(instant: bool = false) -> void:
	if _broken:
		return
	
	_broken = true
	set_physics_process(false)
	collision_shape.set_deferred(&"disabled", true)
	hurt_box.disable()
	get_tree().create_timer(cleanup_delay).timeout.connect(queue_free)
	if squash_on_break and not instant:
		_squash()
	else:
		_burst()


func _burst() -> void:
	sprite.hide()
	break_sfx.play()
	debris.burst()
	contents.release()


func _squash() -> void:
	var tween: Tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(sprite, ^"scale", SQUASH_SCALE, SQUASH_TIME)
	tween.tween_property(sprite, ^"scale", STRETCH_SCALE, STRETCH_TIME)
	tween.tween_callback(_burst)


func _bonk(player: Player) -> void:
	player.velocity.y = maxf(player.velocity.y, 0.0)
	destroy()


func _on_hurt_box_damaged(source_hitbox: HitBox) -> void:
	if (
			not break_from_spin_above
			and source_hitbox.hitbox_ids.has("spin")
			and _is_above(source_hitbox)
	):
		return
	destroy(source_hitbox.hitbox_ids.has("ground_pound"))
	var shell: Koopa = source_hitbox.owner as Koopa
	if shell:
		shell.bump_off(global_position)


func _on_bonk_area_body_entered(body: Node2D) -> void:
	var player: Player = body as Player
	if player and player.is_on_ceiling() and not _broken:
		_bonk(player)


func _is_above(area: Area2D) -> bool:
	var top: float = collision_shape.global_position.y
	var rect: RectangleShape2D = collision_shape.shape as RectangleShape2D
	if rect:
		top -= rect.size.y * 0.5
	for child: Node in area.get_children():
		var shape: CollisionShape2D = child as CollisionShape2D
		if shape and shape.shape and not shape.disabled:
			return (shape.global_transform * shape.shape.get_rect()).get_center().y < top
	return area.global_position.y < top
