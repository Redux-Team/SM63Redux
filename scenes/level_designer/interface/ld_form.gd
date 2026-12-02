class_name LDForm

const LABEL_WIDTH: float = 132.0
const AXIS_INDENT: float = 12.0
const VALUE_WIDTH: float = 40.0
const FIELD_HEIGHT: float = 24.0
const SEPARATION: int = 8
const LABEL_CLASS: String = "FieldLabel"
const VALUE_CLASS: String = "FieldValue"


static func compact(widget: PropertyWidget, label_width: float = LABEL_WIDTH) -> void:
	var label: Label = widget.get(&"label") as Label
	if label:
		_restyle(label, LABEL_CLASS)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		Tooltip.set_text(label, label.text)
	
	var row: Node = widget
	if not row is HBoxContainer:
		for nested: Node in widget.find_children("*", "", true, false):
			if nested is PropertyWidget:
				compact(nested as PropertyWidget, label_width - AXIS_INDENT)
		return
	
	widget.add_theme_constant_override(&"separation", SEPARATION)
	widget.custom_minimum_size.y = maxf(widget.custom_minimum_size.y, FIELD_HEIGHT)
	if label:
		label.custom_minimum_size.x = label_width
		label.clip_text = true
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	for child: Node in widget.get_children():
		if child == label or not child is Control:
			continue
		
		var control: Control = child as Control
		if control.get_class() == "Control":
			control.visible = false
		elif control is Label:
			control.custom_minimum_size.x = VALUE_WIDTH
			_restyle(control as Label, VALUE_CLASS)
		elif control is Range:
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.custom_minimum_size.x = 0.0
		elif control is PanelContainer:
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif control is LineEdit or _is_field(control):
			control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			control.custom_minimum_size = Vector2(0.0, FIELD_HEIGHT)


static func _is_field(control: Control) -> bool:
	if control is OptionButton:
		return true
	return control is Button and GDSS.get_classes(control).has("PickerField")


static func _restyle(label: Label, gdss_class: String) -> void:
	GDSS.set_override_text(label, "")
	GDSS.add_class(label, gdss_class)
