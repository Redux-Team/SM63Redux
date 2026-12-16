@tool
class_name BlurRect
extends ColorRect

const SHADER: Shader = preload("uid://wxepa6euigw5")

@export_range(0, 16) var blur_strength: float = 3.0:
	set(bs):
		blur_strength = bs
		_refresh()
@export var tint: Color = Color(0, 0, 0, 0):
	set(t):
		tint = t
		_refresh()

var _blur_material: ShaderMaterial


func _init() -> void:
	if not material:
		var mat: ShaderMaterial = ShaderMaterial.new()
		material = mat
		mat.shader = SHADER


func _ready() -> void:
	if not Engine.is_editor_hint():
		Settings.graphics.effects_changed.connect(_refresh)
	_refresh()


func _validate_property(property: Dictionary) -> void:
	if property.name == "color":
		property.usage = PROPERTY_USAGE_NONE


func _refresh() -> void:
	if _blur_material == null and material is ShaderMaterial:
		_blur_material = material
	if _blur_material == null:
		return
	var weight: float = 1.0 if Engine.is_editor_hint() else Settings.graphics.blur_weight()
	var strength: float = blur_strength * weight
	_blur_material.set_shader_parameter(&"blur", strength)
	_blur_material.set_shader_parameter(&"tint", tint)
	if Engine.is_editor_hint() or not is_inside_tree():
		return
	var blurred: bool = strength > 0.01
	material = _blur_material if blurred else null
	color = tint
