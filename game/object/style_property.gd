@tool
class_name StyleProperty
extends ObjectProperty

const DEFAULT_LABEL: String = "Default"

@export var style_kind: PolygonStyleRegistry.Kind


func coerce(value: Variant) -> Variant:
	var text: String = str(value) if value != null else ""
	return "" if text == DEFAULT_LABEL else text


func to_info(preview: Texture2D = null) -> Dictionary:
	return {
		"type": TYPE_STRING,
		"widget": &"picker",
		"options": _cached_options(preview, _style_options),
	}


func _style_options(preview: Texture2D) -> Array[PickerOption]:
	var built: Array[PickerOption] = [PickerOption.new("", DEFAULT_LABEL, preview)]
	for style: Resource in PolygonStyleRegistry.get_styles(style_kind):
		var texture: Texture2D = style.get(&"texture") as Texture2D
		var weightmap: Variant = style.get(&"weightmap")
		if texture == null and weightmap is Dictionary and not (weightmap as Dictionary).is_empty():
			texture = (weightmap as Dictionary).keys().front() as Texture2D
		var option: PickerOption = PickerOption.new(
				String(style.get(&"style_name")),
				String(style.get(&"style_name")),
				texture,
		)
		if style_kind == PolygonStyleRegistry.Kind.BASE:
			option.with_tiling()
		built.append(option)
	
	return built
