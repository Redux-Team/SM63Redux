class_name TouchControls
extends Control

signal selection_changed

const ICON_PATH: String = "res://assets/textures/gui/button/touch_icons/"
const BASE_RADIUS: float = 20.0
const ICON_RATIO: float = 1.6
const HIT_SLACK: float = 1.25
const SNAP_DISTANCE: float = 6.0
const MIN_SCALE: float = 0.5
const MAX_SCALE: float = 2.0
const MOUSE_FINGER: int = -1
const FILL: Color = Color(0.0, 0.0, 0.0, 0.45)
const PRESSED_FILL: Color = Color(1.0, 1.0, 1.0, 0.45)
const GLASS_TINT: Color = Color(0.05, 0.07, 0.12)
const PRESSED_GLASS_TINT: Color = Color(1.0, 1.0, 1.0)
const GLASS_BLUR: float = 4.0
const GLASS_SHADER: Shader = preload("res://shader/touch_glass.gdshader")
const UNAVAILABLE_ALPHA: float = 0.3
const FADE_SPEED: float = 6.0
const EDIT_MIN_ALPHA: float = 0.2
const OUTLINE: Color = Color(1.0, 1.0, 1.0, 0.5)
const ACCENT: Color = Color("#6496ed")
const GUIDE: Color = Color(0.39, 0.59, 0.93, 0.6)
const BUTTONS: Dictionary[StringName, Dictionary] = {
	&"left": {
		"name": "Left", "icon": "button_left", "actions": [&"move_left"], "slide": true,
		"anchor": Vector2(0.0, 1.0), "offset": Vector2(32.0, -44.0), "scale": 1.0,
	},
	&"right": {
		"name": "Right", "icon": "button_right", "actions": [&"move_right"], "slide": true,
		"anchor": Vector2(0.0, 1.0), "offset": Vector2(80.0, -44.0), "scale": 1.0,
	},
	&"pound": {
		"name": "Pound", "icon": "button_gpound", "actions": [&"ground_pound"], "slide": false, "needs": "pound",
		"anchor": Vector2(0.0, 1.0), "offset": Vector2(56.0, -96.0), "scale": 0.85,
	},
	&"jump": {
		"name": "Jump", "icon": "button_up", "actions": [&"jump", &"move_up"], "slide": false,
		"anchor": Vector2(1.0, 1.0), "offset": Vector2(-40.0, -44.0), "scale": 1.2,
	},
	&"crouch": {
		"name": "Crouch", "icon": "button_down", "actions": [&"crouch", &"dive", &"move_down"], "slide": false,
		"anchor": Vector2(1.0, 1.0), "offset": Vector2(-96.0, -32.0), "scale": 0.9,
	},
	&"spin": {
		"name": "Spin", "icon": "button_spin", "actions": [&"spin"], "slide": false,
		"anchor": Vector2(1.0, 1.0), "offset": Vector2(-40.0, -104.0), "scale": 0.9,
	},
	&"fludd": {
		"name": "Spray", "icon": "button_fludd_use", "actions": [&"use_fludd"], "slide": false, "needs": "fludd",
		"anchor": Vector2(1.0, 1.0), "offset": Vector2(-96.0, -84.0), "scale": 0.9,
	},
	&"nozzle": {
		"name": "Nozzle", "icon": "button_fludd_swap", "actions": [&"switch_nozzle"], "slide": false,
		"needs": "nozzles",
		"anchor": Vector2(1.0, 1.0), "offset": Vector2(-146.0, -52.0), "scale": 0.8,
	},
	&"pause": {
		"name": "Pause", "icon": "button_pause", "actions": [&"pause"], "slide": false,
		"anchor": Vector2(1.0, 0.0), "offset": Vector2(-22.0, 22.0), "scale": 0.7,
	},
}

static var _textures: Dictionary[StringName, Texture2D] = {}
static var _white: Texture2D

@export var editing: bool = false:
	set(value):
		editing = value
		mouse_filter = Control.MOUSE_FILTER_STOP if editing else Control.MOUSE_FILTER_IGNORE
@export var level: Level

var layout: Dictionary = {}
var selected: StringName = &""

var _fingers: Dictionary[int, StringName] = {}
var _held: Dictionary[StringName, int] = {}
var _lit: Dictionary[StringName, bool] = {}
var _grab: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _guides: PackedVector2Array = []
var _fades: Dictionary[StringName, float] = {}
var _faces: Control
var _glass: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if editing else Control.MOUSE_FILTER_IGNORE
	_glass = ShaderMaterial.new()
	_glass.shader = GLASS_SHADER
	_faces = Control.new()
	_faces.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_faces.set_anchors_preset(Control.PRESET_FULL_RECT)
	_faces.draw.connect(_draw_faces)
	add_child(_faces)
	layout = Settings.touch.layout.current_value.duplicate(true)
	Settings.touch.changed.connect(_on_settings_changed)
	Settings.graphics.effects_changed.connect(_on_effects_changed)
	resized.connect(_redraw)
	_on_settings_changed()
	_on_effects_changed()


func _exit_tree() -> void:
	_release_all()


func _in_dialogue() -> bool:
	return level != null and level.dialog != null and level.dialog.is_open()


func _process(delta: float) -> void:
	var shown: bool = editing or (Settings.touch.is_shown() and not PauseScreen.is_paused() and not _in_dialogue())
	if shown != visible:
		visible = shown
		if not shown:
			_release_all()
	if not visible:
		return
	for id: StringName in BUTTONS:
		var lit: bool = not editing and _is_pressed(id)
		if lit != _lit.has(id):
			if lit:
				_lit.set(id, true)
			else:
				_lit.erase(id)
			_redraw()
		var current: float = _fades.get(id, 1.0)
		var target: float = 1.0 if _is_available(id) else UNAVAILABLE_ALPHA
		if not is_equal_approx(current, target):
			_fades.set(id, move_toward(current, target, delta * FADE_SPEED))
			_redraw()


func _draw() -> void:
	for id: StringName in BUTTONS:
		var center: Vector2 = center_of(id)
		var radius: float = radius_of(id)
		var alpha: float = _fades.get(id, 1.0)
		var pressed: bool = _lit.has(id)
		if material == null:
			var fill: Color = PRESSED_FILL if pressed else FILL
			draw_circle(center, radius, Color(fill, fill.a * alpha), true, -1.0, true)
			continue
		var tint: Color = PRESSED_GLASS_TINT if pressed else GLASS_TINT
		var bounds: Rect2 = Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		draw_texture_rect(_white_texture(), bounds, false, Color(tint, alpha))


func _draw_faces() -> void:
	for id: StringName in BUTTONS:
		var center: Vector2 = center_of(id)
		var radius: float = radius_of(id)
		var alpha: float = _fades.get(id, 1.0)
		_faces.draw_circle(center, radius, Color(OUTLINE, OUTLINE.a * alpha), false, 1.5, true)
		var icon_size: Vector2 = Vector2.ONE * radius * ICON_RATIO
		var icon_rect: Rect2 = Rect2(center - icon_size / 2.0, icon_size)
		_faces.draw_texture_rect(_texture(id), icon_rect, false, Color(1.0, 1.0, 1.0, alpha))
	if not editing:
		return
	for index: int in range(0, _guides.size(), 2):
		_faces.draw_line(_guides.get(index), _guides.get(index + 1), GUIDE, 1.0, true)
	if not selected.is_empty():
		_faces.draw_circle(center_of(selected), radius_of(selected) + 3.0, ACCENT, false, 2.0, true)


func _input(event: InputEvent) -> void:
	if editing or not visible:
		return
	var local: InputEvent = make_input_local(event)
	var touch: InputEventScreenTouch = local as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_press_finger(touch.index, touch.position)
		else:
			_release_finger(touch.index)
		return
	var drag: InputEventScreenDrag = local as InputEventScreenDrag
	if drag != null:
		_move_finger(drag.index, drag.position)
		return
	if DisplayServer.is_touchscreen_available():
		return
	var click: InputEventMouseButton = local as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			_press_finger(MOUSE_FINGER, click.position)
		else:
			_release_finger(MOUSE_FINGER)
		return
	var motion: InputEventMouseMotion = local as InputEventMouseMotion
	if motion != null and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_move_finger(MOUSE_FINGER, motion.position)


func _gui_input(event: InputEvent) -> void:
	if not editing:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if click.pressed:
			select(button_at(click.position))
			_dragging = not selected.is_empty()
			_grab = center_of(selected) - click.position if _dragging else Vector2.ZERO
		else:
			_dragging = false
			_guides.clear()
			_redraw()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null:
		return
	var over: bool = _dragging or not button_at(motion.position).is_empty()
	mouse_default_cursor_shape = Control.CURSOR_MOVE if over else Control.CURSOR_ARROW
	if _dragging:
		accept_event()
		_move_to(selected, motion.position + _grab)


func _is_pressed(id: StringName) -> bool:
	return _held.has(id) or Input.is_action_pressed(BUTTONS.get(id).get("actions").front())


func select(id: StringName) -> void:
	selected = id
	selection_changed.emit()
	_redraw()


func is_dragging() -> bool:
	return _dragging


func display_name(id: StringName) -> String:
	return BUTTONS.get(id, {}).get("name", "")


func scale_of(id: StringName) -> float:
	return _entry(id).get("scale", 1.0)


func set_scale_of(id: StringName, value: float) -> void:
	var entry: Dictionary = _placement(id)
	entry.set("scale", clampf(value, MIN_SCALE, MAX_SCALE))
	layout.set(id, entry)
	_redraw()


func reset() -> void:
	layout = {}
	_redraw()


func center_of(id: StringName) -> Vector2:
	var entry: Dictionary = _entry(id)
	var anchor: Vector2 = entry.get("anchor", Vector2.ZERO)
	var offset: Vector2 = entry.get("offset", Vector2.ZERO)
	return anchor * size + offset


func radius_of(id: StringName) -> float:
	return BASE_RADIUS * scale_of(id) * Settings.touch.button_size.current_value / 100.0


func button_at(point: Vector2) -> StringName:
	var best: StringName = &""
	var best_distance: float = INF
	for id: StringName in BUTTONS:
		var distance: float = point.distance_to(center_of(id))
		if distance <= radius_of(id) * HIT_SLACK and distance < best_distance:
			best = id
			best_distance = distance
	return best


func _entry(id: StringName) -> Dictionary:
	var saved: Variant = layout.get(id)
	return saved if saved is Dictionary else BUTTONS.get(id, {})


func _placement(id: StringName) -> Dictionary:
	var entry: Dictionary = _entry(id)
	return { "anchor": entry.get("anchor"), "offset": entry.get("offset"), "scale": entry.get("scale", 1.0) }


func _move_to(id: StringName, target: Vector2) -> void:
	var radius: float = radius_of(id)
	var point: Vector2 = target.clamp(Vector2.ONE * radius, size - Vector2.ONE * radius)
	_guides.clear()
	if Settings.touch.snapping.current_value:
		var xs: PackedFloat32Array = [size.x / 2.0]
		var ys: PackedFloat32Array = [size.y / 2.0]
		for other: StringName in BUTTONS:
			if other != id:
				xs.append(center_of(other).x)
				ys.append(center_of(other).y)
		point.x = _snap(point.x, xs)
		point.y = _snap(point.y, ys)
		if xs.has(point.x):
			_guides.append_array([Vector2(point.x, 0.0), Vector2(point.x, size.y)])
		if ys.has(point.y):
			_guides.append_array([Vector2(0.0, point.y), Vector2(size.x, point.y)])
	var anchor: Vector2 = (point / size).round()
	var entry: Dictionary = _placement(id)
	entry.set("anchor", anchor)
	entry.set("offset", point - anchor * size)
	layout.set(id, entry)
	_redraw()


func _snap(value: float, targets: PackedFloat32Array) -> float:
	var snapped_value: float = value
	var best: float = SNAP_DISTANCE
	for target: float in targets:
		if absf(target - value) <= best:
			best = absf(target - value)
			snapped_value = target
	return snapped_value


func _press_finger(finger: int, point: Vector2) -> void:
	var id: StringName = button_at(point)
	if id.is_empty():
		return
	get_viewport().set_input_as_handled()
	_release_finger(finger)
	_fingers.set(finger, id)
	_hold(id, 1)


func _move_finger(finger: int, point: Vector2) -> void:
	var current: StringName = _fingers.get(finger, &"")
	if current.is_empty() or not BUTTONS.get(current).get("slide", false):
		return
	get_viewport().set_input_as_handled()
	var next: StringName = button_at(point)
	if next.is_empty() or next == current or not BUTTONS.get(next).get("slide", false):
		return
	_fingers.set(finger, next)
	_hold(current, -1)
	_hold(next, 1)


func _release_finger(finger: int) -> void:
	var id: StringName = _fingers.get(finger, &"")
	if id.is_empty():
		return
	_fingers.erase(finger)
	_hold(id, -1)


func _hold(id: StringName, change: int) -> void:
	var count: int = _held.get(id, 0) + change
	if count <= 0:
		_held.erase(id)
		_send(id, false)
	else:
		_held.set(id, count)
		if count == 1 and change > 0:
			_send(id, true)
	_redraw()


func _release_all() -> void:
	for id: StringName in _held.keys():
		_send(id, false)
	_held.clear()
	_fingers.clear()
	_redraw()


func _send(id: StringName, pressed: bool) -> void:
	for action: StringName in BUTTONS.get(id).get("actions", []):
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		event.strength = 1.0 if pressed else 0.0
		Input.parse_input_event(event)


func _texture(id: StringName) -> Texture2D:
	if not _textures.has(id):
		var source: Texture2D = load(ICON_PATH + String(BUTTONS.get(id).get("icon")) + ".png")
		_textures.set(id, InputUtil.smooth_pixels(source.get_image()))
	return _textures.get(id)


func _is_available(id: StringName) -> bool:
	var player: Player = level.get_player() if not editing and level != null else null
	if player == null:
		return true
	match BUTTONS.get(id).get("needs", ""):
		"fludd":
			return player.fludd.equipped_nozzle != PlayerFludd.Nozzle.NONE
		"nozzles":
			return player.fludd.held_nozzles.values().count(true) > 1
		"pound":
			return player.ground_pound.can_start()
	return true


func _redraw() -> void:
	queue_redraw()
	if _faces != null:
		_faces.queue_redraw()


static func _white_texture() -> Texture2D:
	if _white == null:
		var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(image)
	return _white


func _on_effects_changed() -> void:
	var minimal: bool = Settings.graphics.effects() == SettingsCategoryGraphics.Effects.MINIMAL
	material = null if minimal else _glass
	_glass.set_shader_parameter(&"blur", GLASS_BLUR * Settings.graphics.blur_weight())
	_redraw()


func _on_settings_changed() -> void:
	if not editing:
		layout = Settings.touch.layout.current_value.duplicate(true)
	var opacity: float = Settings.touch.opacity.current_value / 100.0
	modulate.a = maxf(opacity, EDIT_MIN_ALPHA) if editing else opacity
	_redraw()
