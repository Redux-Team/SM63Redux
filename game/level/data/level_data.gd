@tool
class_name LevelData
extends RefCounted

const VERSION: int = 2
const MAX_SHINES: int = 16

var version: int = VERSION
var level_name: String = ""
var description: String = ""
var kickout: bool = true
var obfuscate_shines: bool = false
var areas: Array[AreaData] = []
var editor: Dictionary = {}
var extras: Dictionary = {}
var custom_music: Array[Dictionary] = []


static func create() -> LevelData:
	var data: LevelData = LevelData.new()
	data.areas.append(AreaData.create("Area 1"))
	return data


static func from_dict(dict: Dictionary) -> LevelData:
	var file_version: int = dict.get("version", 0)
	if file_version != VERSION:
		push_error("LevelData: unsupported level version %d." % file_version)
		return null
	
	var data: LevelData = LevelData.new()
	data.level_name = dict.get("name", "")
	data.description = dict.get("description", "")
	data.kickout = dict.get("kickout", true)
	data.obfuscate_shines = dict.get("obfuscate_shines", false)
	data.editor = dict.get("editor", {})
	data.extras = dict.get("extras", {})
	data.custom_music.assign(dict.get("custom_music", []))
	for area: Dictionary in dict.get("areas", []):
		data.areas.append(AreaData.from_dict(area))
	return data


func to_dict() -> Dictionary:
	var area_dicts: Array[Dictionary] = []
	for area: AreaData in areas:
		area_dicts.append(area.to_dict())
	
	return {
		"version": version,
		"name": level_name,
		"description": description,
		"kickout": kickout,
		"obfuscate_shines": obfuscate_shines,
		"areas": area_dicts,
		"editor": editor,
		"extras": extras,
		"custom_music": custom_music,
	}


func find_area(area_uuid: StringName) -> AreaData:
	for area: AreaData in areas:
		if area.uuid == area_uuid:
			return area
	
	return null
