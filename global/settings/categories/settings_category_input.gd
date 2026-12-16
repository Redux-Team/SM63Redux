@tool
class_name SettingsCategoryInput
extends SettingsCategory

signal presets_changed
signal device_changed

const CLASSIC_LINKS: Dictionary[String, String] = {
	"move_up": "jump",
	"move_down": "crouch",
	"dive": "crouch",
	"interact": "ground_pound",
	"skip_dialogue": "spin",
}
const DEFAULT_PRESET: String = "Modern"
const CUSTOM_NAME: String = "Custom"
const DEVICE_AXIS_THRESHOLD: float = 0.5

@export var move_left: SettingsTypeInput
@export var move_right: SettingsTypeInput
@export var move_up: SettingsTypeInput
@export var move_down: SettingsTypeInput
@export var jump: SettingsTypeInput
@export var crouch: SettingsTypeInput
@export var dive: SettingsTypeInput
@export var ground_pound: SettingsTypeInput
@export var spin: SettingsTypeInput
@export var use_fludd: SettingsTypeInput
@export var switch_nozzle: SettingsTypeInput
@export var interact: SettingsTypeInput
@export var skip_dialogue: SettingsTypeInput
@export var stick_deadzone: SettingsTypeFloat
@export var builtin_presets: Array[SettingsPreset] = []

var active_preset: SettingsPreset
var custom_presets: Array[SettingsPreset] = []
var using_controller: bool = false


func _ready() -> void:
	if not Engine.is_editor_hint():
		Singleton.input_emulation_changed.connect(_on_input_emulation_changed)


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or Singleton.input_emulation != Singleton.InputEmulation.NONE:
		return
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	var controller: bool = false
	if event is InputEventJoypadButton or (motion != null and absf(motion.axis_value) > DEVICE_AXIS_THRESHOLD):
		controller = true
	elif not event is InputEventKey:
		return
	_set_controller(controller)


func mode() -> SettingsPreset.ControlMode:
	return active_preset.mode if active_preset != null else SettingsPreset.ControlMode.MODERN


func presets() -> Array[SettingsPreset]:
	var all: Array[SettingsPreset] = builtin_presets.duplicate()
	all.append_array(custom_presets)
	return all


func find_preset(preset_name: String) -> SettingsPreset:
	for preset: SettingsPreset in presets():
		if preset.preset_name == preset_name:
			return preset
	return null


func builtin_for(control_mode: SettingsPreset.ControlMode) -> SettingsPreset:
	for builtin: SettingsPreset in builtin_presets:
		if builtin.mode == control_mode:
			return builtin
	return null


func is_builtin(preset: SettingsPreset) -> bool:
	return builtin_presets.has(preset)


func is_linked(setting: SettingsTypeInput) -> bool:
	return mode() == SettingsPreset.ControlMode.CLASSIC and CLASSIC_LINKS.has(setting.setting_key)


func linked_to(setting: SettingsTypeInput) -> Array[SettingsTypeInput]:
	var linked: Array[SettingsTypeInput] = []
	if mode() != SettingsPreset.ControlMode.CLASSIC:
		return linked
	for target: SettingsTypeInput in inputs():
		if CLASSIC_LINKS.get(target.setting_key, "") == setting.setting_key:
			linked.append(target)
	return linked


func inputs() -> Array[SettingsTypeInput]:
	var found: Array[SettingsTypeInput] = []
	for setting: SettingsType in settings():
		if setting is SettingsTypeInput:
			found.append(setting as SettingsTypeInput)
	return found


func select(preset: SettingsPreset) -> void:
	active_preset = preset
	for setting: SettingsTypeInput in inputs():
		if preset.has_events(setting.setting_key):
			setting.current_value = preset.events_for(setting.setting_key)
		else:
			setting._restore_default()
	_sync_links()
	presets_changed.emit()


func select_default() -> void:
	var preset: SettingsPreset = find_preset(DEFAULT_PRESET)
	select(preset if preset != null else builtin_presets.front())


func restore_defaults() -> void:
	stick_deadzone._restore_default()
	stick_deadzone.apply()
	select_default()


func rebind(setting: SettingsTypeInput, events: Array[InputEvent]) -> void:
	_ensure_custom()
	setting.current_value = events
	_sync_links()
	_store()
	presets_changed.emit()


func set_mode(new_mode: SettingsPreset.ControlMode) -> void:
	if mode() == new_mode:
		return
	_ensure_custom()
	active_preset.mode = new_mode
	_sync_links()
	_store()
	presets_changed.emit()


func save_to(config: ConfigFile) -> void:
	var active_name: String = active_preset.preset_name if active_preset != null else ""
	config.set_value(name, "active_preset", active_name)
	config.set_value(name, "custom_presets", custom_presets.map(_preset_to_dictionary))


func load_from(config: ConfigFile) -> void:
	import_presets(config.get_value(name, "custom_presets", []))
	var preset: SettingsPreset = find_preset(config.get_value(name, "active_preset", "") as String)
	if preset == null:
		select_default()
	else:
		select(preset)


func export_presets() -> Array:
	return custom_presets.map(_preset_to_dictionary)


func import_presets(stored: Array) -> void:
	custom_presets.clear()
	for data: Variant in stored:
		if data is Dictionary:
			var preset: SettingsPreset = SettingsPreset.from_dictionary(data as Dictionary)
			preset.preset_name = _unique_name(preset.preset_name)
			custom_presets.append(preset)


func _set_controller(controller: bool) -> void:
	if controller != using_controller:
		using_controller = controller
		device_changed.emit()


func _on_input_emulation_changed() -> void:
	match Singleton.input_emulation:
		Singleton.InputEmulation.CONTROLLER:
			_set_controller(true)
		Singleton.InputEmulation.KEYBOARD, Singleton.InputEmulation.TOUCH:
			_set_controller(false)


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		stick_deadzone:
			for input: SettingsTypeInput in inputs():
				if InputMap.has_action(input.setting_key):
					InputMap.action_set_deadzone(input.setting_key, stick_deadzone.current_value / 100.0)
		_:
			super(setting)


func _get_ignored_settings() -> Array[SettingsType]:
	var ignored: Array[SettingsType] = []
	ignored.append(stick_deadzone)
	for setting: SettingsTypeInput in inputs():
		if is_linked(setting):
			ignored.append(setting)
	return ignored


func _ensure_custom() -> void:
	if active_preset == null or is_builtin(active_preset):
		_fork(CUSTOM_NAME)


func _fork(base_name: String) -> void:
	var preset: SettingsPreset = SettingsPreset.new()
	preset.preset_name = _unique_name(base_name)
	preset.mode = mode()
	custom_presets.append(preset)
	active_preset = preset
	_store()


func _store() -> void:
	if active_preset == null or is_builtin(active_preset):
		return
	for setting: SettingsTypeInput in inputs():
		active_preset.set_events(setting.setting_key, setting.current_value)


func _sync_links() -> void:
	if mode() != SettingsPreset.ControlMode.CLASSIC:
		return
	for setting: SettingsTypeInput in inputs():
		var source: SettingsTypeInput = _find_input(CLASSIC_LINKS.get(setting.setting_key, ""))
		if source != null:
			setting.current_value = source.current_value.duplicate()


func _find_input(setting_key: String) -> SettingsTypeInput:
	for setting: SettingsTypeInput in inputs():
		if setting.setting_key == setting_key:
			return setting
	return null


func _unique_name(base_name: String) -> String:
	var taken: PackedStringArray = PackedStringArray()
	for preset: SettingsPreset in presets():
		taken.append(preset.preset_name)
	if not taken.has(base_name):
		return base_name
	var number: int = 2
	while taken.has("%s %d" % [base_name, number]):
		number += 1
	return "%s %d" % [base_name, number]


func _preset_to_dictionary(preset: SettingsPreset) -> Dictionary:
	return preset.to_dictionary()
