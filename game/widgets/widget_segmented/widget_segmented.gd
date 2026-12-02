extends PropertyWidget

const SEGMENT_CLASSES: PackedStringArray = ["EditorButton", "ListRow"]

@export var label: Label
@export var segments: HBoxContainer

var _group: ButtonGroup = ButtonGroup.new()
var _ids: PackedInt32Array = []


func _name(widget_name: String) -> void:
	label.text = widget_name


func _info(widget_info: Dictionary) -> void:
	for child: Node in segments.get_children():
		child.queue_free()
	
	_ids.clear()
	var next_id: int = 0
	for entry: String in String(widget_info.get("hint_string", "")).split(",", false):
		var parts: PackedStringArray = entry.split(":")
		if parts.size() > 1:
			next_id = parts[1].to_int()
		
		var button: Button = Button.new()
		button.text = parts[0]
		button.toggle_mode = true
		button.button_group = _group
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_commit.bind(next_id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		GDSS.set_classes(button, SEGMENT_CLASSES)
		segments.add_child(button)
		_ids.append(next_id)
		next_id += 1


func _value(widget_value: Variant) -> void:
	var index: int = _ids.find(int(widget_value))
	for button: Node in segments.get_children():
		(button as Button).set_pressed_no_signal(button.get_index() == index)
