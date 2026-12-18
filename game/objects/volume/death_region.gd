extends Area2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		var level: Level = Level.of(self)
		if level:
			level.fall_out()
	elif body is Entity and not body.is_queued_for_deletion():
		body.queue_free()
