@tool
class_name ObjectProperty
extends Resource

enum Gizmo {
	NONE,
	ROTATION,
}

enum Type {
	BOOL,
	INT,
	FLOAT,
	STRING,
	VECTOR2,
	COLOR,
	ENUM,
	PACKED_VECTOR2,
	PALETTE,
}

const PALETTE_TILE: Vector2 = Vector2(88.0, 80.0)

const VARIANT_TYPES: Dictionary[Type, Variant.Type] = {
	Type.BOOL: TYPE_BOOL,
	Type.INT: TYPE_INT,
	Type.FLOAT: TYPE_FLOAT,
	Type.STRING: TYPE_STRING,
	Type.VECTOR2: TYPE_VECTOR2,
	Type.COLOR: TYPE_COLOR,
	Type.ENUM: TYPE_INT,
	Type.PACKED_VECTOR2: TYPE_PACKED_VECTOR2_ARRAY,
	Type.PALETTE: TYPE_INT,
}

@export var key: StringName
@export var label: String
@export var group: StringName
@export var type: Type = Type.FLOAT
@export var default_value: Variant
@export var hidden: bool = false
@export var gizmo: Gizmo = Gizmo.NONE
@export var disabled_by: StringName = &""
@export_group("Range")
@export var min_value: float = -INF
@export var max_value: float = INF
@export var step: float = 0.0
@export var value_format: String = ""
@export var wrap_value: bool = false
@export var randomize_on_place: bool = false
@export_group("Enum")
@export var options: PackedStringArray
@export var option_icons: Array[Texture2D]
@export var option_values: Array = []
@export_group("Palette")
@export var palette_texture: Texture2D
@export_group("String")
@export var multiline: bool = false
@export var bbcode: bool = false
@export var placeholder: String = ""
@export var max_length: int = 0
@export_group("Target")
@export var targets: Array[NodePath] = [^"."]
@export var member: StringName
@export var method: StringName

var _picker_options: Dictionary[Texture2D, Array] = {}


func get_variant_type() -> Variant.Type:
	return VARIANT_TYPES[type]


func get_label() -> String:
	return label if not label.is_empty() else String(key).capitalize()


func coerce(value: Variant) -> Variant:
	var source: Variant = default_value if value == null else value
	return clamp_value(type_convert(source, get_variant_type()))


func clamp_value(value: Variant) -> Variant:
	match type:
		Type.INT, Type.FLOAT:
			var number: float = value
			if wrap_value and is_finite(min_value) and is_finite(max_value):
				number = wrapf(number, min_value, max_value)
			else:
				number = clampf(number, min_value, max_value)
			return type_convert(number, get_variant_type())
		Type.ENUM:
			return clampi(value, 0, maxi(options.size() - 1, 0))
		Type.PALETTE:
			return clampi(value, _first_palette_row(), _last_palette_row())
		Type.STRING:
			if max_length > 0:
				return (value as String).left(max_length)
	
	return value


func random_value() -> Variant:
	match type:
		Type.BOOL:
			return randi() % 2 == 0
		Type.INT, Type.FLOAT:
			if is_finite(min_value) and is_finite(max_value):
				var number: float = randf_range(min_value, max_value)
				if step > 0.0:
					number = snappedf(number, step)
				return coerce(number)
		Type.ENUM:
			return randi() % maxi(options.size(), 1)
		Type.PALETTE:
			return randi_range(_first_palette_row(), _last_palette_row())
	
	return coerce(null)


func apply(object: GameObject, value: Variant) -> void:
	if member.is_empty() and method.is_empty():
		return
	
	for path: NodePath in targets:
		var target: Node = object.get_node_or_null(path)
		if target == null:
			continue
		
		var applied: Variant = value
		if type == Type.ENUM and not option_values.is_empty():
			applied = option_values[clampi(int(value), 0, option_values.size() - 1)]
		if method.is_empty():
			target.set_indexed(NodePath(member), applied)
		else:
			target.call(method, applied)


func to_info(preview: Texture2D = null) -> Dictionary:
	var info: Dictionary = { "type": get_variant_type() }
	match type:
		Type.PALETTE:
			info["widget"] = &"picker"
			info["tile_size"] = PALETTE_TILE
			info["options"] = _cached_options(preview, _palette_options)
			return info
		Type.STRING:
			if multiline:
				info["widget"] = &"text"
			if bbcode:
				info["bbcode"] = true
			if not placeholder.is_empty():
				info["placeholder"] = placeholder
			if max_length > 0:
				info["max_length"] = max_length
		Type.ENUM:
			info["hint"] = PROPERTY_HINT_ENUM
			info["hint_string"] = ",".join(options)
			if not option_icons.is_empty():
				info["widget"] = &"picker"
				info["options"] = _cached_options(preview, _enum_options)
		Type.INT, Type.FLOAT:
			if is_finite(min_value) and is_finite(max_value):
				info["hint"] = PROPERTY_HINT_RANGE
				info["hint_string"] = "%s,%s,%s" % [min_value, max_value, step]
				if not value_format.is_empty():
					info["format"] = value_format
				elif type == Type.INT:
					info["format"] = "%d"
			else:
				info["step"] = step
	
	return info


func _cached_options(preview: Texture2D, build: Callable) -> Array[PickerOption]:
	if not _picker_options.has(preview):
		_picker_options[preview] = build.call(preview)
	
	var cached: Array[PickerOption] = []
	cached.assign(_picker_options[preview])
	return cached


func _enum_options(_preview: Texture2D) -> Array[PickerOption]:
	var built: Array[PickerOption] = []
	for i: int in options.size():
		var icon: Texture2D = option_icons[i] if i < option_icons.size() else null
		built.append(PickerOption.new(i, options[i], icon))
	return built


func _palette_options(preview: Texture2D) -> Array[PickerOption]:
	var built: Array[PickerOption] = []
	if palette_texture == null:
		return built
	
	var palette: Image = _decompressed(palette_texture.get_image())
	var source: Image = _decompressed(preview.get_image()) if preview else null
	for row: int in range(_first_palette_row(), _last_palette_row() + 1):
		var title: String = "Default" if row == 0 else "Palette %d" % row
		var texture: Texture2D = _swap_palette(source, palette, row) if source else null
		built.append(PickerOption.new(row, title, texture))
	
	return built


func _swap_palette(source: Image, palette: Image, row: int) -> Texture2D:
	var swaps: Dictionary[Color, Color] = {}
	for x: int in palette.get_width():
		swaps[palette.get_pixel(x, 0)] = palette.get_pixel(x, row)
	
	var image: Image = source.duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var pixel: Color = image.get_pixel(x, y)
			var opaque: Color = Color(pixel, 1.0)
			if pixel.a > 0.0 and swaps.has(opaque):
				image.set_pixel(x, y, Color(swaps[opaque], pixel.a))
	return ImageTexture.create_from_image(image)


func _decompressed(image: Image) -> Image:
	if image.is_compressed():
		image.decompress()
	return image


func _first_palette_row() -> int:
	return maxi(int(min_value), 0) if is_finite(min_value) else 0


func _last_palette_row() -> int:
	var rows: int = palette_texture.get_height() - 1 if palette_texture else 0
	return mini(rows, int(max_value)) if is_finite(max_value) else rows
