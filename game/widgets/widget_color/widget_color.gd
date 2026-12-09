extends PropertyWidget

const SWATCH_SIZE: int = 16
const CHECKER_SIZE: int = 4
const CHECKER_LIGHT: Color = Color("#ffffff")
const CHECKER_DARK: Color = Color("#c8ccd4")
const BORDER: Color = Color("#1b2a41")

@export var label: Label
@export var button: Button

var _color: Color = Color.WHITE
var _edit_alpha: bool = true


func _ready() -> void:
	button.pressed.connect(_open)


func _name(widget_name: String) -> void:
	label.text = widget_name


func _info(widget_info: Dictionary) -> void:
	_edit_alpha = widget_info.get("edit_alpha", true)


func _value(widget_value: Variant) -> void:
	_color = widget_value
	button.text = "#" + _color.to_html(_color.a < 1.0).to_upper()
	button.icon = _swatch(_color)


func _open() -> void:
	UIPicker.open_color(button, label.text, _color, _commit, _edit_alpha)


func _swatch(color: Color) -> ImageTexture:
	var image: Image = Image.create(SWATCH_SIZE, SWATCH_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SWATCH_SIZE:
		for x: int in SWATCH_SIZE:
			@warning_ignore("integer_division")
			var light: bool = (x / CHECKER_SIZE + y / CHECKER_SIZE) % 2 == 0
			var backing: Color = CHECKER_LIGHT if light else CHECKER_DARK
			var edge: bool = x == 0 or y == 0 or x == SWATCH_SIZE - 1 or y == SWATCH_SIZE - 1
			image.set_pixel(x, y, BORDER if edge else backing.blend(color))
	return ImageTexture.create_from_image(image)
