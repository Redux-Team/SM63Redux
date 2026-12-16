class_name GameCursor
extends Node

enum Frame {
	POINT,
	GRAB,
	OPEN,
}

const SHEET: Texture2D = preload("res://assets/textures/cursor/game_cursor_border.png")
const FRAME_SIZE: int = 32
const SMOOTH_FACTOR: int = 8
const HOTSPOTS: Dictionary[Frame, Vector2] = {
	Frame.POINT: Vector2(5, 6),
	Frame.GRAB: Vector2(16, 16),
	Frame.OPEN: Vector2(16, 16),
}
const HOVER_SHAPES: Array[Input.CursorShape] = [
	Input.CURSOR_MOVE,
	Input.CURSOR_HSIZE,
	Input.CURSOR_VSIZE,
	Input.CURSOR_BDIAGSIZE,
	Input.CURSOR_FDIAGSIZE,
	Input.CURSOR_HSPLIT,
	Input.CURSOR_VSPLIT,
]
const GRAB_SHAPES: Array[Input.CursorShape] = [Input.CURSOR_DRAG, Input.CURSOR_CAN_DROP]
const SHAPE_COUNT: int = Input.CURSOR_HELP + 1

static var _scale: float = 1.0
static var _images: Dictionary[Frame, Image] = {}
static var _held: bool = false


static func set_scale(value: float) -> void:
	_scale = value
	_images.clear()
	_refresh()


static func _refresh() -> void:
	for shape: int in SHAPE_COUNT:
		_apply(shape as Input.CursorShape)


static func _apply(shape: Input.CursorShape) -> void:
	if _images.is_empty():
		_build()
	var frame: Frame = _frame_for(shape)
	Input.set_custom_mouse_cursor(_images.get(frame), shape, HOTSPOTS.get(frame) * _scale)


static func _frame_for(shape: Input.CursorShape) -> Frame:
	if GRAB_SHAPES.has(shape):
		return Frame.GRAB
	if HOVER_SHAPES.has(shape):
		return Frame.GRAB if _held else Frame.OPEN
	return Frame.POINT


static func _build() -> void:
	var sheet: Image = SHEET.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	var target: int = roundi(FRAME_SIZE * _scale)
	for frame: Frame in HOTSPOTS:
		var image: Image = sheet.get_region(Rect2i(frame * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE))
		if is_equal_approx(_scale, roundf(_scale)):
			image.resize(target, target, Image.INTERPOLATE_NEAREST)
		else:
			image.resize(FRAME_SIZE * SMOOTH_FACTOR, FRAME_SIZE * SMOOTH_FACTOR, Image.INTERPOLATE_NEAREST)
			image.resize(target, target, Image.INTERPOLATE_TRILINEAR)
		_images.set(frame, image)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_refresh()


func _process(_delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN:
		return
	var hidden: bool = (
			Settings.ui.hide_cursor.current_value
			and PauseScreen.is_playing()
			and not Settings.touch.is_shown()
			and not Singleton.debug_display_shown
	)
	var mode: Input.MouseMode = Input.MOUSE_MODE_HIDDEN if hidden else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _input(event: InputEvent) -> void:
	var held: bool = _held
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null:
		held = click.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE) != 0
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		held = motion.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE) != 0
	if held != _held:
		_held = held
		for shape: Input.CursorShape in HOVER_SHAPES:
			_apply(shape)
