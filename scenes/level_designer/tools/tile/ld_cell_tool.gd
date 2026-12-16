@abstract class_name LDCellTool
extends LDTool

const OUTLINE_WIDTH: float = 2.0

var _rings: Array[PackedVector2Array] = []


func _view_changed() -> void:
	if get_armed():
		_track_cursor()


func _draw_overlay(overlay: LDOverlay) -> void:
	if get_layer() == null or get_armed() == null:
		return
	
	var to_world: Transform2D = get_layer_transform()
	var color: Color = _outline_color()
	for ring: PackedVector2Array in _rings:
		overlay.draw_world_polyline(to_world * TerrainPolygon.get_closed_points(ring), color, OUTLINE_WIDTH)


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
