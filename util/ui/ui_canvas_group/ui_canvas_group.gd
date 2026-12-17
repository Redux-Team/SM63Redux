@tool
class_name UICanvasGroup
extends Control

@export_range(0.0, 1024.0, 1.0, "suffix:px") var fit_margin: float = 10.0:
	set(value):
		fit_margin = value
		_update_group()
@export_range(0.0, 1024.0, 1.0, "suffix:px") var clear_margin: float = 10.0:
	set(value):
		clear_margin = value
		_update_group()
@export var use_mipmaps: bool = false:
	set(value):
		use_mipmaps = value
		_update_group()
@export_range(0.0, 1.0) var fade: float = 1.0:
	set(value):
		fade = value
		_apply_fade()


var _group_material: Material
var _grouped: bool = false


func _init() -> void:
	if not material:
		var mat: ShaderMaterial = ShaderMaterial.new()
		material = mat
		mat.shader = preload("uid://cutgicj2s5not")
	_update_group()


func _ready() -> void:
	if not Engine.is_editor_hint():
		Settings.graphics.effects_changed.connect(_update_group)
		_update_group()


func _update_group() -> void:
	if _group_material == null:
		_group_material = material
	var minimal: bool = (
			not Engine.is_editor_hint() and is_inside_tree()
			and Settings.graphics.effects() == SettingsCategoryGraphics.Effects.MINIMAL
	)
	_grouped = not minimal
	_apply_fade()
	if minimal:
		material = null
		RenderingServer.canvas_item_set_canvas_group_mode(get_canvas_item(), RenderingServer.CANVAS_GROUP_MODE_DISABLED)
		queue_redraw()
		return
	material = _group_material
	RenderingServer.canvas_item_set_canvas_group_mode(
			get_canvas_item(), RenderingServer.CANVAS_GROUP_MODE_TRANSPARENT, clear_margin, true, fit_margin,
			use_mipmaps
	)
	queue_redraw()


func _apply_fade() -> void:
	if _grouped:
		self_modulate.a = fade
	else:
		self_modulate.a = 1.0
		modulate.a = fade
