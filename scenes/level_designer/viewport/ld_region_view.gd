class_name LDRegionView
extends LDComponent

@export var canvas: Node2D
@export var preview_root: Node2D
@export_range(0.0, 1.0) var strength: float = 0.8
@export var fade_duration: float = 0.2

var _tween: Tween
var _drawn: Array = []


func _process(_delta: float) -> void:
	var state: Array = [editor.world.get_canvas_transform(), canvas.get_viewport_rect().size]
	if state != _drawn:
		_drawn = state
		canvas.queue_redraw()


func _setup() -> void:
	canvas.z_as_relative = false
	canvas.z_index = RegionLayer.Z - LevelLayer.Z_STRIDE
	canvas.draw.connect(_on_draw)
	editor.mode_changed.connect(_on_mode_changed)
	_apply(0.0)


func _on_mode_changed() -> void:
	var target: float = strength if editor.mode == LDMode.REGION else 0.0
	preview_root.z_index = RegionLayer.Z if editor.mode == LDMode.REGION else 0
	if _tween and _tween.is_valid():
		_tween.kill()
	
	if not LDUi.animates():
		_apply(target)
		return
	
	_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(_apply, _current(), target, fade_duration)


func _apply(value: float) -> void:
	(canvas.material as ShaderMaterial).set_shader_parameter(&"strength", value)
	canvas.visible = value > 0.0
	set_process(canvas.visible)


func _current() -> float:
	return (canvas.material as ShaderMaterial).get_shader_parameter(&"strength")


func _on_draw() -> void:
	var view: Rect2 = editor.world.get_canvas_transform().affine_inverse() * canvas.get_viewport_rect()
	canvas.draw_rect(view, Color.WHITE)
