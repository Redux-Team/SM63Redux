class_name LDTileFillTool
extends LDCellTool

@export var tile_tool: LDTileTool
@export var fill_color: Color = Color(0.49, 0.85, 0.34, 0.9)
@export var blocked_color: Color = Color(0.91, 0.35, 0.35, 0.6)

var _hover: Vector2i
var _region: Dictionary[Vector2i, bool] = {}
var _stale: bool = true


func _setup() -> void:
	editor.history_handler.changed.connect(_invalidate)
	editor.level_handler.layer_changed.connect(_invalidate.unbind(1))


func _activate() -> void:
	_invalidate()


func _deactivate() -> void:
	_region.clear()
	_rings.clear()
	tile_tool.clear_preview()


func _tool_input(event: InputEvent, _world_position: Vector2) -> bool:
	if not _can_edit():
		return false
	
	if event is InputEventMouseMotion:
		_track_cursor()
		return false
	
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or mouse_button.button_index != MOUSE_BUTTON_LEFT or not mouse_button.pressed:
		return false
	
	_hover = get_cell_at_cursor()
	_refresh()
	if _region.is_empty():
		SFX.play(SFX.LD_ERROR)
	else:
		tile_tool.clear_preview()
		tile_tool.apply(_region.duplicate(), false, "Fill Tiles")
		_refresh()
	return true


func _track_cursor() -> void:
	var cell: Vector2i = get_cell_at_cursor()
	if cell != _hover or _stale:
		_hover = cell
		_refresh()


func _invalidate() -> void:
	_stale = true


func _refresh() -> void:
	_stale = false
	_region = TileGrid.region(tile_tool.get_layer_cells(), _hover)
	var hover: Dictionary[Vector2i, bool] = { _hover: true }
	_outline(_region if not _region.is_empty() else hover)
	tile_tool.preview(_region, false)


func _outline_color() -> Color:
	return fill_color if not _region.is_empty() else blocked_color
