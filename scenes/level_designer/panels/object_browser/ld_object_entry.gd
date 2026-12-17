class_name LDObjectEntry
extends Button

@export var preview: TextureRect

var entry: ObjectRegistry.Entry


func setup(object_entry: ObjectRegistry.Entry) -> void:
	entry = object_entry
	preview.texture = entry.get_icon()
	preview.material = entry.icon_material
	if preview.texture is DPITexture:
		preview.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
