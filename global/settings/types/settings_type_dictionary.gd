@tool
class_name SettingsTypeDictionary
extends SettingsType


var current_value: Dictionary = {}:
	set(value):
		current_value = value
		apply()


func _serialize() -> String:
	return var_to_str(current_value)


func _deserialize(string: String) -> void:
	var parsed: Variant = str_to_var(string)
	current_value = parsed if parsed is Dictionary else {}


func _get_default_value() -> Variant:
	return {}


func _restore_default() -> void:
	current_value = {}


func _get_value() -> Variant:
	return current_value
