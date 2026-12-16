@tool
class_name SettingsCategoryAudio
extends SettingsCategory

const SILENT_DB: float = -80.0

@export var output_device: SettingsTypeList
@export var master_volume: SettingsTypeFloat
@export var music_volume: SettingsTypeFloat
@export var sfx_volume: SettingsTypeFloat
@export var player_volume: SettingsTypeFloat
@export var mute_unfocused: SettingsTypeBoolean


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var devices: PackedStringArray = PackedStringArray()
	devices.append_array(AudioServer.get_output_device_list())
	output_device.options = devices


func _notification(what: int) -> void:
	if Engine.is_editor_hint() or master_volume == null:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mute_unfocused.current_value:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_apply_bus(&"Master", master_volume)


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		output_device:
			AudioServer.output_device = output_device.options[output_device.current_value]
		master_volume:
			_apply_bus(&"Master", master_volume)
		music_volume:
			_apply_bus(&"Music", music_volume)
		sfx_volume:
			_apply_bus(&"SFX", sfx_volume)
		player_volume:
			_apply_bus(&"Player", player_volume)
		_:
			super(setting)


func _apply_bus(bus: StringName, volume: SettingsTypeFloat) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	var gain: float = volume.current_value / 100.0
	AudioServer.set_bus_volume_db(index, maxf(linear_to_db(gain * gain), SILENT_DB))
	AudioServer.set_bus_mute(index, is_zero_approx(volume.current_value))
