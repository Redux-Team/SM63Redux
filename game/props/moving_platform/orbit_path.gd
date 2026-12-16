@tool
class_name OrbitPath
extends Node2D

@export var radius: float = 64.0:
	set(value):
		radius = value
		queue_redraw()
@export var dash_count: int = 24
@export_range(0.0, 1.0) var dash_fraction: float = 0.5
@export var color: Color = Color(1.0, 1.0, 1.0, 0.4)
@export var width: float = 1.0
@export var points_per_dash: int = 8


func _draw() -> void:
	if dash_count <= 0 or points_per_dash < 2:
		return
	
	var step: float = TAU / dash_count
	var span: float = step * dash_fraction
	var segments: int = points_per_dash - 1
	var points: PackedVector2Array = PackedVector2Array()
	for dash: int in dash_count:
		var start: float = step * dash
		var from: Vector2 = Vector2.from_angle(start) * radius
		for i: int in segments:
			var to: Vector2 = Vector2.from_angle(start + span * (i + 1) / segments) * radius
			points.append(from)
			points.append(to)
			from = to
	draw_multiline(points, color, width)
