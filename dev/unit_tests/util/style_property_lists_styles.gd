static func run_test() -> void:
	var style: StyleProperty = StyleProperty.new()
	assert(style.coerce(null) == "")
	assert(style.coerce(StyleProperty.DEFAULT_LABEL) == "")
	assert(style.coerce("Brick") == "Brick")
	var style_info: Dictionary = style.to_info()
	assert(style_info["type"] == TYPE_STRING)
	assert(style_info["widget"] == &"picker")
	var labels: PackedStringArray = PackedStringArray()
	for option: PickerOption in style_info["options"]:
		labels.append(option.label)
	assert(labels[0] == StyleProperty.DEFAULT_LABEL)
	assert((style_info["options"][0] as PickerOption).value == "")
	for style_name: String in PolygonStyleRegistry.get_names(style.style_kind):
		assert(style_name in labels)
	assert(style.to_info() == style_info)
