const Files: GDScript = preload("res://dev/unit_tests/_files.gd")
const UID_SOURCES: PackedStringArray = ["gd", "gdshader"]
const TEXT_FILES: PackedStringArray = [
	"gd",
	"gdshader",
	"tscn",
	"tres",
	"godot",
	"tgdss",
]


static func run_test() -> void:
	for path: String in Files.find(UID_SOURCES):
		if not FileAccess.file_exists(path + ".uid"):
			UnitTester.fail(path, 0, "%s.uid is missing. Open the project in Godot to generate it." % path.get_file())
		elif ResourceLoader.get_resource_uid(path) == ResourceUID.INVALID_ID:
			UnitTester.fail(path, 0, "Godot didn't register the uid in %s.uid. Reimport the project." % path.get_file())
	
	for path: String in Files.find(["uid"]):
		if not FileAccess.file_exists(path.trim_suffix(".uid")):
			UnitTester.fail(path, 0, "%s doesn't exist anymore, so delete its .uid" % path.get_basename().get_file())
	
	for path: String in Files.find(TEXT_FILES):
		if path != ("res://dev/unit_tests/" + "uids_and_paths_are_valid.gd") and "res://_local/" in Files.read(path):
			UnitTester.fail(path, 0, "This file points into res://_local/, which only exists on your machine")
	
	var uids: Dictionary[int, String] = {}
	for path: String in Files.find(UID_SOURCES + PackedStringArray(["tscn", "tres"])):
		var uid: int = ResourceLoader.get_resource_uid(path)
		if uid != ResourceUID.INVALID_ID and uids.has(uid):
			var message: String = "This has the same uid (%s) as %s. Delete one's .uid or header uid, then reimport."
			UnitTester.fail(path, 0, message % [ResourceUID.id_to_text(uid), uids[uid]])
		uids[uid] = path
