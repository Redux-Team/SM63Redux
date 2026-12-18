class_name MusicDB

const TRACKS_DIR: String = "res://game/music/tracks"
const ICON: Texture2D = preload("uid://dcgs3ybhnoflf")
const NONE: StringName = &"none"

enum Picker {
	REGION_TRACK,
	TRACK,
	REGION_LAYER,
}

static var _tracks: Array[MusicTrack] = []
static var _custom: Array[MusicTrack] = []
static var _decoded: Dictionary[StringName, MusicTrack] = {}


static func get_track(id: StringName) -> MusicTrack:
	for track: MusicTrack in get_tracks() + _custom:
		if track.id == id:
			return track
	
	return null


static func get_custom() -> Array[MusicTrack]:
	return _custom


static func set_custom(entries: Array[Dictionary]) -> void:
	var tracks: Array[MusicTrack] = []
	for entry: Dictionary in entries:
		var id: StringName = StringName(str(entry.get("id", "")))
		var track: MusicTrack = _decoded.get(id) if _decoded.has(id) else MusicTrack.from_custom(entry)
		if track:
			_decoded.set(id, track)
			track.display_name = str(entry.get("name", track.display_name))
			track.author = str(entry.get("author", ""))
			tracks.append(track)
	_custom = tracks


static func get_tracks() -> Array[MusicTrack]:
	if _tracks.is_empty():
		for file: String in ResourceLoader.list_directory(TRACKS_DIR):
			var track: MusicTrack = load(TRACKS_DIR.path_join(file)) as MusicTrack
			if track:
				_tracks.append(track)
		_tracks.sort_custom(
				func(a: MusicTrack, b: MusicTrack) -> bool:
					return a.display_name < b.display_name
		)
	
	return _tracks


static func get_tracks_in(category: MusicTrack.Category) -> Array[MusicTrack]:
	var tracks: Array[MusicTrack] = []
	tracks.assign(
			get_tracks().filter(
					func(track: MusicTrack) -> bool:
						return track.category == category
	))
	return tracks


static func picker_info(picker: Picker) -> Dictionary:
	return {
		"type": TYPE_STRING,
		"widget": &"track",
		"options": track_options.bind(picker),
	}


static func track_options(picker: Picker) -> Array[PickerOption]:
	var options: Array[PickerOption] = []
	match picker:
		Picker.REGION_TRACK:
			options.assign([PickerOption.new("", "Area Track"), PickerOption.new(String(NONE), "Silence")])
		Picker.TRACK:
			options.assign([PickerOption.new("", "None")])
		Picker.REGION_LAYER:
			options.assign([PickerOption.new("", "Area Setting"), PickerOption.new(String(NONE), "None")])
	for track: MusicTrack in get_tracks_in(MusicTrack.Category.LEVEL):
		options.append(PickerOption.new(String(track.id), track.display_name, ICON))
	for track: MusicTrack in _custom:
		options.append(PickerOption.new(String(track.id), track.display_name, ICON))
	
	return options
