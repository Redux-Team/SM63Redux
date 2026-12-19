@abstract class_name LDCellTool
extends LDTool

const OUTLINE_WIDTH: float = 2.0
const FREEFORM_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const FREEFORM_WIDTH: float = 2.0
const FREEFORM_DASH: float = 6.0

var _rings: Array[PackedVector2Array] = []


func _view_changed() -> void:
	if get_armed():
		_track_cursor()


static func is_tileable(object: GameObject) -> bool:
	if not is_zero_approx(object.rotation) or not object.scale.is_equal_approx(Vector2.ONE):
		return false
	
	for ring: PackedVector2Array in LDPolygonBooleanTool.to_layer_rings(object):
		if not TileGrid.is_aligned(ring):
			return false
	
	return true


func _draw_overlay(overlay: LDOverlay) -> void:
	if get_layer() == null or get_armed() == null:
		return
	
	_draw_freeform(overlay)
	var to_world: Transform2D = get_layer_transform()
	var color: Color = _outline_color()
	for ring: PackedVector2Array in _rings:
		overlay.draw_world_polyline(to_world * TerrainPolygon.get_closed_points(ring), color, OUTLINE_WIDTH)


func _draw_freeform(overlay: LDOverlay) -> void:
	var view: Rect2 = editor.world.get_canvas_transform().affine_inverse() * overlay.canvas.get_rect()
	for object: GameObject in get_layer().get_objects():
		if (
				not object.shape is PolygonShape
				or not object.visible
				or (object.is_region() and not editor.level_handler.is_region_focused(object))
				or not view.intersects(object.get_global_bounds())
				or is_tileable(object)
		):
			continue
		
		for ring: PackedVector2Array in (object.shape as PolygonShape).get_rings():
			var points: PackedVector2Array = object.get_global_transform() * TerrainPolygon.get_closed_points(ring)
			overlay.draw_world_dashed(points, FREEFORM_COLOR, FREEFORM_WIDTH, FREEFORM_DASH)


func get_cell_at_cursor() -> Vector2i:
	return TileGrid.world_to_cell(editor.viewport_handler.get_layer_mouse(get_layer()))


func _outline(cells: Dictionary[Vector2i, bool]) -> void:
	_rings.clear()
	for shape: TileGrid.Shape in TileGrid.trace(cells):
		_rings.append_array(shape.get_rings())


func _can_edit() -> bool:
	return get_armed() != null and get_layer() != null


@abstract func _track_cursor() -> void


@abstract func _outline_color() -> Color
