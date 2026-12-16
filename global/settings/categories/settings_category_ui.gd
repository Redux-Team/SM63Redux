@tool
class_name SettingsCategoryUI
extends SettingsCategory

signal scale_changed

const POPUP_CHECK: Texture2D = preload("res://assets/textures/gui/dropdown_check.png")
const POPUP_BLANK: Texture2D = preload("res://assets/textures/gui/dropdown_blank.png")
const BASE_SCALE: float = 0.8

@export var scale: SettingsTypeFloat
@export var blur_strength: SettingsTypeFloat
@export var animations: SettingsTypeBoolean
@export var cursor_size: SettingsTypeFloat
@export var hide_cursor: SettingsTypeBoolean
@export var graphics: SettingsCategoryGraphics


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var fallback: Theme = ThemeDB.get_default_theme()
	fallback.set_icon(&"radio_checked", &"PopupMenu", POPUP_CHECK)
	fallback.set_icon(&"radio_unchecked", &"PopupMenu", POPUP_BLANK)


func factor() -> float:
	return scale.current_value * BASE_SCALE


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		scale:
			# This is to make scaling consistent with hiDPI displays
			get_window().content_scale_factor = factor()
			scale_changed.emit()
		blur_strength:
			graphics.apply_effects()
		animations:
			GDSS.animations_enabled = animations.current_value
		cursor_size:
			if not Engine.is_editor_hint():
				GameCursor.set_scale(cursor_size.current_value / 100.0)
		_:
			super(setting)
