@tool
class_name SettingsCategory
extends Node

@export var page: String = ""
@export var title: String = ""


func page_name() -> String:
	return page if not page.is_empty() else String(name)


func section_title() -> String:
	return title if not title.is_empty() else String(name)


func settings() -> Array[SettingsType]:
	var category_settings: Array[SettingsType] = []
	for child: Node in get_children():
		if child is SettingsType:
			category_settings.append(child)
	return category_settings


func visible_settings() -> Array[SettingsType]:
	var ignored: Array[SettingsType] = _get_ignored_settings()
	var shown: Array[SettingsType] = []
	for setting: SettingsType in settings():
		if not ignored.has(setting):
			shown.append(setting)
	return shown


func restore_defaults() -> void:
	for setting: SettingsType in settings():
		setting._restore_default()
		setting.apply()


func _get_ignored_settings() -> Array[SettingsType]:
	return []


func _apply_setting(setting: SettingsType) -> void:
	push_error("Settings: no apply branch for '%s' in category '%s'." % [setting.setting_key, name])
