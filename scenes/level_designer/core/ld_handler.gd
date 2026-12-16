@abstract class_name LDHandler
extends Node

var editor: LD


func setup(host: LD) -> void:
	editor = host
	var components: Array[LDComponent] = get_components()
	for component: LDComponent in components:
		component.handler = self
	
	_setup()
	for component: LDComponent in components:
		component._setup()


func get_components() -> Array[LDComponent]:
	var components: Array[LDComponent] = []
	for child: Node in get_children():
		if child is LDComponent:
			components.append(child)
	
	return components


func _setup() -> void:
	pass
