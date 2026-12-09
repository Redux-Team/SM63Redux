extends PropertyWidget

const ALL_TEXT: String = "All"
const NONE_TEXT: String = "Off"

@export var label: Label
@export var button: Button

var _options: PackedStringArray = []
var _popup: PopupMenu


func _ready() -> void:
	_popup = PopupMenu.new()
	_popup.hide_on_checkable_item_selection = false
	_popup.index_pressed.connect(_on_index_pressed)
	add_child(_popup)
	button.pressed.connect(_open)


func _name(widget_name: String) -> void:
	label.text = widget_name


func _info(widget_info: Dictionary) -> void:
	_options = String(widget_info.get("hint_string", "")).split(",", false)


func _value(widget_value: Variant) -> void:
	var checked: PackedStringArray = widget_value as PackedStringArray
	if checked.size() == _options.size():
		button.text = ALL_TEXT
	elif checked.is_empty():
		button.text = NONE_TEXT
	elif checked.size() == 1:
		button.text = checked[0]
	else:
		button.text = "%d of %d" % [checked.size(), _options.size()]
	
	if _popup:
		for i: int in _popup.item_count:
			_popup.set_item_checked(i, checked.has(_options[i]))


func _open() -> void:
	_popup.clear()
	var checked: PackedStringArray = binding.get_value() as PackedStringArray
	for option: String in _options:
		_popup.add_check_item(option)
		_popup.set_item_checked(_popup.item_count - 1, checked.has(option))
	
	var rect: Rect2 = button.get_screen_transform() * Rect2(Vector2.ZERO, button.size)
	var corner: Vector2i = Vector2i(Vector2(rect.position.x, rect.end.y))
	_popup.popup(Rect2i(corner, Vector2i(int(rect.size.x), 0)))


func _on_index_pressed(index: int) -> void:
	var checked: PackedStringArray = (binding.get_value() as PackedStringArray).duplicate()
	var option: String = _options[index]
	if checked.has(option):
		checked.remove_at(checked.find(option))
	else:
		checked.append(option)
	_commit(checked)
