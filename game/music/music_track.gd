class_name MusicTrack
extends Resource

enum Category {
	LEVEL,
	EDITOR,
	CUSTOM,
}

const CUSTOM_FORMATS: PackedStringArray = ["ogg", "mp3"]

@export var id: StringName
@export var display_name: String
@export var author: String = ""
@export var category: Category = Category.LEVEL
@export_file("*.mp3", "*.ogg") var path: String
@export_custom(PROPERTY_HINT_NONE, "suffix:s") var loop_offset: float = 0.0

var _stream: AudioStream
var _looped: AudioStream


static func from_custom(entry: Dictionary) -> MusicTrack:
	var stream: AudioStream = decode(str(entry.get("format", "")), entry.get("data", PackedByteArray()))
	if stream == null:
		return null
	
	var track: MusicTrack = MusicTrack.new()
	track.id = StringName(str(entry.get("id", "")))
	track.display_name = str(entry.get("name", "Custom Song"))
	track.author = str(entry.get("author", ""))
	track.category = Category.CUSTOM
	track._stream = stream
	return track


static func decode(format: String, data: PackedByteArray) -> AudioStream:
	if data.is_empty():
		return null
	
	match format:
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(data)
		"mp3":
			return AudioStreamMP3.load_from_buffer(data)
	
	return null


func full_name() -> String:
	return display_name if author.is_empty() else "%s - %s" % [display_name, author]


func get_stream() -> AudioStream:
	return _stream if _stream else load(path) as AudioStream


func get_looped_stream() -> AudioStream:
	if _looped == null:
		_looped = get_stream().duplicate() as AudioStream
		_looped.set(&"loop", true)
		_looped.set(&"loop_offset", loop_offset)
	return _looped
