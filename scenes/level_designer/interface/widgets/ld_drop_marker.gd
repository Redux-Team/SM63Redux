class_name LDDropMarker
extends ColorRect

const THICKNESS: float = 2.0
const FILL_ALPHA: float = 0.35


func _init() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(_delta: float) -> void:
	if visible and not get_viewport().gui_is_dragging():
		visible = false


func show_line(rect: Rect2, below: bool) -> void:
	_show(
			Vector2(rect.position.x, (rect.end.y if below else rect.position.y) - THICKNESS / 2.0),
			Vector2(rect.size.x, THICKNESS), LDStyle.ACCENT
	)


func show_box(rect: Rect2) -> void:
	_show(rect.position, rect.size, Color(LDStyle.ACCENT, FILL_ALPHA))


func _show(at: Vector2, extent: Vector2, tint: Color) -> void:
	global_position = at
	size = extent
	color = tint
	visible = true
