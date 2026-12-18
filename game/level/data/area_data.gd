@tool
class_name AreaData
extends RefCounted

var uuid: StringName
var area_name: String = ""
var camera_position: Vector2 = Vector2.ZERO
var camera_zoom: float = 1.0
var active_layer: int = 0
var background: Dictionary = {}
var music: StringName = &""
var music_cap: bool = true
var music_muffle: bool = true
var music_underwater_layer: StringName = &""
var layer_groups: Array[Dictionary] = []
var layers: Array[LayerData] = []
var regions: Array[ObjectData] = []


static func create(name: String) -> AreaData:
	var data: AreaData = AreaData.new()
	data.uuid = StringName(Packer.generate_uuid())
	data.area_name = name
	data.layers.append(LayerData.create(0))
	return data


static func from_dict(dict: Dictionary) -> AreaData:
	var data: AreaData = AreaData.new()
	data.uuid = StringName(dict.get("uuid", Packer.generate_uuid()))
	data.area_name = dict.get("name", "")
	data.camera_position = dict.get("camera_position", Vector2.ZERO)
	data.camera_zoom = dict.get("camera_zoom", 1.0)
	data.active_layer = dict.get("active_layer", 0)
	data.background = dict.get("background", {})
	var music: Variant = dict.get("music", &"")
	data.music = StringName(music) if music is String or music is StringName else &""
	data.music_cap = dict.get("music_cap", true)
	data.music_muffle = dict.get("music_muffle", true)
	data.music_underwater_layer = StringName(str(dict.get("music_underwater_layer", "")))
	data.layer_groups.assign(dict.get("layer_groups", []))
	for layer: Dictionary in dict.get("layers", []):
		data.layers.append(LayerData.from_dict(layer))
	for region: Dictionary in dict.get("regions", []):
		data.regions.append(ObjectData.from_dict(region))
	data._lift_regions()
	return data


func to_dict() -> Dictionary:
	var layer_dicts: Array[Dictionary] = []
	for layer: LayerData in layers:
		layer_dicts.append(layer.to_dict())
	
	var region_dicts: Array[Dictionary] = []
	for region: ObjectData in regions:
		region_dicts.append(region.to_dict())
	
	return {
		"uuid": uuid,
		"name": area_name,
		"camera_position": camera_position,
		"camera_zoom": camera_zoom,
		"active_layer": active_layer,
		"background": background,
		"music": music,
		"music_cap": music_cap,
		"music_muffle": music_muffle,
		"music_underwater_layer": music_underwater_layer,
		"layer_groups": layer_groups,
		"layers": layer_dicts,
		"regions": region_dicts,
	}


func _lift_regions() -> void:
	for layer: LayerData in layers:
		var kept: Array[ObjectData] = []
		for object: ObjectData in layer.objects:
			var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(object.id)
			if entry and entry.is_region():
				regions.append(object)
			else:
				kept.append(object)
		layer.objects = kept
