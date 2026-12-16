@tool
class_name DebugSpawn
extends GameObject

@export var marker: CanvasItem
@export var mario: CanvasItem


func set_active(active: bool) -> void:
	if marker:
		marker.visible = not active
	if mario:
		mario.visible = active
