@tool
class_name MusicTrackProperty
extends ObjectProperty

@export var picker: MusicDB.Picker = MusicDB.Picker.REGION_TRACK


func to_info(_preview: Texture2D = null) -> Dictionary:
	return MusicDB.picker_info(picker)
