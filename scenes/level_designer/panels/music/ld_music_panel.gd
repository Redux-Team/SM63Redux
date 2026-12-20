class_name LDMusicPanel
extends LDPanel

const OPTION_LABEL_WIDTH: float = 150.0
const SONG_FIELDS: Dictionary[String, String] = {
	"name": "Song Name",
	"author": "Author",
}
const OPTIONS: Dictionary[StringName, String] = {
	&"music_underwater_layer": "Water Layer",
	&"music_cap": "Cap Music",
	&"music_muffle": "Muffle Underwater",
}

@export var track_list: LDTrackList
@export var add_song_button: Button
@export var option_container: VBoxContainer

var _options: Dictionary[StringName, PropertyWidget] = {}
var _song_fields: Array[PropertyWidget] = []
var _dialog: FileDialog = FileDialog.new()


func _setup() -> void:
	super()
	var level: LDLevelHandler = editor.level_handler
	level.area_changed.connect(_refresh.unbind(1))
	level.music_changed.connect(_refresh.unbind(1))
	level.custom_music_changed.connect(_on_custom_music_changed)
	track_list.removable = true
	track_list.setup(_music(), MusicDB.track_options(MusicDB.Picker.TRACK))
	track_list.picked.connect(_pick)
	track_list.removed.connect(_remove_song)
	_dialog.title = "Add Song"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.filters = PackedStringArray(["*.ogg, *.mp3 ; Songs"])
	_dialog.file_selected.connect(_add_song)
	add_child(_dialog)
	add_song_button.pressed.connect(_dialog.popup_centered)
	for key: String in SONG_FIELDS:
		var field: PropertyWidget = PropertyWidget.create(_song_binding(key))
		LDForm.compact(field, OPTION_LABEL_WIDTH * 0.6)
		option_container.add_child(field)
		_song_fields.append(field)
	for key: StringName in OPTIONS:
		var widget: PropertyWidget = PropertyWidget.create(_option_binding(key))
		LDForm.compact(widget, OPTION_LABEL_WIDTH)
		var label: Label = widget.get(&"label") as Label
		var picker: Control = widget.get(&"button") as Control
		if picker:
			label.custom_minimum_size.x = 0.0
			label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			label.clip_text = false
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		option_container.add_child(widget)
		_options.set(key, widget)


func _on_open() -> void:
	_refresh()
	track_list.reset()


func _on_close() -> void:
	_music().stop_preview()


func _refresh() -> void:
	var area: LevelArea = editor.level_handler.active_area
	if area == null:
		return
	
	track_list.select(area.music)
	var custom: bool = _custom_entry().has("id")
	for field: PropertyWidget in _song_fields:
		field.visible = custom
		field.binding.refresh()
	for widget: PropertyWidget in _options.values():
		widget.binding.refresh()


func _music() -> LDMusicHandler:
	return handler as LDMusicHandler


func _add_song(path: String) -> void:
	var error: Error = editor.level_handler.add_custom_music(path)
	if error != OK:
		push_warning("Could not add song '%s': %s" % [path.get_file(), error_string(error)])


func _remove_song(value: String) -> void:
	if _music().get_preview() == MusicDB.get_track(StringName(value)):
		_music().stop_preview()
	editor.level_handler.remove_custom_music(StringName(value))


func _on_custom_music_changed() -> void:
	track_list.set_options(MusicDB.track_options(MusicDB.Picker.TRACK))
	_refresh()


func _pick(value: String) -> void:
	editor.level_handler.set_music(editor.level_handler.active_area, &"music", StringName(value))


func _custom_entry() -> Dictionary:
	var area: LevelArea = editor.level_handler.active_area
	for entry: Dictionary in editor.level_handler.custom_music:
		if area and entry.get("id") == area.music:
			return entry
	
	return {}


func _song_binding(key: String) -> PropertyBinding:
	return PropertyBinding.new(
			func() -> Variant: return str(_custom_entry().get(key, "")),
			func(value: Variant) -> void: _edit_song(key, str(value).strip_edges()),
			SONG_FIELDS.get(key),
			{ "type": TYPE_STRING }
	)


func _edit_song(key: String, value: String) -> void:
	if key == "name" and value.is_empty():
		_refresh()
		return
	
	editor.level_handler.edit_custom_music(StringName(_custom_entry().get("id", "")), key, value)


func _option_binding(key: StringName) -> PropertyBinding:
	var level: LDLevelHandler = editor.level_handler
	return PropertyBinding.new(
			func() -> Variant:
				if not level.active_area:
					return null
				var value: Variant = level.active_area.get(key)
				return str(value) if key == &"music_underwater_layer" else value,
			func(value: Variant) -> void:
				level.set_music(level.active_area, key, StringName(value) if value is String else value),
			OPTIONS.get(key),
			MusicDB.picker_info(MusicDB.Picker.TRACK) if key == &"music_underwater_layer" else { "type": TYPE_BOOL }
	)
