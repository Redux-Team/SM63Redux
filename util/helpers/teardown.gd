class_name Teardown

const FRAME_BUDGET_USEC: int = 8000
const UNIT_SIZE: int = 32


static func free_nodes(nodes: Array, tree: SceneTree) -> void:
	var start: int = Time.get_ticks_usec()
	for i: int in nodes.size():
		if is_instance_valid(nodes.get(i)):
			(nodes.get(i) as Node).free()
		if Time.get_ticks_usec() - start > FRAME_BUDGET_USEC:
			await tree.process_frame
			start = Time.get_ticks_usec()


static func free_descendants(root: Node) -> void:
	var nodes: Array[Node] = []
	_collect_units(root, nodes)
	await free_nodes(nodes, root.get_tree())


static func _collect_units(node: Node, into: Array[Node]) -> void:
	var children: Array[Node] = node.get_children()
	children.reverse()
	for child: Node in children:
		if _count_until(child, UNIT_SIZE) > UNIT_SIZE:
			_collect_units(child, into)
		into.append(child)


static func _count_until(node: Node, limit: int) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		count += 1 + _count_until(child, limit - count - 1)
		if count > limit:
			break
	
	return count
