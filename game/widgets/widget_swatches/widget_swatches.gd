extends PropertyWidget

const SWATCH_SIZE: float = 14.0
const RADIUS: int = 7
const RING: int = 2
const EMPTY_RING: Color = Color(1.0, 1.0, 1.0, 0.35)
const ACTIVE_RING: Color = Color.WHITE

@export var label: Label
@export var swatches: HBoxContainer

var _buttons: Array[Button] = []
var _colors: Array[Color] = []


func _name(widget_name: String) -> void:
	label.text = widget_name


func _info(widget_info: Dictionary) -> void:
	for child: Node in swatches.get_children():
		swatches.remove_child(child)
		child.queue_free()
	
	_buttons.clear()
	_colors.clear()
	var entries: PackedStringArray = String(widget_info.get("hint_string", "")).split(",", false)
	for entry: String in entries:
		var color: Color = Color.from_string(entry, Color(0, 0, 0, 0))
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2.ONE * SWATCH_SIZE
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		GDSS.disable_gdss(button)
		button.pressed.connect(_commit.bind(_buttons.size()))
		swatches.add_child(button)
		_buttons.append(button)
		_colors.append(color)
	
	_value(0)


func _value(widget_value: Variant) -> void:
	for i: int in _buttons.size():
		_style(_buttons.get(i), _colors.get(i), i == int(widget_value))


func _style(button: Button, color: Color, active: bool) -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(RADIUS)
	box.set_border_width_all(RING if active or color.a == 0.0 else 0)
	box.border_color = ACTIVE_RING if active else EMPTY_RING
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		button.add_theme_stylebox_override(state, box)
