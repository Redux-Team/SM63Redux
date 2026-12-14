const SCENES: PackedStringArray = [
	"res://scenes/title_screen/title_screen.tscn",
	"res://scenes/level_designer/level_designer.tscn",
	"res://scenes/settings_screen/settings_screen.tscn",
]
const FRAMES: int = 10


static func run_test() -> void:
	var tree: SceneTree = Engine.get_main_loop()
	for path: String in SCENES:
		var scene: PackedScene = load(path)
		if not UnitTester.check(scene != null, "%s couldn't be loaded" % path):
			continue
		
		var instance: Node = scene.instantiate()
		tree.root.add_child(instance)
		for i: int in FRAMES:
			await tree.physics_frame
		
		var running: bool = is_instance_valid(instance) and instance.is_inside_tree()
		UnitTester.check(running, "%s left the scene tree within %d frames" % [path.get_file(), FRAMES])
		if is_instance_valid(instance):
			instance.free()
		await tree.process_frame
