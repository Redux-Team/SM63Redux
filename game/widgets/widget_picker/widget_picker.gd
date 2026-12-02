extends PropertyWidget

@export var label: Label
@export var button: Button

var _options: Array[PickerOption] = []
var _title: String = ""
var _tile_size: Vector2 = UIPicker.DEFAULT_TILE
var _current: Variant


func _ready() -> void:
	button.pressed.connect(_open)


func _name(widget_name: String) -> void:
	label.text = widget_name
	_title = widget_name


func _info(widget_info: Dictionary) -> void:
	_title = widget_info.get("picker_title", _title)
	_tile_size = widget_info.get("tile_size", UIPicker.DEFAULT_TILE)
	_options.clear()
	if widget_info.has("root"):
		_options.append_array(UIPicker.texture_options(widget_info["root"]))
	
	var source: Variant = widget_info.get("options", [])
	if source is Callable:
		source = (source as Callable).call()
	for option: Variant in source:
		if option is PickerOption:
			_options.append(option)


func _value(widget_value: Variant) -> void:
	_current = widget_value
	var option: PickerOption = _find(widget_value)
	if option == null and widget_value != null:
		option = PickerOption.new(widget_value, "Custom", widget_value as Texture2D)
		_options.push_front(option)
	
	button.text = option.full_label() if option else "None"
	button.icon = _icon_for(option)
	Tooltip.set_text(button, button.text)


func _open() -> void:
	UIPicker.open(button, _title, _options, _current, _commit, _tile_size)


func _find(widget_value: Variant) -> PickerOption:
	for option: PickerOption in _options:
		if typeof(option.value) == typeof(widget_value) and option.value == widget_value:
			return option
	return null


func _icon_for(option: PickerOption) -> Texture2D:
	return option.texture if option else null
