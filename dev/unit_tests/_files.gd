# Folders the project checks skip. Addons follow their own style, and _local folders are git-ignored scratch
# space, so neither is ours to lint.
const IGNORED: PackedStringArray = ["res://addons"]
const LOCAL: String = "_local"


static func find(extensions: PackedStringArray, ignored: PackedStringArray = IGNORED, dir: String = "res://") -> PackedStringArray:
	var found: PackedStringArray = []
	for file: String in DirAccess.get_files_at(dir):
		if extensions.has(file.get_extension()):
			found.append(dir.path_join(file))
	
	for sub: String in DirAccess.get_directories_at(dir):
		var path: String = dir.path_join(sub)
		if not sub.begins_with(".") and sub != LOCAL and not ignored.has(path):
			found.append_array(find(extensions, ignored, path))
	
	return found


static func read(path: String) -> String:
	return FileAccess.get_file_as_string(path)
