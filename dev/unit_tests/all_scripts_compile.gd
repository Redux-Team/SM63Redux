const Files: GDScript = preload("res://dev/unit_tests/_files.gd")


static func run_test() -> void:
	var paths: PackedStringArray = Files.find(["gd"])
	UnitTester.check(paths.size() > 100, "Only found %d scripts, so the search is probably broken" % paths.size())
	
	for path: String in paths:
		var script: GDScript = load(path)
		if script == null:
			UnitTester.fail(path, 0, "This script couldn't be loaded. Open it in Godot to see why.")
		elif not script.can_instantiate() and not script.is_abstract():
			UnitTester.fail(path, 0, "This script doesn't compile. Open it in Godot to see the errors.")
