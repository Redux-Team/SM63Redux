const Files: GDScript = preload("res://dev/unit_tests/_files.gd")
const MOVED: String = "Something it uses was probably moved, renamed or deleted."
const SKIPPED: PackedStringArray = [
	"res://assets/textures/level_designer/tool_widgets",
]


static func run_test() -> void:
	for path: String in Files.find(["tres", "gdshader"]):
		if SKIPPED.has(path.get_base_dir()):
			continue
		
		if load(path) == null:
			UnitTester.fail(path, 0, "This resource doesn't load. " + MOVED)
	
	for path: String in Files.find(["tscn"]):
		var scene: PackedScene = load(path)
		if scene == null:
			UnitTester.fail(path, 0, "This scene doesn't load. " + MOVED)
			continue
		
		var instance: Node = scene.instantiate()
		if instance == null:
			UnitTester.fail(path, 0, "This scene loads but can't be instantiated")
			continue
		
		instance.free()
