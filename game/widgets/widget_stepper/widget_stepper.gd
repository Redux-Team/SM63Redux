extends PropertyWidget

@export var label: Label
@export var value_label: Label
@export var previous_button: Button
@export var next_button: Button

var _names: PackedStringArray = []
var _ids: PackedInt32Array = []
var _index: int = 0


func _ready() -> void:
	previous_button.pressed.connect(_step.bind(-1))
	next_button.pressed.connect(_step.bind(1))


func _name(widget_name: String) -> void:
	label.text = widget_name


func _info(widget_info: Dictionary) -> void:
	_names.clear()
	_ids.clear()
	var next_id: int = 0
	for entry: String in String(widget_info.get("hint_string", "")).split(",", false):
		var parts: PackedStringArray = entry.split(":")
		if parts.size() > 1:
			next_id = parts[1].to_int()
		_names.append(parts[0])
		_ids.append(next_id)
		next_id += 1
	previous_button.disabled = _ids.size() < 2
	next_button.disabled = _ids.size() < 2


func _value(widget_value: Variant) -> void:
	_index = maxi(_ids.find(int(widget_value)), 0)
	value_label.text = _names.get(_index) if _index < _names.size() else ""


func _step(direction: int) -> void:
	if not _ids.is_empty():
		_commit(_ids.get(posmod(_index + direction, _ids.size())))
