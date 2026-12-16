class_name LDBackgroundSchema

const TEXTURE_ROOT: String = "res://assets/textures/world/background/"
const HIDDEN: Array[StringName] = [
	&"layers",
	&"limited",
	&"limit",
	&"scroll_offset",
]
const LABELS: Dictionary[StringName, String] = {
	&"layer_name": "Name",
	&"enabled": "Visible",
	&"modulate": "Tint",
	&"anchor_ratio": "Anchor Point",
	&"anchor_offset": "Offset",
	&"texture_scale": "Scale",
	&"stretch_mode": "Stretch",
	&"flip_h": "Flip X",
	&"flip_v": "Flip Y",
	&"scroll_rate": "Parallax",
	&"repeat_mode": "Repeat",
	&"repeat_amount": "Count",
	&"mirror": "Mirror",
	&"edge_extend": "Extend Edges",
}
const SECTIONS: Dictionary[StringName, String] = {
	&"layer_name": "Layer",
	&"texture": "Layer",
	&"enabled": "Layer",
	&"modulate": "Layer",
	&"anchor": "Placement",
	&"anchor_ratio": "Placement",
	&"anchor_offset": "Placement",
	&"texture_scale": "Placement",
	&"stretch_mode": "Placement",
	&"flip_h": "Placement",
	&"flip_v": "Placement",
	&"scroll_rate": "Motion",
	&"autoscroll": "Motion",
	&"repeat_mode": "Tiling",
	&"repeat_amount": "Tiling",
	&"spacing": "Tiling",
	&"mirror": "Tiling",
	&"edge_extend": "Tiling",
}
const RANGES: Dictionary[StringName, Array] = {
	&"texture_scale": ["0.25,4,0.05", "%.2fx"],
	&"autoscroll": ["-200,200,1", "%.0f"],
	&"anchor_offset": ["-400,400,1", "%.0f"],
	&"scroll_rate": ["0,1,0.01", "%.2f"],
	&"anchor_ratio": ["0,1,0.01", "%.2f"],
}
const SEGMENTED: Array[StringName] = [&"stretch_mode"]
const CUSTOM_ANCHOR: int = 5
const SECTION_ORDER: PackedStringArray = [
	"Sky",
	"Layer",
	"Placement",
	"Motion",
	"Tiling",
	"Advanced",
]
const COLLAPSED: PackedStringArray = ["Tiling", "Advanced"]


static func ranged(info: Dictionary, key: StringName) -> Dictionary:
	if not RANGES.has(key) or not info["type"] in [TYPE_VECTOR2, TYPE_VECTOR2I]:
		return info
	
	var range_info: Array = RANGES[key]
	return info.merged(
			{ "widget": &"vector2_range", "hint_string": range_info.front(), "format": range_info.back() }, true
	)


static func texture_info() -> Dictionary:
	return { "type": TYPE_OBJECT, "widget": &"Texture2D", "root": TEXTURE_ROOT }


static func gradient_colors(data: Dictionary) -> PackedColorArray:
	var texture: GradientTexture2D = ResourceCodec.decode(data.get("texture")) as GradientTexture2D
	if texture and texture.gradient and texture.gradient.colors.size() >= 2:
		return texture.gradient.colors
	
	return PackedColorArray([Color(0.3, 0.46, 0.78), Color(0.57, 0.74, 1.0)])


static func gradient_texture(colors: PackedColorArray) -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.colors = colors
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 1.0)
	texture.fill_to = Vector2.ZERO
	return texture


static func layer_fields(layer: BackgroundLayer) -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	if layer == null:
		return fields
	
	for property: Dictionary in layer.get_property_list():
		var key: StringName = property.get("name")
		var usage: int = property.get("usage")
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR) or HIDDEN.has(key):
			continue
		
		var info: Dictionary = property.duplicate()
		if info.get("type") == TYPE_OBJECT:
			if info.get("hint_string") != "Texture2D":
				continue
			info.merge(texture_info(), true)
		
		if key == &"anchor_ratio" and layer.get(&"anchor") != CUSTOM_ANCHOR:
			continue
		
		if SEGMENTED.has(key):
			info.set("widget", &"segmented")
		info = ranged(info, key)
		if not PropertyWidget.supports(PropertyBinding.kind_of(info)):
			continue
		
		fields.append({
			"name": key,
			"section": SECTIONS.get(key, "Advanced"),
			"rank": SECTIONS.keys().find(key) if SECTIONS.has(key) else SECTIONS.size() + fields.size(),
			"label": LABELS.get(key, String(key).capitalize()),
			"info": info,
		})
	
	fields.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("rank")) < int(b.get("rank")))
	return fields
