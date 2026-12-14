# Godot reads warning levels once at startup, so this test starts a second Godot that treats every warning left
# at the default "warn" level as an error, loads every script there, and reports each warning it hits. Warnings
# that project.godot sets to "ignore" stay ignored.
extends SceneTree

const Files: GDScript = preload("res://dev/unit_tests/_files.gd")
const SELF: String = "res://dev/unit_tests/scripts_have_no_warnings.gd"
const OVERRIDE: String = "res://override.cfg"
const MARKER: String = "; Written by dev/unit_tests/scripts_have_no_warnings.gd while it runs. Safe to delete."
const PREFIX: String = "WARNING\t"
const WARN: int = 1
const ERROR: int = 2


static func run_test() -> void:
	var override: String = ProjectSettings.globalize_path(OVERRIDE)
	if FileAccess.file_exists(OVERRIDE) and not Files.read(OVERRIDE).begins_with(MARKER):
		UnitTester.fail(OVERRIDE, 0, "This test writes its own override.cfg. Move yours aside while it runs.")
		return
	
	var settings: PackedStringArray = [MARKER, "[debug]", ""]
	for property: Dictionary in ProjectSettings.get_property_list():
		var name: String = property.name
		var level: Variant = ProjectSettings.get_setting(name)
		if name.begins_with("debug/gdscript/warnings/") and typeof(level) == TYPE_INT and level == WARN:
			settings.append("%s=%d" % [name.trim_prefix("debug/"), ERROR])
	FileAccess.open(OVERRIDE, FileAccess.WRITE).store_string("\n".join(settings) + "\n")
	
	var output: Array = []
	var project: String = ProjectSettings.globalize_path("res://")
	var arguments: PackedStringArray = ["--headless", "--path", project, "--audio-driver", "Dummy", "-s", SELF]
	OS.execute(OS.get_executable_path(), arguments, output, true)
	DirAccess.remove_absolute(override)
	
	for line: String in "".join(output).split("\n"):
		if line.begins_with(PREFIX):
			var parts: PackedStringArray = line.trim_prefix(PREFIX).split("\t")
			UnitTester.fail(parts[0], parts[1].to_int(), parts[2])


func _initialize() -> void:
	var probe: Probe = Probe.new()
	OS.add_logger(probe)
	for path: String in Files.find(["gd"]):
		load(path)
	OS.remove_logger(probe)
	quit()


class Probe extends Logger:
	const SUFFIX: String = " (Warning treated as error.)"
	
	var _seen: Dictionary[String, bool] = {}
	
	
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		var message: String = rationale if not rationale.is_empty() else code
		if not message.ends_with(SUFFIX):
			return
		
		var entry: String = "%s\t%d\t%s" % [file, line, message.trim_prefix("Parse Error: ").trim_suffix(SUFFIX)]
		if not _seen.has(entry):
			_seen[entry] = true
			print(PREFIX + entry)
