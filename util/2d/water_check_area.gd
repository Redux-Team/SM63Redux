class_name WaterCheckArea
extends Area2D

signal water_entered
signal water_exited

var area_stack: Dictionary[Area2D, bool]


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4
	disable_mode = DISABLE_MODE_KEEP_ACTIVE
	set_deferred(&"monitorable", false)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func is_in_water() -> bool:
	return not area_stack.is_empty()


func disable() -> void:
	set_deferred(&"monitoring", false)


func enable() -> void:
	set_deferred(&"monitoring", true)


func _on_area_entered(area: Area2D) -> void:
	if area.has_meta(&"water") and area not in area_stack:
		if area_stack.is_empty():
			water_entered.emit()
		
		area_stack[area] = true


func _on_area_exited(area: Area2D) -> void:
	if area.has_meta(&"water") and area in area_stack:
		_settle.call_deferred()


func _settle() -> void:
	if area_stack.is_empty():
		return
	
	var kept: Dictionary[Area2D, bool] = {}
	for area: Variant in area_stack.keys():
		if is_instance_valid(area) and overlaps_area(area):
			kept.set(area, true)
	
	area_stack = kept
	if area_stack.is_empty():
		water_exited.emit()
