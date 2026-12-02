class_name PickerOption
extends RefCounted

var value: Variant
var label: String
var group: String = ""
var texture: Texture2D
var tiled: bool = false
var cover: bool = false
var tooltip: String = ""


func _init(option_value: Variant, option_label: String, option_texture: Texture2D = null) -> void:
	value = option_value
	label = option_label
	texture = option_texture


func with_tiling() -> PickerOption:
	tiled = true
	return self


func with_cover() -> PickerOption:
	cover = true
	return self


func in_group(group_name: String) -> PickerOption:
	group = group_name
	return self


func with_tooltip(text: String) -> PickerOption:
	tooltip = text
	return self


func full_label() -> String:
	return label if group.is_empty() else "%s %s" % [group, label]


func matches(query: String) -> bool:
	var needle: String = query.to_lower()
	return (
			needle.is_empty()
			or label.to_lower().contains(needle)
			or group.to_lower().contains(needle)
			or tooltip.to_lower().contains(needle)
	)


func is_empty() -> bool:
	return texture == null
