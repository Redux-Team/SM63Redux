@tool
class_name SettingsTypeChecklist
extends SettingsType

const SEPARATOR: String = "|"

@export var options: PackedStringArray

var current_value: PackedStringArray:
	get:
		return _filter(func(option: String) -> bool: return not _excluded.has(option))
	set(value):
		_excluded = _filter(func(option: String) -> bool: return not value.has(option))
		apply()

var _excluded: PackedStringArray = []


func _serialize() -> String:
	return SEPARATOR.join(_excluded)


func _deserialize(string: String) -> void:
	_excluded = string.split(SEPARATOR, false)
	apply()


func _get_default_value() -> Variant:
	return options


func _restore_default() -> void:
	_excluded = PackedStringArray()
	apply()


func _get_value() -> Variant:
	return current_value


func _property_info() -> Dictionary:
	return {
		"type": TYPE_PACKED_STRING_ARRAY,
		"widget": &"checklist",
		"hint_string": ",".join(options),
	}


func is_checked(option: String) -> bool:
	return not _excluded.has(option)


func _filter(keep: Callable) -> PackedStringArray:
	var kept: PackedStringArray = PackedStringArray()
	for option: String in options:
		if keep.call(option):
			kept.append(option)
	
	return kept
