class_name LDBackgroundTree


static func contains(ancestor: PackedInt32Array, path: PackedInt32Array) -> bool:
	return path.size() >= ancestor.size() and path.slice(0, ancestor.size()) == ancestor


static func path_of(layers: Array[BackgroundLayer], target: BackgroundLayer) -> PackedInt32Array:
	for i: int in layers.size():
		var layer: BackgroundLayer = layers[i]
		if layer == target:
			return PackedInt32Array([i])
		
		if layer is BackgroundLayerGroup:
			var inner: PackedInt32Array = path_of((layer as BackgroundLayerGroup).layers, target)
			if not inner.is_empty():
				var path: PackedInt32Array = PackedInt32Array([i])
				path.append_array(inner)
				return path
	
	return PackedInt32Array()


static func layer_at(layers: Array[BackgroundLayer], path: PackedInt32Array) -> BackgroundLayer:
	var current: Array[BackgroundLayer] = layers
	var layer: BackgroundLayer = null
	for index: int in path:
		if layer != null:
			if layer is not BackgroundLayerGroup:
				return null
			current = (layer as BackgroundLayerGroup).layers
		if index < 0 or index >= current.size():
			return null
		layer = current[index]
	
	return layer


static func siblings(layers: Array[BackgroundLayer], path: PackedInt32Array) -> Array[BackgroundLayer]:
	if path.size() <= 1:
		return layers
	
	var parent: BackgroundLayerGroup = layer_at(layers, path.slice(0, path.size() - 1)) as BackgroundLayerGroup
	return parent.layers if parent else layers


static func label_of(layer: BackgroundLayer) -> String:
	if not layer.layer_name.is_empty():
		return layer.layer_name
	
	return "Group" if layer is BackgroundLayerGroup else "Layer"
