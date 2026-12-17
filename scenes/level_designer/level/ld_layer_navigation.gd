class_name LDLayerNavigation
extends LDNavigator


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.layer_changed.connect(_refresh.unbind(1))
	level.structure_changed.connect(_refresh)
	editor.mode_changed.connect(_refresh)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.gui_input.connect(_on_label_input)
	label.mouse_entered.connect(LDUi.set_class.bind(label, LDStyle.HOVERED, true))
	label.mouse_exited.connect(LDUi.set_class.bind(label, LDStyle.HOVERED, false))
	GDSS.add_class(label, LDStyle.MODE_SWITCH)
	Tooltip.set_text(label, "Switch Mode", Tooltip.Placement.UNDER)


func _refresh() -> void:
	super()
	var regions: bool = editor.mode == LDMode.REGION
	LDUi.set_class(label, LDStyle.REGION_MODE, regions)
	if regions:
		LDUi.set_disabled(previous_button, true)
		LDUi.set_disabled(next_button, true)


func _step(direction: int) -> void:
	editor.level_handler.step_layer(direction)


func _is_ready() -> bool:
	return editor.level_handler.active_layer != null


func _get_label() -> String:
	if editor.mode == LDMode.REGION:
		return "[slant]Regions[/slant]"
	
	return editor.level_handler.get_layer_label(editor.level_handler.active_layer)


func _at_start() -> bool:
	return editor.level_handler.active_layer == editor.level_handler.active_area.get_layers().front()


func _at_end() -> bool:
	return editor.level_handler.active_layer == editor.level_handler.active_area.get_layers().back()


func _on_label_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	
	editor.mode = LDMode.OBJECT if editor.mode == LDMode.REGION else LDMode.REGION
	SFX.play(SFX.LD_SELECT)
