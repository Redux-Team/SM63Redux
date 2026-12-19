class_name LDPolygonEditTool
extends LDPointEditTool

const INSERT_ACTION: String = "Insert Polygon Point"

@export var vertex_style: LDHandleStyle
@export var hole_style: LDHandleStyle

var _press_world: Vector2


static func get_target(objects: Array[GameObject]) -> GameObject:
	if objects.size() != 1 or not objects.front().shape is PolygonShape:
		return null
	
	return objects.front()


func _layout_handles() -> void:
	var shape: PolygonShape = _shape()
	var to_world: Transform2D = targets.front().get_global_transform()
	for ring: int in shape.holes.size() + 1:
		var points: PackedVector2Array = shape.get_ring_points(ring)
		for index: int in points.size():
			place_handle(
					Vector2i(ring, index), to_world * points[index], vertex_style if ring == 0 else hole_style
			).cursor = (Control.CURSOR_DRAG if is_dragging() else Control.CURSOR_MOVE)


func _on_empty_pressed(world_position: Vector2, screen: Vector2) -> bool:
	if not _find_edge(world_position):
		return false
	
	_press_world = world_position
	var rings: Array[PackedVector2Array] = _shape().get_rings()
	var toplines: Array[Dictionary] = _shape().get_toplines()
	var points: PackedVector2Array = rings[_edge.x]
	var index: int = _edge.y + 1
	if Array(points).any(
			func(existing: Vector2) -> bool:
				return (existing.distance_to(_edge_point) < LDPolygonStrokeTool.MIN_POINT_DISTANCE)
	):
		return true
	
	_before = _snapshot()
	toplines[_edge.x] = PolygonShape.insert_override(toplines[_edge.x], index, points.size())
	points.insert(index, _edge_point)
	rings[_edge.x] = points
	_shape().set_rings(rings, toplines)
	_sync_handles()
	_action_name = INSERT_ACTION
	press_handle(get_handle(Vector2i(_edge.x, index)), screen)
	return true


func _on_handle_dragged(handle: LDHandle, world_position: Vector2) -> void:
	var key: Vector2i = handle.key
	var rings: Array[PackedVector2Array] = _shape().get_rings()
	var points: PackedVector2Array = rings[key.x]
	points[key.y] = to_parent(targets.front(), world_position) - targets.front().position
	if not LDPolygonStrokeTool.is_simple_around(points, key.y):
		return
	
	if key.x > 0 and not Array(points).all(
			func(point: Vector2) -> bool:
				return Geometry2D.is_point_in_polygon(point, rings.front())
	):
		return
	
	rings[key.x] = points
	_shape().set_rings(rings, _shape().get_toplines())


func _on_handle_released(_handle: LDHandle) -> void:
	var action_name: String = _action_name
	_action_name = ""
	if action_name == INSERT_ACTION and not _moved:
		_restore(targets.front(), _before)
		_click_through(_press_world)
		return
	
	_commit(action_name, _snapshot())


func _on_handle_deleted(handle: LDHandle) -> bool:
	var key: Vector2i = handle.key
	var rings: Array[PackedVector2Array] = _shape().get_rings()
	var toplines: Array[Dictionary] = _shape().get_toplines()
	var points: PackedVector2Array = rings[key.x]
	if points.size() <= PolygonShape.MIN_POINTS:
		if key.x == 0:
			return true
		
		rings.remove_at(key.x)
		toplines.remove_at(key.x)
	else:
		toplines[key.x] = PolygonShape.remove_override(toplines[key.x], key.y, points.size())
		points.remove_at(key.y)
		rings[key.x] = points
	
	_before = _snapshot()
	_commit(
			"Remove Hole" if rings.size() < _shape().get_rings().size() else "Remove Polygon Point",
			{ &"rings": rings, &"toplines": toplines }
	)
	return true


func _click_through(world_position: Vector2) -> void:
	var selection: LDSelection = editor.object_handler.selection
	var hit: GameObject = editor.viewport_handler.pick(world_position)
	if hit == null:
		selection.clear()
	elif not selection.has(hit):
		selection.set_objects([hit])
		editor.tool_handler.enter_edit_tool(hit)


func _stays_empty() -> bool:
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	return armed != null and armed.get_shape_kind() == ObjectShape.Kind.POLYGON


func _shape() -> PolygonShape:
	return targets.front().shape as PolygonShape


func _edits(object: GameObject) -> bool:
	return object.shape is PolygonShape


func _get_rings() -> Array[PackedVector2Array]:
	return _shape().get_rings()


func _is_closed() -> bool:
	return true


func _project(world_position: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var object: GameObject = targets.front()
	var local: Vector2 = to_parent(object, world_position) - object.position
	var point: Vector2 = Geometry2D.get_closest_point_to_segment(local, a, b)
	return editor.viewport_handler.snap(point + object.position) - object.position


func _snapshot() -> Dictionary:
	return { &"rings": _shape().get_rings(), &"toplines": _shape().get_toplines() }


func _restore(object: GameObject, state: Dictionary) -> void:
	(object.shape as PolygonShape).set_rings(state.get(&"rings"), state.get(&"toplines"))


func _move_action() -> String:
	return "Move Polygon Point"
