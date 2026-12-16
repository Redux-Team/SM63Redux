class_name LDPathTool
extends LDTool

@export var preview_root: Node2D
@export var preview_modulate: Color = Color(1.0, 1.0, 1.0, 0.6)
@export var invalid_modulate: Color = Color(1.0, 0.35, 0.35, 0.6)
@export var point_color: Color = LDStyle.ACCENT

var _points: PackedVector2Array = PackedVector2Array()
var _preview: LDPreview


func _process(delta: float) -> void:
	super(delta)
	if get_layer() == null or get_armed() == null or not is_active():
		return
	
	var points: PackedVector2Array = _with_cursor()
	var valid: bool = points.size() >= PathShape.MIN_POINTS
	var preview: GameObject = _preview.show(self, preview_modulate if valid or _points.is_empty() else invalid_modulate)
	var shape: PathShape = preview.shape as PathShape
	preview.position = points[0] if valid else get_snapped_mouse()
	shape.set_points(LDPolygonTool.localize(points, points[0]) if valid else shape.default_points)


func _unhandled_input(event: InputEvent) -> void:
	if is_active() and not _points.is_empty():
		editor.run_shortcuts(
				event, { &"ld_confirm": func() -> void: _finish(_with_cursor()), &"ld_delete": _remove_last_point }
		)


func _setup() -> void:
	_preview = LDPreview.new(preview_root)
	editor.tool_handler.armed_changed.connect(_on_armed_changed.unbind(1))


func _activate() -> void:
	_reset()


func _deactivate() -> void:
	_reset()
	_preview.clear()


func _cancel() -> void:
	_reset()


func _tool_input(event: InputEvent, _world_position: Vector2) -> bool:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or not mouse_button.pressed or get_armed() == null:
		return false
	
	if mouse_button.button_index == MOUSE_BUTTON_RIGHT:
		if _points.is_empty():
			return false
		
		_finish(_points if _points.size() >= PathShape.MIN_POINTS else _with_cursor())
		return true
	
	if mouse_button.button_index != MOUSE_BUTTON_LEFT:
		return false
	
	var point: Vector2 = get_snapped_mouse()
	if _points.is_empty() or (_points[_points.size() - 1].distance_to(point) >= LDPolygonStrokeTool.MIN_POINT_DISTANCE):
		_points.append(point)
	return true


func _draw_overlay(overlay: LDOverlay) -> void:
	if get_layer() == null:
		return
	
	var to_world: Transform2D = get_layer_transform()
	for point: Vector2 in _points:
		overlay.draw_world_circle(to_world * point, LDPolygonStrokeTool.POINT_RADIUS, point_color)
	overlay.draw_world_polyline(to_world * _with_cursor(), point_color)


func _finish(points: PackedVector2Array) -> void:
	_reset()
	if points.size() < PathShape.MIN_POINTS:
		return
	
	var object: GameObject = spawn_armed(points[0])
	(object.shape as PathShape).set_points(LDPolygonTool.localize(points, points[0]))
	place([object])


func _with_cursor() -> PackedVector2Array:
	var points: PackedVector2Array = _points.duplicate()
	var cursor_point: Vector2 = get_snapped_mouse()
	if (
			not points.is_empty()
			and (points[points.size() - 1].distance_to(cursor_point) >= LDPolygonStrokeTool.MIN_POINT_DISTANCE)
	):
		points.append(cursor_point)
	
	return points


func _remove_last_point() -> void:
	_points.remove_at(_points.size() - 1)


func _reset() -> void:
	_points = PackedVector2Array()


func _on_armed_changed() -> void:
	_preview.clear()
	_reset()
