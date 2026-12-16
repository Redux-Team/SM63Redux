class_name LDPathEditTool
extends LDPointEditTool

@export var node_style: LDHandleStyle
@export var head_style: LDHandleStyle


func _layout_handles() -> void:
	var object: GameObject = targets.front()
	var points: PackedVector2Array = _shape().points
	for index: int in points.size():
		var style: LDHandleStyle = head_style if index == 0 else node_style
		var world: Vector2 = object.get_global_transform() * points.get(index)
		var handle: LDHandle = place_handle(Vector2i(0, index), world, style)
		handle.cursor = Control.CURSOR_DRAG if is_dragging() or index == 0 else Control.CURSOR_MOVE


func _on_empty_pressed(world_position: Vector2, screen: Vector2) -> bool:
	if not _find_edge(world_position):
		return false
	
	var points: PackedVector2Array = _shape().get_points()
	if Array(points).any(
			func(existing: Vector2) -> bool:
				return (existing.distance_to(_edge_point) < LDPolygonStrokeTool.MIN_POINT_DISTANCE)
	):
		return true
	
	_before = _snapshot()
	points.insert(_edge.y + 1, _edge_point)
	_shape().set_points(points)
	_sync_handles()
	_action_name = "Insert Path Point"
	press_handle(get_handle(Vector2i(0, _edge.y + 1)), screen)
	return true


func _on_handle_dragged(handle: LDHandle, world_position: Vector2) -> void:
	var object: GameObject = targets.front()
	var points: PackedVector2Array = _shape().get_points()
	points.set((handle.key as Vector2i).y, object.transform.affine_inverse() * to_parent(object, world_position))
	_shape().set_points(points)
	object.invalidate_bounds()


func _on_handle_released(_handle: LDHandle) -> void:
	var action_name: String = _action_name
	_action_name = ""
	_commit(action_name, _snapshot())


func _on_handle_deleted(handle: LDHandle) -> bool:
	var points: PackedVector2Array = _shape().get_points()
	if points.size() <= PathShape.MIN_POINTS:
		return true
	
	_before = _snapshot()
	points.remove_at((handle.key as Vector2i).y)
	_commit("Delete Path Point", { &"points": points })
	return true


func _edits(object: GameObject) -> bool:
	return object.shape is PathShape


func _get_rings() -> Array[PackedVector2Array]:
	return [_shape().points]


func _is_closed() -> bool:
	return false


func _project(world_position: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var object: GameObject = targets.front()
	var local: Vector2 = object.transform.affine_inverse() * to_parent(object, world_position)
	return Geometry2D.get_closest_point_to_segment(local, a, b).round()


func _snapshot() -> Dictionary:
	return { &"points": _shape().get_points() }


func _restore(object: GameObject, state: Dictionary) -> void:
	(object.shape as PathShape).set_points(state.get(&"points"))
	object.invalidate_bounds()
	editor.object_handler.notify_changed()


func _move_action() -> String:
	return "Move Path Point"


func _shape() -> PathShape:
	return targets.front().shape as PathShape
