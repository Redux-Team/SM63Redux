class_name DialogProgress
extends Control

enum Prompt {
	NONE,
	MORE,
	END,
}

const ICON_HEIGHT: float = 10.0
const ICON_GAP: float = 3.0
const OTHER_ALPHA: float = 0.3
const MAX_PAGES: int = 8
const ARROW_SIZE: Vector2 = Vector2(9.0, 6.0)
const END_SIZE: float = 4.0
const PROMPT_GAP: float = 10.0
const BOB_SPEED: float = 7.0
const BOB_HEIGHT: float = 1.5
const FADE_IN_TIME: float = 0.12

@export var color: Color = Color.WHITE
@export var page_icon: Texture2D

var pages: int = 1
var accent: Color = Color.WHITE

var _page: int = 0
var _prompt: Prompt = Prompt.NONE
var _time: float = 0.0


func _ready() -> void:
	set_process(false)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var middle: float = size.y / 2.0
	var right: float = size.x - ARROW_SIZE.x
	if pages > 1 and pages <= MAX_PAGES and page_icon:
		var icon: Vector2 = page_icon.get_size() * (ICON_HEIGHT / page_icon.get_height())
		var step: float = icon.x + ICON_GAP
		var last: float = right - PROMPT_GAP - icon.x
		for i: int in pages:
			var corner: Vector2 = Vector2(last - (pages - 1 - i) * step, middle - icon.y / 2.0)
			var shade: Color = Color.WHITE if i == _page else Color(1.0, 1.0, 1.0, OTHER_ALPHA)
			draw_texture_rect(page_icon, Rect2(corner, icon), false, shade)
	
	var shown: float = clampf(_time / FADE_IN_TIME, 0.0, 1.0)
	var center: Vector2 = Vector2(size.x - ARROW_SIZE.x / 2.0, middle)
	match _prompt:
		Prompt.MORE:
			var bob: float = (sin(_time * BOB_SPEED) * 0.5 + 0.5) * BOB_HEIGHT * 2.0
			var tip: Vector2 = center + Vector2(0.0, ARROW_SIZE.y / 2.0 + bob - BOB_HEIGHT)
			var half: Vector2 = Vector2(ARROW_SIZE.x / 2.0, ARROW_SIZE.y)
			draw_colored_polygon(
					PackedVector2Array([tip - half, tip + Vector2(half.x, -half.y), tip]),
					Color(accent, shown),
			)
		Prompt.END:
			var reach: float = END_SIZE * lerpf(0.5, 1.0, shown)
			draw_colored_polygon(
					PackedVector2Array([
						center + Vector2(0.0, -reach),
						center + Vector2(reach, 0.0),
						center + Vector2(0.0, reach),
						center + Vector2(-reach, 0.0),
					]),
					Color(accent, shown),
			)


func show_page(page: int, prompt: Prompt) -> void:
	_page = page
	if prompt != _prompt:
		_time = 0.0
	_prompt = prompt
	set_process(prompt != Prompt.NONE)
	queue_redraw()
