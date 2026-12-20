class_name LevelGoals
extends RefCounted

enum Kind {
	SHINE,
	STAR_COIN,
}

const OBJECT_IDS: Dictionary[Kind, StringName] = {
	Kind.SHINE: &"shine_sprite",
	Kind.STAR_COIN: &"star_coin",
}
const KIND_NAMES: Dictionary[Kind, String] = {
	Kind.SHINE: "Shine",
	Kind.STAR_COIN: "Star Coin",
}
const ICONS: Dictionary[Kind, Texture2D] = {
	Kind.SHINE: preload("uid://6x6lxccsh6al"),
	Kind.STAR_COIN: preload("uid://pramwxowt1cc"),
}


static func from_data(data: LevelData, kind: Kind) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for area: AreaData in data.areas:
		for layer: LayerData in area.layers:
			for object: ObjectData in layer.objects:
				if object.id == OBJECT_IDS.get(kind):
					entries.append(make_entry(object.uuid, object.values))
	return sorted(entries)


static func make_entry(uuid: StringName, values: Dictionary) -> Dictionary:
	return {
		"uuid": uuid,
		"number": int(values.get(&"number", 1)),
		"title": str(values.get(&"title", "")),
		"description": str(values.get(&"description", "")),
	}


static func sorted(entries: Array[Dictionary]) -> Array[Dictionary]:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.get("number") < b.get("number"))
	return entries


static func find_index(entries: Array[Dictionary], uuid: StringName) -> int:
	for i: int in entries.size():
		if entries.get(i).get("uuid") == uuid:
			return i
	
	return -1


static func title_of(kind: Kind, entry: Dictionary) -> String:
	var title: String = entry.get("title", "")
	return title if not title.is_empty() else "%s %d" % [KIND_NAMES.get(kind), entry.get("number", 1)]


static func options(kind: Kind, entries: Array[Dictionary], none_label: String) -> Array[PickerOption]:
	var built: Array[PickerOption] = [PickerOption.new("", none_label)]
	for entry: Dictionary in entries:
		var label: String = "%d. %s" % [entry.get("number"), title_of(kind, entry)]
		built.append(PickerOption.new(String(entry.get("uuid")), label, ICONS.get(kind)))
	return built
