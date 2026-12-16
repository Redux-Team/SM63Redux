@tool
class_name SettingsCategoryDisplay
extends SettingsCategory

enum RenderScale {
	VIEWPORT,
	INTEGER,
	FRACTIONAL,
}

const FPS_VALUES: Array[int] = [30, 60, 120, 240, 0]

@export var window_mode: SettingsTypeList
@export var fps_cap: SettingsTypeList
@export var v_sync: SettingsTypeBoolean
@export var render_scale: SettingsTypeList
@export var show_fps: SettingsTypeBoolean

var _fps_layer: CanvasLayer


func _apply_setting(setting: SettingsType) -> void:
	match setting:
		window_mode:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			match window_mode.current_value:
				0:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				1:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
				2:
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
					DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		fps_cap:
			Engine.max_fps = FPS_VALUES[fps_cap.current_value]
		v_sync:
			DisplayServer.window_set_vsync_mode(
					DisplayServer.VSYNC_ENABLED
					if v_sync.current_value
					else DisplayServer.VSYNC_DISABLED
			)
		render_scale:
			if not Engine.is_editor_hint():
				_apply_render_scale(render_scale.current_value as RenderScale)
		show_fps:
			if not Engine.is_editor_hint():
				_show_fps_counter(show_fps.current_value)
		_:
			super(setting)


func _get_ignored_settings() -> Array[SettingsType]:
	var ignored: Array[SettingsType] = []
	if OS.has_feature("mobile"):
		ignored.append(window_mode)
	return ignored


func _apply_render_scale(scale: RenderScale) -> void:
	var window: Window = get_tree().root
	if scale == RenderScale.VIEWPORT:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	else:
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	if scale == RenderScale.INTEGER:
		window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	else:
		window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


func _show_fps_counter(shown: bool) -> void:
	if shown and _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.layer = 128
		var counter: FpsCounter = FpsCounter.new()
		counter.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
		counter.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_fps_layer.add_child(counter)
		add_child.call_deferred(_fps_layer)
	if _fps_layer != null:
		_fps_layer.visible = shown
