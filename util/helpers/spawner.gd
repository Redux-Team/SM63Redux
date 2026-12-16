class_name Spawner


static func spawn_near(source: Node2D, node: Node, offset: Vector2 = Vector2.ZERO, behind: bool = false) -> void:
	var anchor: Node = source
	while anchor and not anchor is GameObject:
		anchor = anchor.get_parent()
	
	var parent: Node2D = (anchor.get_parent() if anchor else source.get_parent()) as Node2D
	if parent == null or not parent.is_inside_tree():
		node.free()
		return
	
	if node is Node2D:
		(node as Node2D).transform = (
				parent.get_global_transform().affine_inverse()
				* source.get_global_transform().translated(offset)
		)
	var at: int = (anchor if anchor else source).get_index()
	var level: Level = Level.of(parent)
	if level and node is Entity:
		node.tree_entered.connect(level.track_spawned.bind(node), CONNECT_ONE_SHOT)
	parent.add_child.call_deferred(node)
	parent.move_child.call_deferred(node, at if behind else at + 1)
