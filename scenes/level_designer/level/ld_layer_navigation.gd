class_name LDLayerNavigation
extends LDComponent

@export var previous_button: BaseButton
@export var next_button: BaseButton
@export var layer_label: Label
@export var picker: LDLayerPicker


func _setup() -> void:
	var level: LDLevelHandler = editor.level_handler
	LD.bind_button(previous_button, level.step_layer.bind(-1))
	LD.bind_button(next_button, level.step_layer.bind(1))
	level.layer_changed.connect(_refresh.unbind(1))
	level.structure_changed.connect(_refresh)
	layer_label.mouse_filter = Control.MOUSE_FILTER_STOP
	layer_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	layer_label.gui_input.connect(_on_label_input)
	Tooltip.set_text(layer_label, "Pick Layer", Tooltip.Placement.UNDER)


func _refresh() -> void:
	var level: LDLevelHandler = editor.level_handler
	if level.active_layer == null:
		return
	
	var layers: Array[LevelLayer] = level.active_area.get_layers()
	layer_label.text = level.get_layer_label(level.active_layer)
	LD.set_disabled(previous_button, level.active_layer == layers.front())
	LD.set_disabled(next_button, level.active_layer == layers.back())


func _on_label_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	
	var level: LDLevelHandler = editor.level_handler
	picker.open(
			layer_label.get_parent() as Control,
			level.set_active_layer,
			func(_layer: LevelLayer) -> bool: return true,
			level.active_layer,
	)
