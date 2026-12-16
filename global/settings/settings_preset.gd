@tool
class_name SettingsPreset
extends Resource

enum ControlMode {
	CLASSIC,
	MODERN,
}

@export var preset_name: String
@export var mode: ControlMode = ControlMode.MODERN
@export var bindings: Array[SettingsBinding]


static func from_dictionary(data: Dictionary) -> SettingsPreset:
	var preset: SettingsPreset = SettingsPreset.new()
	preset.preset_name = String(data.get("name", ""))
	var stored_mode: int = int(data.get("mode", ControlMode.MODERN))
	preset.mode = clampi(stored_mode, 0, ControlMode.size() - 1) as ControlMode
	var stored: Dictionary = data.get("bindings", {})
	for setting_key: Variant in stored.keys():
		var events: String = String(stored.get(setting_key))
		preset.set_events(String(setting_key), InputUtil.string_to_events(events))
	return preset


func events_for(setting_key: String) -> Array[InputEvent]:
	for binding: SettingsBinding in bindings:
		if binding.setting_key == setting_key:
			return binding.events.duplicate()
	return []


func has_events(setting_key: String) -> bool:
	for binding: SettingsBinding in bindings:
		if binding.setting_key == setting_key:
			return true
	return false


func set_events(setting_key: String, events: Array[InputEvent]) -> void:
	for binding: SettingsBinding in bindings:
		if binding.setting_key == setting_key:
			binding.events = events.duplicate()
			return
	var binding: SettingsBinding = SettingsBinding.new()
	binding.setting_key = setting_key
	binding.events = events.duplicate()
	bindings.append(binding)


func to_dictionary() -> Dictionary:
	var stored: Dictionary = {}
	for binding: SettingsBinding in bindings:
		stored.set(binding.setting_key, InputUtil.events_to_string(binding.events))
	return { "name": preset_name, "mode": mode, "bindings": stored }
