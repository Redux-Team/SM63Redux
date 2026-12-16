class_name LDLayerNavigation
extends LDNavigator

@export var picker: LDLayerPicker


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.layer_changed.connect(_refresh.unbind(1))
	level.structure_changed.connect(_refresh)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.gui_input.connect(_on_label_input)
	Tooltip.set_text(label, "Pick Layer", Tooltip.Placement.UNDER)


func _step(direction: int) -> void:
	editor.level_handler.step_layer(direction)


func _is_ready() -> bool:
	return editor.level_handler.active_layer != null


func _get_label() -> String:
	return editor.level_handler.get_layer_label(editor.level_handler.active_layer)


func _at_start() -> bool:
	return editor.level_handler.active_layer == editor.level_handler.active_area.get_layers().front()


func _at_end() -> bool:
	return editor.level_handler.active_layer == editor.level_handler.active_area.get_layers().back()


func _on_label_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	
	var level: LDLevelHandler = editor.level_handler
	picker.open(
			label.get_parent() as Control, level.set_active_layer, func(_layer: LevelLayer) -> bool: return true,
			level.active_layer
	)
