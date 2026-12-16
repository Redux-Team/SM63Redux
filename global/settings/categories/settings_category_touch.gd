@tool
class_name SettingsCategoryTouch
extends SettingsCategory

signal changed

enum Visibility {
	AUTO,
	ALWAYS,
}

@export var visibility: SettingsTypeList
@export var button_size: SettingsTypeFloat
@export var opacity: SettingsTypeFloat
@export var snapping: SettingsTypeBoolean
@export var layout: SettingsTypeDictionary


func is_shown() -> bool:
	return visibility.current_value == Visibility.ALWAYS or Device.is_mobile()


func is_relevant() -> bool:
	return Device.is_mobile() or DisplayServer.is_touchscreen_available()


func _get_ignored_settings() -> Array[SettingsType]:
	return [layout]


func _apply_setting(_setting: SettingsType) -> void:
	changed.emit()
