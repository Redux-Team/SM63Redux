@icon("uid://cnxmiusk677bl")
class_name HitBox
extends Area2D


@warning_ignore("unused_signal")
signal landed(hurt_box: HurtBox)


enum DamageType {
	GENERIC,
	STRIKE,
	SQUISH,
}

const SQUISH_BOUNCE_VELOCITY: float = -200.0

@export_group("Identity")
## Optional, helps specify what [i]kind[/i] of hitbox this is, useful for
## differentiating between two different hitboxes of the same
## [member damage_type].
@export var hitbox_ids: Array[String]
@export_custom(PROPERTY_HINT_EXPRESSION, "") var hit_expression: String
@export_group("Damage")
## How much HP will be removed from the affected [Entity].
@export var damage_amount: float
## Which type of damage is being inflicted
@export var damage_type: DamageType
@export var damage_curve: Curve
@export_group("Knockback")
## Whether this hitbox inflicts knockback.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "knockback")
var has_knockback: bool = false
## The velocity vector added to the entity upon being hit. Positive values knock
## away relative from the source of damage.
@export var knockback_vector: Vector2 = Vector2(150, 135)
@export_group("Disable Override")
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "override_disable")
var override_disable_on_hit: bool = false
@export var override_disable_duration: float = 0.0
@export var override_disable_target: HurtBoxComponent.DisableTarget = HurtBoxComponent.DisableTarget.HURTBOX

var _toggle_count: int = 0
var _expression: Expression
var _expression_source: String = ""


func _init() -> void:
	collision_layer = 1 << 4
	collision_mask = 1 << 5


func is_airborne_squish() -> bool:
	var entity: Entity = owner as Entity
	return damage_type == DamageType.SQUISH and entity != null and not entity.is_on_floor()


func bounce_squisher() -> void:
	if is_airborne_squish():
		(owner as Entity).bounce_off_squish()


static func shares_id(ids: Array[String], filter: PackedStringArray) -> bool:
	for id: String in ids:
		if filter.has(id):
			return true
	return false


func is_valid() -> bool:
	if hit_expression.is_empty():
		return true
	if _expression == null or _expression_source != hit_expression:
		_expression = Expression.new()
		_expression.parse(hit_expression)
		_expression_source = hit_expression
	var result: Variant = _expression.execute([], owner)
	if _expression.has_execute_failed():
		return false
	return bool(result)


func enable(time: float = 0.0) -> void:
	_toggle_count += 1
	var toggle: int = _toggle_count
	for c: Node in get_children():
		if c is CollisionShape2D or c is CollisionPolygon2D:
			c.set_deferred(&"disabled", false)
	set_deferred(&"monitorable", true)
	
	if time:
		await get_tree().create_timer(time).timeout
		if toggle == _toggle_count:
			disable()


func disable() -> void:
	_toggle_count += 1
	for c: Node in get_children():
		if c is CollisionShape2D or c is CollisionPolygon2D:
			c.set_deferred(&"disabled", true)
	set_deferred(&"monitorable", false)
