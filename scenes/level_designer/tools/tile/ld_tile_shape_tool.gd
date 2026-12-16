class_name LDTileShapeTool
extends LDCellTool

enum ShapeMode {
	LINE,
	RECTANGLE,
}

@export var tile_tool: LDTileTool
@export var mode: ShapeMode = ShapeMode.LINE
@export var paint_color: Color = Color(0.49, 0.85, 0.34, 0.9)
@export var erase_color: Color = Color(0.91, 0.35, 0.35, 0.9)

var _start: Vector2i
var _end: Vector2i
var _stroke_button: MouseButton = MOUSE_BUTTON_NONE


func _activate() -> void:
	_end = get_cell_at_cursor()
	_refresh()


func _deactivate() -> void:
	_stroke_button = MOUSE_BUTTON_NONE
	_rings.clear()
	tile_tool.clear_preview()


func _cancel() -> void:
	_stroke_button = MOUSE_BUTTON_NONE
	_refresh()


func _tool_input(event: InputEvent, _world_position: Vector2) -> bool:
	if not _can_edit():
		return false
	
	if event is InputEventMouseMotion:
		_track_cursor()
		return _stroke_button != MOUSE_BUTTON_NONE
	
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or not mouse_button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return false
	
	if mouse_button.pressed and _stroke_button == MOUSE_BUTTON_NONE:
		_stroke_button = mouse_button.button_index
		_start = get_cell_at_cursor()
		_end = _start
		_refresh()
	elif not mouse_button.pressed and mouse_button.button_index == _stroke_button:
		var erasing: bool = _stroke_button == MOUSE_BUTTON_RIGHT
		var cells: Dictionary[Vector2i, bool] = get_cells()
		_stroke_button = MOUSE_BUTTON_NONE
		tile_tool.clear_preview()
		tile_tool.apply(
				cells,
				erasing,
				"%s %s" % [
					"Erase" if erasing else "Paint",
					"Tile Line" if mode == ShapeMode.LINE else "Tile Rectangle",
				],
		)
		_refresh()
	return true


func get_cells() -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	if _stroke_button == MOUSE_BUTTON_NONE:
		cells[_end] = true
		return cells
	
	if mode == ShapeMode.LINE:
		for cell: Vector2i in TileGrid.line(_start, _end):
			cells[cell] = true
		return cells
	
	var from: Vector2i = _start.min(_end)
	var to: Vector2i = _start.max(_end)
	for y: int in range(from.y, to.y + 1):
		for x: int in range(from.x, to.x + 1):
			cells[Vector2i(x, y)] = true
	
	return cells


func _track_cursor() -> void:
	var cell: Vector2i = get_cell_at_cursor()
	if cell != _end:
		_end = cell
		_refresh()


func _refresh() -> void:
	var cells: Dictionary[Vector2i, bool] = get_cells()
	_outline(cells)
	tile_tool.preview(cells, _stroke_button == MOUSE_BUTTON_RIGHT)


func _outline_color() -> Color:
	return erase_color if _stroke_button == MOUSE_BUTTON_RIGHT else paint_color
