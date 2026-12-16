@abstract class_name EntityComponent
extends Node

@export var enabled: bool = true:
	set(value):
		enabled = value
		_on_enabled_changed()
@export var entity: Entity


func _on_enabled_changed() -> void:
	pass
