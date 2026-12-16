@abstract class_name LDPointEditTool
extends LDWidgetTool

const EDGE_RADIUS: float = 12.0

@export var preview_style: LDHandleStyle

var _before: Dictionary = {}
var _edge: Vector2i = Vector2i(-1, -1)
var _edge_point: Vector2
var _preview: LDHandle
var _action_name: String


func _get_targets(objects: Array[GameObject]) -> Array[GameObject]:
	return objects if objects.size() == 1 and _edits(objects.front()) else []


func _draw_guides(overlay: LDOverlay) -> void:
	if is_dragging() or _hovered or not _find_edge(editor.viewport_handler.get_world_mouse()):
		return
	
	if _preview == null:
		_preview = LDHandle.new(&"preview", preview_style)
	_preview.draw(
			overlay.canvas, editor.viewport_handler.to_screen(targets.front().get_global_transform() * _edge_point),
			LDHandleStyle.HandleState.NORMAL, get_process_delta_time()
	)


func _on_handle_pressed(_handle: LDHandle) -> void:
	if _action_name.is_empty():
		_before = _snapshot()
		_action_name = _move_action()


func _on_handle_cancelled(_handle: LDHandle) -> void:
	_action_name = ""
	_restore(targets.front(), _before)


func _on_handle_reset(handle: LDHandle) -> void:
	_on_handle_deleted(handle)


func _find_edge(world_position: Vector2) -> bool:
	_edge = Vector2i(-1, -1)
	var to_world: Transform2D = targets.front().get_global_transform()
	var mouse: Vector2 = editor.viewport_handler.to_screen(world_position)
	var nearest: float = EDGE_RADIUS
	var rings: Array[PackedVector2Array] = _get_rings()
	for ring: int in rings.size():
		var points: PackedVector2Array = rings.get(ring)
		for index: int in points.size() if _is_closed() else points.size() - 1:
			var a: Vector2 = editor.viewport_handler.to_screen(to_world * points.get(index))
			var b: Vector2 = editor.viewport_handler.to_screen(to_world * points.get((index + 1) % points.size()))
			var distance: float = Geometry2D.get_closest_point_to_segment(mouse, a, b).distance_to(mouse)
			if distance < nearest:
				nearest = distance
				_edge = Vector2i(ring, index)
	
	if _edge.x < 0:
		return false
	
	var edge: PackedVector2Array = rings.get(_edge.x)
	_edge_point = _project(world_position, edge.get(_edge.y), edge.get((_edge.y + 1) % edge.size()))
	return true


func _commit(action_name: String, after: Dictionary) -> void:
	if after == _before:
		return
	
	var object: GameObject = targets.front()
	editor.history_handler.create(action_name).do(_restore.bind(object, after)).undo(
			_restore.bind(object, _before)
	).commit()


@abstract func _edits(object: GameObject) -> bool


@abstract func _get_rings() -> Array[PackedVector2Array]


@abstract func _is_closed() -> bool


@abstract func _project(world_position: Vector2, a: Vector2, b: Vector2) -> Vector2


@abstract func _snapshot() -> Dictionary


@abstract func _restore(object: GameObject, state: Dictionary) -> void


@abstract func _move_action() -> String
