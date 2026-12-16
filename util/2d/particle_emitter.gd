@tool
class_name ParticleEmitter
extends CPUParticles2D


@export var high_particle_amount: int
@export var medium_particle_amount: int
@export var low_particle_amount: int
@export var free_on_finish: bool = false
@export_group("Animated")
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "Animated") var animated: bool:
	set(a):
		animated = a
		set_process(a)
		notify_property_list_changed()
@export var sprite_frames: SpriteFrames
@export var animation: StringName = &"default"


var _frame: int = 0
var _elapsed: float = 0.0
var _authored_amount: int = 0


func _ready() -> void:
	set_process(animated)
	if one_shot and free_on_finish:
		finished.connect(func() -> void:
				queue_free()
		)
	if Engine.is_editor_hint():
		return
	_authored_amount = amount
	_apply_density()
	Settings.graphics.effects_changed.connect(_apply_density)


func _process(delta: float) -> void:
	if not animated or not sprite_frames or not sprite_frames.has_animation(animation):
		return
	var fps: float = sprite_frames.get_animation_speed(animation)
	if fps <= 0.0:
		return
	_elapsed += delta
	var frame_duration: float = 1.0 / fps
	if _elapsed < frame_duration:
		return
	_elapsed = fmod(_elapsed, frame_duration)
	var count: int = sprite_frames.get_frame_count(animation)
	_frame = (_frame + 1) % count if sprite_frames.get_animation_loop(animation) else mini(_frame + 1, count - 1)
	texture = sprite_frames.get_frame_texture(animation, _frame)


func _validate_property(property: Dictionary) -> void:
	if property["name"] == "texture" and animated or property.name == "amount":
		property["usage"] = PROPERTY_USAGE_NO_EDITOR


func _apply_density() -> void:
	var density: int = _amount_for_density()
	if amount != maxi(density, 1):
		amount = maxi(density, 1)
	visible = density > 0


## Particle count for the player's chosen density. Scene-authored amounts stay
## untouched in the editor, where reading player settings would mean writing a
## config file from a tool script.
func _amount_for_density() -> int:
	if Engine.is_editor_hint():
		return high_particle_amount
	if high_particle_amount <= 0:
		return roundi(_authored_amount * Settings.graphics.particle_ratio())
	
	match Settings.graphics.particle_amount.option():
		"None":
			return 0
		"Performance":
			return low_particle_amount
		"Low":
			return medium_particle_amount
	
	return high_particle_amount
