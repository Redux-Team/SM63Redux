class_name LDPolygonTool
extends LDPolygonStrokeTool

@export var preview_root: Node2D
@export var preview_modulate: Color = Color(1.0, 1.0, 1.0, 0.6)
@export var invalid_modulate: Color = Color(1.0, 0.35, 0.35, 0.6)

var _preview: LDPreview


static func localize(points: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
	var local: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		local.append(point - origin)
	
	return local


func _setup() -> void:
	_preview = LDPreview.new(preview_root)
	draw_fill = false
	editor.tool_handler.armed_changed.connect(_on_armed_changed.unbind(1))


func _can_begin(_world_position: Vector2) -> bool:
	return get_armed() != null


func _finish(points: PackedVector2Array) -> void:
	var origin: Vector2 = editor.viewport_handler.snap(TerrainPolygon.get_bounds(points).get_center())
	var object: GameObject = spawn_armed(origin)
	(object.shape as PolygonShape).set_rings([localize(points, origin)], [{}])
	place([object])


func _stroke_changed() -> void:
	var points: PackedVector2Array = get_preview_points()
	if points.size() < PolygonShape.MIN_POINTS or get_layer() == null or get_armed() == null:
		_preview.clear()
		return
	
	var preview: GameObject = _preview.show(self, preview_modulate if is_simple(points) else invalid_modulate)
	(preview.shape as PolygonShape).set_rings([points], [{}])


func _on_armed_changed() -> void:
	if is_active():
		reset()
