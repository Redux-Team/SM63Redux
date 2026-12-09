@tool
class_name SettingsCategoryLevelDesigner
extends SettingsCategory

signal music_changed
signal layout_changed

@export var tooltip_delay: SettingsTypeFloat
@export var editor_music: SettingsTypeChecklist
@export var loop_music: SettingsTypeBoolean
@export var player_ghost_length: SettingsTypeFloat
@export var layout: SettingsTypeList
@export var ui_size: SettingsTypeList
@export var dialog_tags: SettingsTypeList


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var options: PackedStringArray = PackedStringArray()
	for track: MusicTrack in MusicDB.get_tracks_in(MusicTrack.Category.EDITOR):
		options.append(track.display_name)
	editor_music.options = options


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		editor_music, loop_music:
			music_changed.emit()
		layout, ui_size:
			layout_changed.emit()
		_:
			super(setting)


func is_tooltip_enabled() -> bool:
	return tooltip_delay.current_value < tooltip_delay.maximum


func get_editor_tracks() -> Array[MusicTrack]:
	var picked: Array[MusicTrack] = []
	picked.assign(MusicDB.get_tracks_in(MusicTrack.Category.EDITOR).filter(
			func(track: MusicTrack) -> bool:
				return editor_music.is_checked(track.display_name)
	))
	return picked
