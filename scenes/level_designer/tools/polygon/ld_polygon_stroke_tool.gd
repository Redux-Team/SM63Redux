@abstract class_name LDPolygonStrokeTool
extends LDTool

const MIN_POINT_DISTANCE: float = 8.0
const CLOSE_RADIUS: float = 10.0
const POINT_RADIUS: float = 4.0

@export var stroke_color: Color = LDStyle.ACCENT
@export var crossed_color: Color = Color(0.93, 0.4, 0.45)
@export var fill_color: Color = Color(0.39, 0.59, 0.93, 0.25)
@export var draw_fill: bool = true

var _points: PackedVector2Array = PackedVector2Array()
var _cursor: Vector2


static func is_simple(points: PackedVector2Array) -> bool:
	var count: int = points.size()
	for i: int in count:
		for j: int in range(i + 2, count):
			if i == 0 and j == count - 1:
				continue
			
			if Geometry2D.segment_intersects_segment(
					points[i], points[(i + 1) % count], points[j], points[(j + 1) % count]
			) != null:
				return false
	
	return true


static func is_simple_around(points: PackedVector2Array, index: int) -> bool:
	var count: int = points.size()
	for edge: int in [posmod(index - 1, count), index]:
		var a: Vector2 = points.get(edge)
		var b: Vector2 = points.get((edge + 1) % count)
		for other: int in count:
			var gap: int = absi(other - edge)
			if gap <= 1 or gap == count - 1:
				continue
			
			if Geometry2D.segment_intersects_segment(a, b, points.get(other), points.get((other + 1) % count)) != null:
				return false
	
	return true


func _unhandled_input(event: InputEvent) -> void:
	if is_active() and not _points.is_empty():
		editor.run_shortcuts(event, { &"ld_confirm": _complete_stroke, &"ld_delete": _remove_last_point })


func _activate() -> void:
	reset()


func _deactivate() -> void:
	reset()


func _cancel() -> void:
	reset()


func _tool_input(event: InputEvent, world_position: Vector2) -> bool:
	if event is InputEventMouseMotion:
		var mouse: Vector2 = get_snapped_mouse()
		if mouse != _cursor:
			_cursor = mouse
			_stroke_changed()
		return false
	
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or not mouse_button.pressed:
		return false
	
	if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
		if _points.is_empty():
			return false
		
		_complete(_completion_points())
		return true
	
	if mouse_button.button_index != MOUSE_BUTTON_LEFT or not _can_begin(world_position):
		return false
	
	var point: Vector2 = get_snapped_mouse()
	if (
			_points.size() >= PolygonShape.MIN_POINTS
			and (to_screen(point).distance_to(to_screen(_points[0])) <= CLOSE_RADIUS)
	):
		_complete(_points)
		return true
	
	if not Array(_points).any(
			func(existing: Vector2) -> bool:
				return existing.distance_to(point) < MIN_POINT_DISTANCE
	):
		_points.append(point)
		_stroke_changed()
	return true


func _draw_overlay(overlay: LDOverlay) -> void:
	var layer: LevelLayer = editor.level_handler.get_edit_layer()
	if layer == null or _points.is_empty():
		return
	
	var to_world: Transform2D = layer.get_objects_root().get_global_transform()
	var preview: PackedVector2Array = get_preview_points()
	var closable: bool = preview.size() >= PolygonShape.MIN_POINTS and is_simple(preview)
	var color: Color = stroke_color if closable or preview.size() < PolygonShape.MIN_POINTS else crossed_color
	if draw_fill and closable:
		overlay.draw_world_polygon(to_world * preview, fill_color)
	
	for i: int in _points.size():
		overlay.draw_world_circle(
				to_world * _points[i],
				(CLOSE_RADIUS if i == 0 and _points.size() >= PolygonShape.MIN_POINTS else POINT_RADIUS), color
		)
	overlay.draw_world_polyline(to_world * preview, color)


func get_preview_points() -> PackedVector2Array:
	var points: PackedVector2Array = _points.duplicate()
	if not points.is_empty() and points.get(points.size() - 1) != _cursor:
		points.append(_cursor)
	
	return points


func to_screen(layer_point: Vector2) -> Vector2:
	return editor.viewport_handler.to_screen(get_layer_transform() * layer_point)


func _complete_stroke() -> void:
	_complete(_completion_points())


func _remove_last_point() -> void:
	_points.remove_at(_points.size() - 1)
	_stroke_changed()


func reset() -> void:
	_points = PackedVector2Array()
	_stroke_changed()


@abstract func _finish(points: PackedVector2Array) -> void


func _can_begin(_world_position: Vector2) -> bool:
	return true


func _stroke_changed() -> void:
	pass


func _completion_points() -> PackedVector2Array:
	var points: PackedVector2Array = _points.duplicate()
	if points.is_empty() or points[points.size() - 1] != _cursor:
		var candidate: PackedVector2Array = points.duplicate()
		candidate.append(_cursor)
		if candidate.size() >= PolygonShape.MIN_POINTS and is_simple(candidate):
			return candidate
	
	return points


func _complete(points: PackedVector2Array) -> void:
	if points.size() >= PolygonShape.MIN_POINTS and not is_simple(points):
		return
	
	var finished: PackedVector2Array = points.duplicate()
	reset()
	if finished.size() >= PolygonShape.MIN_POINTS:
		_finish(finished)
