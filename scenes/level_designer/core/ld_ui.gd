class_name LDUi

const DRAG_ALPHA: float = 0.85


static func bind_button(button: BaseButton, callable: Callable) -> void:
	if button:
		button.pressed.connect(callable)


static func set_active(button: Control, active: bool) -> void:
	if button == null or GDSS.get_classes(button).has(LDStyle.ACTIVE) == active:
		return
	
	if active:
		GDSS.add_class(button, LDStyle.ACTIVE)
	else:
		GDSS.remove_class(button, LDStyle.ACTIVE)


static func set_class(node: Control, gdss_class: String, enabled: bool) -> void:
	if GDSS.has_class(node, gdss_class) == enabled:
		return
	
	if enabled:
		GDSS.add_class(node, gdss_class)
	else:
		GDSS.remove_class(node, gdss_class)


static func set_disabled(button: BaseButton, disabled: bool) -> void:
	if button == null or button.disabled == disabled:
		return
	
	button.disabled = disabled


static func clear(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func list_row(pressed: bool, on_press: Callable, group: ButtonGroup = null) -> Button:
	var row: Button = Button.new()
	row.toggle_mode = true
	row.button_group = group
	row.set_pressed_no_signal(pressed)
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if on_press.is_valid():
		row.pressed.connect(on_press)
	GDSS.add_class(row, LDStyle.LIST_ROW)
	return row


static func drag_preview(row: Button) -> Control:
	var preview: Button = list_row(true, Callable())
	preview.text = row.text
	preview.icon = row.icon
	preview.expand_icon = row.expand_icon
	preview.custom_minimum_size = row.size
	preview.position = -row.size / 2.0
	preview.modulate.a = DRAG_ALPHA
	var holder: Control = Control.new()
	holder.add_child(preview)
	return holder


static func animates() -> bool:
	return Settings.ui.animations.current_value


static func duration(seconds: float) -> float:
	return seconds if animates() else 0.0
