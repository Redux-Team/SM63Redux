class_name SpriteOutline
extends Node

@export var root: Node
@export var material: Material
@export var follow_key: StringName = &""
@export var shown: bool = false:
	set(s):
		shown = s
		_sync()

var _mirrors: Array[SpriteMirror] = []


func _ready() -> void:
	var object: GameObject = GameObject.of(self) if not follow_key.is_empty() else null
	if object:
		object.value_changed.connect(_on_object_value_changed)
		shown = object.get_value(follow_key) == true
	_sync()


func _sync() -> void:
	if not is_node_ready() or shown != _mirrors.is_empty():
		return
	
	if not shown:
		for mirror: SpriteMirror in _mirrors:
			if is_instance_valid(mirror):
				mirror.queue_free()
		_mirrors.clear()
		return
	
	var sprites: Array[Node] = root.find_children("*", "Sprite2D", true, false)
	if root is Sprite2D:
		sprites.append(root)
	for sprite: Node in sprites:
		if sprite is SpriteMirror:
			continue
		
		var mirror: SpriteMirror = SpriteMirror.new()
		mirror.target = sprite as Sprite2D
		mirror.material = material
		sprite.add_child(mirror)
		_mirrors.append(mirror)


func _on_object_value_changed(key: StringName, value: Variant) -> void:
	if key == follow_key:
		shown = value == true
