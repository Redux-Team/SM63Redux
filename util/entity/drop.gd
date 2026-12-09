class_name Drop
extends Marker2D

@export var scene: PackedScene
@export var count: int = 1
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var spread: float = 0.0
@export_custom(PROPERTY_HINT_NONE, "suffix:px") var vertical_spread: float = 0.0
@export var reward: bool = false
@export var behind: bool = false

var overrides: Dictionary[StringName, Variant] = {}


static func release_all(root: Node, rewards: bool = true) -> void:
	for child: Node in root.get_children():
		var drop: Drop = child as Drop
		if drop:
			drop.release(rewards)


func release(rewards: bool = true) -> void:
	if scene == null or (reward and not rewards):
		return
	
	for i: int in count:
		var offset: Vector2 = (
				Vector2(
						randf_range(-spread, spread),
						randf_range(-vertical_spread, vertical_spread),
				)
				if count > 1
				else Vector2.ZERO
		)
		var node: Node = scene.instantiate()
		for key: StringName in overrides:
			if key in node:
				node.set(key, overrides[key])
		if spread > 0.0 and &"spawn_direction" in node:
			node.set(&"spawn_direction", offset.x / spread)
		Spawner.spawn_near(self, node, offset, behind)
