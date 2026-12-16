@tool
class_name SettingsCategoryGraphics
extends SettingsCategory

signal effects_changed

const PARTICLE_RATIOS: PackedFloat32Array = [0.0, 0.35, 0.65, 1.0]

enum Effects {
	MINIMAL,
	REDUCED,
	FULL,
}

enum Preset {
	LOW,
	MEDIUM,
	HIGH,
	CUSTOM,
}

const PRESET_PARTICLES: PackedInt32Array = [1, 2, 3]
const PRESET_EFFECTS: PackedInt32Array = [Effects.MINIMAL, Effects.REDUCED, Effects.FULL]
const PRESET_BLUR: PackedFloat32Array = [0.0, 50.0, 100.0]

@export var particle_amount: SettingsTypeList
@export var effects_quality: SettingsTypeList
@export var animated_border: SettingsTypeBoolean
@export var ui: SettingsCategoryUI


func effects() -> Effects:
	return effects_quality.current_value as Effects if effects_quality != null else Effects.FULL


func particle_ratio() -> float:
	if Engine.is_editor_hint() or particle_amount == null:
		return 1.0
	return PARTICLE_RATIOS.get(clampi(particle_amount.current_value, 0, PARTICLE_RATIOS.size() - 1))


func preset() -> Preset:
	for index: int in Preset.CUSTOM:
		if (
				particle_amount.current_value == PRESET_PARTICLES.get(index)
				and effects_quality.current_value == PRESET_EFFECTS.get(index)
				and is_equal_approx(ui.blur_strength.current_value, PRESET_BLUR.get(index))
		):
			return index as Preset
	return Preset.CUSTOM


func apply_preset(picked: Preset) -> void:
	if picked == Preset.CUSTOM:
		return
	particle_amount.current_value = PRESET_PARTICLES.get(picked)
	effects_quality.current_value = PRESET_EFFECTS.get(picked)
	ui.blur_strength.current_value = PRESET_BLUR.get(picked)


func blur_weight() -> float:
	if Engine.is_editor_hint():
		return 1.0
	return ui.blur_strength.current_value / 100.0


func apply_effects() -> void:
	if Engine.is_editor_hint():
		return
	var weight: float = blur_weight()
	GDSS.set_global_var("blur_amount", 5.0 * weight)
	if weight <= 0.0:
		GDSS.blur_quality = GDSS.BlurQuality.OFF
	else:
		GDSS.blur_quality = GDSS.BlurQuality.HIGH if effects() == Effects.FULL else GDSS.BlurQuality.LOW
	effects_changed.emit()


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		effects_quality:
			apply_effects()
		particle_amount:
			if not Engine.is_editor_hint():
				effects_changed.emit()
		_:
			super(setting)
