class_name RegionLayer
extends LevelLayer

const Z: int = RenderingServer.CANVAS_ITEM_Z_MAX - 64


static func build_regions(objects: Array[ObjectData], context: GameObject.Context) -> RegionLayer:
	var layer: RegionLayer = RegionLayer.new()
	for object_data: ObjectData in objects:
		var object: GameObject = ObjectRegistry.spawn(object_data, context)
		if object:
			layer.add_object(object)
	
	return layer


func _init() -> void:
	super()
	uuid = &"regions"
	name = "Regions"
	z_index = Z


func capture_regions() -> Array[ObjectData]:
	var objects: Array[ObjectData] = []
	for object: GameObject in get_objects():
		objects.append(object.to_data())
	
	return objects
