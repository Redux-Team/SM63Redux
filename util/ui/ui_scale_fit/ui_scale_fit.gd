class_name UIScaleFit
extends Node

var _layer: CanvasLayer
var _content: Control


static func attach(layer: CanvasLayer, content: Control) -> void:
	var fit: UIScaleFit = UIScaleFit.new()
	fit._layer = layer
	fit._content = content
	layer.add_child(fit)


func _ready() -> void:
	if get_viewport() == get_tree().root:
		return
	
	_content.set_anchors_preset(Control.PRESET_TOP_LEFT)
	Settings.ui.scale_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var factor: float = Settings.ui.factor()
	_layer.scale = Vector2.ONE * factor
	_content.position = Vector2.ZERO
	_content.size = get_viewport().get_visible_rect().size / factor
