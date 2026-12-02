class_name UIConfirm
extends CanvasLayer

const SCENE: String = "res://util/ui/confirm/ui_confirm.tscn"
const OPEN_DURATION: float = 0.18
const CLOSE_DURATION: float = 0.1
const START_SCALE: float = 0.9
const MESSAGE_WIDTH: float = 220.0

@export var root: Control
@export var backdrop: Control
@export var frame: Control
@export var title_label: Label
@export var message_label: Label
@export var cancel_button: Button
@export var confirm_button: Button

var _on_confirm: Callable
var _ui_scale: float = 1.0
var _tween: Tween
var _closing: bool = false


static func ask(
		source: Node,
		title: String,
		message: String,
		confirm_text: String,
		on_confirm: Callable,
) -> UIConfirm:
	var dialog: UIConfirm = (load(SCENE) as PackedScene).instantiate() as UIConfirm
	var control: Control = source as Control
	if control:
		var canvas_scale: Vector2 = control.get_global_transform_with_canvas().get_scale()
		dialog._ui_scale = clampf(absf(canvas_scale.y), 0.5, 3.0)
	source.get_tree().root.add_child(dialog)
	dialog.title_label.text = title
	dialog.message_label.text = message
	dialog.confirm_button.text = confirm_text
	dialog._on_confirm = on_confirm
	dialog._present()
	return dialog


func _ready() -> void:
	cancel_button.pressed.connect(close)
	confirm_button.pressed.connect(_confirm)
	backdrop.gui_input.connect(_on_backdrop_input)
	root.resized.connect(_layout)
	frame.minimum_size_changed.connect(_layout)
	message_label.custom_minimum_size.x = MESSAGE_WIDTH


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_accept"):
		_confirm()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func close() -> void:
	if _closing:
		return
	
	_closing = true
	SFX.play(SFX.LD_CLOSE)
	_animate(_ui_scale * START_SCALE, 0.0, CLOSE_DURATION).finished.connect(queue_free)


func _confirm() -> void:
	if _closing:
		return
	
	var callback: Callable = _on_confirm
	SFX.play(SFX.LD_CONFIRM)
	close()
	if callback.is_valid():
		callback.call()


func _present() -> void:
	SFX.play(SFX.LD_OPEN)
	_layout()
	frame.modulate = Color.TRANSPARENT
	backdrop.modulate = Color.TRANSPARENT
	frame.scale = Vector2.ONE * _ui_scale * START_SCALE
	_animate(_ui_scale, 1.0, OPEN_DURATION)


func _layout() -> void:
	frame.reset_size()
	frame.pivot_offset = frame.size / 2.0
	frame.position = ((root.size - frame.size) / 2.0).round()


func _animate(target_scale: float, target_alpha: float, duration: float) -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	
	var length: float = duration if Settings.ui.animations.current_value else 0.0
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(frame, ^"scale", Vector2.ONE * target_scale, length)
	_tween.tween_property(frame, ^"modulate", Color(Color.WHITE, target_alpha), length).set_trans(
			Tween.TRANS_CUBIC
	)
	_tween.tween_property(
			backdrop,
			^"modulate",
			Color(Color.WHITE, target_alpha),
			length,
	).set_trans(Tween.TRANS_CUBIC)
	return _tween


func _on_backdrop_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press and press.pressed:
		close()
