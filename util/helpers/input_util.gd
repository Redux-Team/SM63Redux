class_name InputUtil

const BUTTON_NAMES: PackedStringArray = [
	"A",
	"B",
	"X",
	"Y",
	"View",
	"Home",
	"Menu",
	"LS",
	"RS",
	"LB",
	"RB",
	"D-Up",
	"D-Down",
	"D-Left",
	"D-Right",
]
const AXIS_NAMES: PackedStringArray = [
	"LS Left;LS Right",
	"LS Up;LS Down",
	"RS Left;RS Right",
	"RS Up;RS Down",
	";LT",
	";RT",
]
const ICON_PATH: String = "res://assets/textures/gui/button/controller_icons/"
const FACE_SHEET: Texture2D = preload(ICON_PATH + "controller_face_buttons.png")
const DPAD_SHEET: Texture2D = preload(ICON_PATH + "controller_dpad.png")
const LEFT_STICK_SHEET: Texture2D = preload(ICON_PATH + "controller_joystick_l.png")
const RIGHT_STICK_SHEET: Texture2D = preload(ICON_PATH + "controller_joystick_r.png")
const LEFT_PRESS: Texture2D = preload(ICON_PATH + "joypad_press_l.png")
const RIGHT_PRESS: Texture2D = preload(ICON_PATH + "joypad_press_r.png")
const BUTTON_ICONS: Dictionary[JoyButton, Texture2D] = {
	JOY_BUTTON_BACK: preload(ICON_PATH + "cont_button_map.png"),
	JOY_BUTTON_GUIDE: preload(ICON_PATH + "button_home.png"),
	JOY_BUTTON_START: preload(ICON_PATH + "cont_button_options.png"),
	JOY_BUTTON_LEFT_SHOULDER: preload(ICON_PATH + "button_l_bump.png"),
	JOY_BUTTON_RIGHT_SHOULDER: preload(ICON_PATH + "button_r_bump.png"),
}
const TRIGGER_ICONS: Dictionary[JoyAxis, Texture2D] = {
	JOY_AXIS_TRIGGER_LEFT: preload(ICON_PATH + "button_l_trigger.png"),
	JOY_AXIS_TRIGGER_RIGHT: preload(ICON_PATH + "button_r_trigger.png"),
}
const FACE_FRAMES: Dictionary[JoyButton, int] = {
	JOY_BUTTON_A: 2,
	JOY_BUTTON_B: 4,
	JOY_BUTTON_X: 3,
	JOY_BUTTON_Y: 1,
}
const DPAD_FRAMES: Dictionary[JoyButton, int] = {
	JOY_BUTTON_DPAD_UP: 1,
	JOY_BUTTON_DPAD_DOWN: 2,
	JOY_BUTTON_DPAD_LEFT: 3,
	JOY_BUTTON_DPAD_RIGHT: 4,
}
const FRAME_SIZE: float = 32.0
const FRAME_TRIM: float = 2.0
const SMOOTH_FACTOR: int = 8

static var _icons: Dictionary[String, Texture2D] = {}


static func events_to_string(events: Array[InputEvent]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for event: InputEvent in events:
		parts.append(event_to_string(event))
	return ";".join(parts)


static func string_to_events(string: String) -> Array[InputEvent]:
	var events: Array[InputEvent] = []
	for part: String in string.split(";", false):
		var event: InputEvent = string_to_event(part)
		if event != null:
			events.append(event)
	return events


static func is_controller_event(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


static func display_name(event: InputEvent) -> String:
	if event is InputEventKey:
		var physical: Key = (event as InputEventKey).physical_keycode
		if DisplayServer.get_name() == "headless":
			return OS.get_keycode_string(physical)
		return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical))
	if event is InputEventJoypadButton:
		var index: int = (event as InputEventJoypadButton).button_index
		return BUTTON_NAMES.get(index) if index < BUTTON_NAMES.size() else "Button %d" % index
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if motion.axis >= AXIS_NAMES.size():
			return "Axis %d%s" % [motion.axis, "+" if motion.axis_value > 0.0 else "-"]
		var names: PackedStringArray = AXIS_NAMES.get(motion.axis).split(";")
		return names.get(1) if motion.axis_value > 0.0 else names.get(0)
	if event is InputEventMouseButton:
		return "Mouse %d" % (event as InputEventMouseButton).button_index
	return event.as_text()


static func controller_icon(event: InputEvent) -> Texture2D:
	if event == null or not is_controller_event(event):
		return null
	var key: String = event_to_string(event)
	if not _icons.has(key):
		_icons.set(key, _trimmed(_build_icon(event)))
	return _icons.get(key)


static func event_to_string(event: InputEvent) -> String:
	if event is InputEventKey:
		return "k:%d" % event.physical_keycode
	if event is InputEventJoypadButton:
		return "c:%d" % event.button_index
	if event is InputEventJoypadMotion:
		return "a:%d,%d" % [event.axis, sign(event.axis_value)]
	if event is InputEventMouseButton:
		return "m:%d" % event.button_index
	return ""


static func string_to_event(string: String) -> InputEvent:
	var parts: PackedStringArray = string.split(":", true, 1)
	if parts.size() < 2:
		return null
	
	var prefix: String = parts[0]
	if prefix == "a":
		var axis_parts: PackedStringArray = parts[1].split(",", true, 1)
		if axis_parts.size() < 2:
			return null
		var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
		event.axis = axis_parts[0].to_int() as JoyAxis
		event.axis_value = axis_parts[1].to_int()
		return event
	var value: int = parts[1].to_int()
	if prefix == "k":
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = value as Key
		return event
	if prefix == "c":
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = value as JoyButton
		return event
	if prefix == "m":
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = value as MouseButton
		return event
	return null


static func _build_icon(event: InputEvent) -> Texture2D:
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	if button != null:
		var index: JoyButton = button.button_index
		if FACE_FRAMES.has(index):
			return _frame(FACE_SHEET, FACE_FRAMES.get(index))
		if DPAD_FRAMES.has(index):
			return _frame(DPAD_SHEET, DPAD_FRAMES.get(index))
		if index == JOY_BUTTON_LEFT_STICK or index == JOY_BUTTON_RIGHT_STICK:
			return _region(LEFT_PRESS if index == JOY_BUTTON_LEFT_STICK else RIGHT_PRESS, Rect2(0.0, 4.0, 16.0, 25.0))
		return BUTTON_ICONS.get(index)
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion.axis > JOY_AXIS_RIGHT_Y:
		return TRIGGER_ICONS.get(motion.axis)
	var sheet: Texture2D = LEFT_STICK_SHEET if motion.axis <= JOY_AXIS_LEFT_Y else RIGHT_STICK_SHEET
	var positive: bool = motion.axis_value > 0.0
	if motion.axis == JOY_AXIS_LEFT_Y or motion.axis == JOY_AXIS_RIGHT_Y:
		return _frame(sheet, 2 if positive else 1)
	return _frame(sheet, 4 if positive else 3)


static func _frame(sheet: Texture2D, index: int) -> Texture2D:
	var size: float = FRAME_SIZE - FRAME_TRIM * 2.0
	return _region(sheet, Rect2(index * FRAME_SIZE + FRAME_TRIM, FRAME_TRIM, size, size))


static func _trimmed(texture: Texture2D) -> Texture2D:
	var image: Image = texture.get_image() if texture != null else null
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	return smooth_pixels(image.get_region(image.get_used_rect()))


## Upscales pixel art by a whole factor and adds mipmaps, so it stays crisp and even at any size when drawn with
## [constant CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS].
static func smooth_pixels(image: Image) -> ImageTexture:
	var big: Image = image.duplicate() as Image
	if big.is_compressed():
		big.decompress()
	big.convert(Image.FORMAT_RGBA8)
	big.resize(big.get_width() * SMOOTH_FACTOR, big.get_height() * SMOOTH_FACTOR, Image.INTERPOLATE_NEAREST)
	big.generate_mipmaps()
	return ImageTexture.create_from_image(big)


static func _region(texture: Texture2D, region: Rect2) -> AtlasTexture:
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = region
	return atlas
