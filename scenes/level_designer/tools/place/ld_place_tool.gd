class_name LDPlaceTool
extends LDTool

@export var preview_root: Node2D
@export var preview_modulate: Color = Color(1.0, 1.0, 1.0, 0.5)

var _preview: LDPreview


func _process(delta: float) -> void:
	super(delta)
	if is_active() and get_armed() and get_layer():
		_update_preview(_preview.show(self, preview_modulate))


func _setup() -> void:
	_preview = LDPreview.new(preview_root)
	editor.tool_handler.armed_changed.connect(_preview.clear.unbind(1))


func _deactivate() -> void:
	_preview.clear()


func _tool_input(event: InputEvent, _world_position: Vector2) -> bool:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if (
			mouse_button == null
			or mouse_button.button_index != MOUSE_BUTTON_LEFT
			or not mouse_button.pressed
			or get_armed() == null
	):
		return false
	
	place([spawn_armed(get_snapped_mouse())])
	return true


func _update_preview(preview: GameObject) -> void:
	preview.position = get_snapped_mouse()
