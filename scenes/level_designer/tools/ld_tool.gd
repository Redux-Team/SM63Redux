@abstract class_name LDTool
extends LDComponent

@export var button: BaseButton
@export var preferred: bool = false
@export var group_button: BaseButton
@export var action: StringName
@export var shape_kinds: Array[ObjectShape.Kind]
@export var edit_kinds: Array[ObjectShape.Kind]
@export var cursor: Control.CursorShape = Control.CURSOR_ARROW

var _view: Transform2D


func _process(_delta: float) -> void:
	if handler == null or not is_active() or get_layer() == null:
		return
	
	var view: Transform2D = get_layer_transform()
	if view != _view:
		_view = view
		_view_changed()


func is_active() -> bool:
	return editor.tool_handler.active_tool == self


func get_layer() -> LevelLayer:
	return editor.level_handler.get_edit_layer()


func get_layer_transform() -> Transform2D:
	return get_layer().get_objects_root().get_global_transform()


func get_snapped_mouse() -> Vector2:
	return editor.viewport_handler.snap(editor.viewport_handler.get_layer_mouse(get_layer()))


func get_armed() -> ObjectRegistry.Entry:
	return editor.tool_handler.armed


func spawn_armed(local_position: Vector2) -> GameObject:
	var object: GameObject = editor.object_handler.spawn(get_armed().id, local_position)
	for property: ObjectProperty in object.properties:
		if editor.tool_handler.should_randomize(property):
			object.set_value(property.key, property.random_value())
	
	return object


func place(objects: Array[GameObject], verb: String = "Place") -> void:
	editor.object_handler.add_objects(objects, get_layer(), "%s %s" % [verb, get_armed().display_name], false)


@abstract func _tool_input(event: InputEvent, world_position: Vector2) -> bool


func _view_changed() -> void:
	pass


func _activate() -> void:
	pass


func _deactivate() -> void:
	pass


func _cancel() -> void:
	pass


func _draw_overlay(_overlay: LDOverlay) -> void:
	pass
