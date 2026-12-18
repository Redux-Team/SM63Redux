class_name DeathPlane
extends Node2D

const DEPTH: float = 256.0
const FADE_OFFSET: float = 48.0
const FADE_LENGTH: float = 512.0
const SOFTNESS: float = 0.1875
const TINT: Color = Color(0.01, 0.01, 0.04)
const SAMPLES: int = 256

static var _fade_texture: Texture2D

var line: float = INF
var area: LevelArea:
	set(value):
		area = value
		refresh()


static func get_fade_texture() -> Texture2D:
	if not _fade_texture:
		var image: Image = Image.create_empty(1, SAMPLES, false, Image.FORMAT_RGBA8)
		for i: int in SAMPLES:
			image.set_pixel(0, i, Color(TINT, fade_alpha(float(i) / (SAMPLES - 1))))
		_fade_texture = ImageTexture.create_from_image(image)
	
	return _fade_texture


static func fade_alpha(progress: float) -> float:
	var depth: float = progress / SOFTNESS
	return 1.0 - 1.0 / (1.0 + depth * depth)


func refresh() -> void:
	line = area.get_content_bottom() + DEPTH if is_instance_valid(area) else INF


func get_content_bottom() -> float:
	return line - DEPTH


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not is_finite(line):
		return
	
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var top: float = line - DEPTH + FADE_OFFSET
	if view.end.y <= top:
		return
	
	draw_texture_rect(get_fade_texture(), Rect2(view.position.x, top, view.size.x, FADE_LENGTH), false)
	var bottom: float = top + FADE_LENGTH
	if view.end.y > bottom:
		draw_rect(Rect2(view.position.x, bottom, view.size.x, view.end.y - bottom), Color(TINT, fade_alpha(1.0)))
