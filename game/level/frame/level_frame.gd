class_name LevelFrame
extends Control

const ASPECT: float = 16.0 / 9.0
const BASE_COLOR: Color = Color("#2c2c31")
const PATTERN_COLOR: Color = Color(1.0, 1.0, 1.0, 0.08)
const PATTERN_SCALE: float = 2.0
const PATTERN_ANGLE: float = deg_to_rad(-25.0)
const SCROLL_SPEED: float = 8.0
const SHADOW_SIZE: int = 10
const SHADOW_OFFSET: Vector2 = Vector2(0.0, 3.0)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)

@export var container: SubViewportContainer
@export var viewport: SubViewport
@export var pattern: Texture2D

var _scroll: Vector2 = Vector2.ZERO
var _shadow: StyleBoxFlat = StyleBoxFlat.new()
var _covered: bool = false
var _animated: bool = false


func _ready() -> void:
	var root: Window = get_tree().root
	viewport.canvas_item_default_texture_filter = root.canvas_item_default_texture_filter
	viewport.canvas_item_default_texture_repeat = root.canvas_item_default_texture_repeat
	viewport.snap_2d_transforms_to_pixel = root.snap_2d_transforms_to_pixel
	viewport.snap_2d_vertices_to_pixel = root.snap_2d_vertices_to_pixel
	viewport.physics_object_picking = root.physics_object_picking
	viewport.audio_listener_enable_2d = true
	viewport.size_2d_override_stretch = true
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	viewport.size_2d_override = Vector2i(width, height)
	_shadow.bg_color = Color.BLACK
	_shadow.shadow_color = SHADOW_COLOR
	_shadow.shadow_size = SHADOW_SIZE
	_shadow.shadow_offset = SHADOW_OFFSET
	_layout()


func _process(_delta: float) -> void:
	var changed: bool = _layout()
	var animated: bool = Settings.graphics.animated_border.current_value
	if animated != _animated:
		_animated = animated
		changed = true
	if animated and not _covered:
		var seconds: float = Time.get_ticks_usec() / 1000000.0
		_scroll = (Vector2.DOWN * SCROLL_SPEED * seconds).posmodv(pattern.get_size())
		changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	if _covered:
		return
	
	if not _animated:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		return
	
	draw_rect(Rect2(Vector2.ZERO, size), BASE_COLOR)
	var half: Vector2 = Vector2.ONE * size.length() / (2.0 * PATTERN_SCALE)
	draw_set_transform(size / 2.0, PATTERN_ANGLE, Vector2.ONE * PATTERN_SCALE)
	draw_texture_rect_region(pattern, Rect2(-half, half * 2.0), Rect2(-_scroll, half * 2.0), PATTERN_COLOR)
	draw_set_transform(Vector2.ZERO)
	draw_style_box(_shadow, Rect2(container.position, Vector2(viewport.size) * container.scale))


func _layout() -> bool:
	var pixel_scale: float = get_viewport().get_final_transform().get_scale().x
	var pixels: Vector2 = size * pixel_scale
	var width: float = floorf(minf(pixels.x, pixels.y * ASPECT))
	var fit: Vector2i = Vector2i(int(width), roundi(width / ASPECT)).maxi(1)
	var origin: Vector2 = ((pixels - Vector2(fit)) / 2.0).round() / pixel_scale
	var covered: bool = origin.is_zero_approx() and (Vector2(fit) / pixel_scale).is_equal_approx(size)
	if fit == viewport.size and origin == container.position and covered == _covered:
		return false
	
	_covered = covered
	viewport.size = fit
	container.scale = Vector2.ONE / pixel_scale
	container.size = fit
	container.position = origin
	return true
