class_name LDPreview
extends RefCounted

var root: Node2D
var object: GameObject


func _init(preview_root: Node2D) -> void:
	root = preview_root


func show(tool: LDTool, tint: Color) -> GameObject:
	if object == null:
		object = tool.editor.object_handler.spawn(tool.get_armed().id, Vector2.ZERO)
		root.add_child(object)
	
	root.global_transform = tool.get_layer_transform()
	object.modulate = tint
	return object


func clear() -> void:
	if object:
		object.free()
		object = null
