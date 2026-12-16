@abstract class_name LDDragPlaceTool
extends LDPlaceTool

var _origin: Vector2
var _dragging: bool = false


func _deactivate() -> void:
	_dragging = false
	super()


func _cancel() -> void:
	_dragging = false


func _tool_input(event: InputEvent, _world_position: Vector2) -> bool:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or get_armed() == null:
		return false
	
	if mouse_button.button_index == MOUSE_BUTTON_RIGHT and mouse_button.pressed and _dragging:
		_dragging = false
		return true
	
	if mouse_button.button_index != MOUSE_BUTTON_LEFT:
		return false
	
	if mouse_button.pressed:
		_origin = get_snapped_mouse()
		_dragging = true
	elif _dragging:
		_dragging = false
		var object: GameObject = spawn_armed(Vector2.ZERO)
		_resize_preview(object, _origin, get_snapped_mouse())
		place([object])
	return true


func _update_preview(preview: GameObject) -> void:
	if _dragging:
		_resize_preview(preview, _origin, get_snapped_mouse())
	else:
		_idle_preview(preview, get_snapped_mouse())


@abstract func _resize_preview(object: GameObject, origin: Vector2, current: Vector2) -> void


@abstract func _idle_preview(object: GameObject, at: Vector2) -> void
