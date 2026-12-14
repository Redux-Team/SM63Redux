# Everything CI and the pre-commit hook do once Godot is installed. Run it with
#   godot --headless --path . -s res://dev/ci.gd -- <command> [arguments]
#
#   test [--filter a,b] [--verbose] [--report file]  Runs the unit tests. --report saves the results for "report"
#                                                    instead of listing the problems at the end.
#   report <file>                                    Lists every problem a test run saved, and fails if there are any.
#   preflight                                        Checks the engine version and that every script has a .uid.
#                                                    Runs before the first import, so it can't use class_name globals.
#   log <file>                                       Fails on errors in a Godot log, except ones from addons.
#   stamp [label]                                    Writes the project version into the export presets.
#   tag <tag>                                        Checks that a release tag matches the project version.
#   hook                                             Runs the style checks for the pre-commit hook.
extends SceneTree

const Tester: GDScript = preload("res://dev/unit_tests/_unit_tester.gd")
const Files: GDScript = preload("res://dev/unit_tests/_files.gd")
const PRESETS: String = "res://export_presets.cfg"
const STYLE_TESTS: String = "code_follows_styleguide,names_follow_conventions,files_use_snake_case"
const UID_SOURCES: PackedStringArray = ["gd", "gdshader"]
const HARMLESS_ERRORS: PackedStringArray = ["still in use at exit", "leaked at exit"]
const VERSION_KEYS: PackedStringArray = [
	"application/file_version",
	"application/product_version",
	"application/version",
]
const SHORT_VERSION_KEY: String = "application/short_version"

var _args: PackedStringArray = OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var command: String = _get_arg(0)
	match command:
		"test":
			await _test()
		"report":
			_finish("Unit tests", _read_report(_get_arg(1)))
		"preflight":
			_finish("Preflight", _preflight())
		"log":
			_finish("Godot log", _check_log(_get_arg(1)))
		"stamp":
			_finish("Version stamp", _stamp(_get_arg(1)))
		"tag":
			_finish("Release tag", _check_tag(_get_arg(1)))
		"hook":
			await _hook()
		_:
			printerr("Unknown command \"%s\". The commands are listed at the top of dev/ci.gd." % command)
			quit(1)


func _test() -> void:
	var results: Array[Tester.Result] = await Tester.run_all(_args.has("--verbose"), _get_option("--filter"))
	var report: String = _get_option("--report")
	if report.is_empty():
		Tester.print_problems(Tester.get_failures(results))
	else:
		_write_report(report, results)
	quit(1 if results.is_empty() or Tester.count_failed(results) > 0 else 0)


func _hook() -> void:
	var scripts: PackedStringArray = _git(["diff", "--cached", "--name-only", "--", "*.gd", "*.gdshader"])
	var added: PackedStringArray = _git(["diff", "--cached", "--name-only", "--diff-filter=AR"])
	if scripts.is_empty() and added.is_empty():
		quit(0)
		return
	
	var failures: Array[Tester.Failure] = Tester.get_failures(await Tester.run_all(false, STYLE_TESTS))
	Tester.print_problems(failures)
	if not failures.is_empty():
		printerr("\nThe style checks blocked this commit. Fix the problems above, or skip the checks with --no-verify.")
	quit(1 if not failures.is_empty() else 0)


func _preflight() -> Array[Tester.Failure]:
	var failures: Array[Tester.Failure] = []
	var engine: Dictionary = Engine.get_version_info()
	var features: PackedStringArray = ProjectSettings.get_setting("application/config/features")
	if not features.has("%d.%d" % [engine.major, engine.minor]):
		var message: String = "The project targets Godot %s, but CI installed %s. Update the version in %s to match."
		failures.append(_problem("project.godot", message % [features[0], engine.string, "the setup-godot action"]))
	
	for path: String in Files.find(UID_SOURCES, PackedStringArray()):
		if not FileAccess.file_exists(path + ".uid"):
			var message: String = "%s.uid isn't committed. Open the project in Godot to generate it, then commit it."
			failures.append(_problem(path, message % path.get_file()))
	return failures


func _check_log(path: String) -> Array[Tester.Failure]:
	var failures: Array[Tester.Failure] = []
	var location: RegEx = RegEx.create_from_string("\\((res://[^:)]+):(\\d+)\\)")
	var error: Tester.Failure = null
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		var stripped: String = line.strip_edges()
		var found: RegExMatch = location.search(stripped)
		if line.begins_with("ERROR: ") or line.begins_with("SCRIPT ERROR: "):
			_keep_error(error, failures)
			error = _problem("", line.trim_prefix("SCRIPT ").trim_prefix("ERROR: "))
		elif error and line.begins_with(" ") and found and error.file.is_empty():
			if stripped.begins_with("at:") or stripped.begins_with("[0]"):
				error.file = found.get_string(1)
				error.line = found.get_string(2).to_int()
		elif error and not line.begins_with(" "):
			_keep_error(error, failures)
			error = null
	_keep_error(error, failures)
	return failures


func _keep_error(error: Tester.Failure, failures: Array[Tester.Failure]) -> void:
	if error == null or error.file.begins_with("res://addons/"):
		return
	if Array(HARMLESS_ERRORS).any(func(harmless: String) -> bool: return harmless in error.message):
		return
	failures.append(error)


func _stamp(label: String) -> Array[Tester.Failure]:
	var version: String = ProjectSettings.get_setting("application/config/version")
	var numbers: RegExMatch = RegEx.create_from_string("^(\\d+)(?:\\.(\\d+))?(?:\\.(\\d+))?").search(version)
	if numbers == null:
		return [_problem("project.godot", "The version \"%s\" has to start with a number like 1.2.3" % version)]
	
	var parts: Array = [1, 2, 3].map(func(group: int) -> int: return numbers.get_string(group).to_int())
	var numeric: String = "%d.%d.%d" % parts
	var presets: ConfigFile = ConfigFile.new()
	if presets.load(PRESETS) != OK:
		return [_problem(PRESETS, "Couldn't read the export presets")]
	
	for section: String in presets.get_sections():
		for key: String in VERSION_KEYS:
			if presets.has_section_key(section, key):
				presets.set_value(section, key, numeric + ".0")
		if presets.has_section_key(section, SHORT_VERSION_KEY):
			presets.set_value(section, SHORT_VERSION_KEY, numeric)
	presets.save(PRESETS)
	
	if label.is_empty():
		label = "".join(_git(["rev-parse", "--short", "HEAD"]))
	_append_env("GITHUB_ENV", "VERSION=%s\nLABEL=%s\n" % [version, label])
	print("Stamped the export presets with %s (%s)" % [numeric, label])
	return []


func _check_tag(tag: String) -> Array[Tester.Failure]:
	var version: String = ProjectSettings.get_setting("application/config/version")
	if tag == "v" + version:
		return []
	
	var message: String = "The tag %s doesn't match the project version %s. Bump the version or tag v%s instead."
	return [_problem("project.godot", message % [tag, version, version])]


func _write_report(path: String, results: Array[Tester.Result]) -> void:
	var tests: Array[Dictionary] = []
	for result: Tester.Result in results:
		var failures: Array[Dictionary] = []
		for failure: Tester.Failure in result.failures:
			failures.append({ "file": failure.file, "line": failure.line, "message": failure.message })
		var skipped: String = result.skip_reason
		tests.append({ "name": result.name, "seconds": result.seconds, "skipped": skipped, "failures": failures })
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(tests, "\t"))


func _read_report(path: String) -> Array[Tester.Failure]:
	var tests: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not tests is Array or tests.is_empty():
		return [_problem("", "The unit tests didn't save any results, so they probably crashed. Check the step above.")]
	
	var failures: Array[Tester.Failure] = []
	var rows: PackedStringArray = ["| | Test | Time |", "| :-: | --- | --: |"]
	for test: Dictionary in tests:
		var icon: String = ":white_check_mark:"
		if not test.failures.is_empty():
			icon = ":x:"
		elif not test.skipped.is_empty():
			icon = ":heavy_minus_sign:"
		rows.append("| %s | `%s` | %.2fs |" % [icon, test.name, test.seconds])
		for failure: Dictionary in test.failures:
			failures.append(Tester.Failure.new(failure.file, int(failure.line), failure.message, test.name))
	
	var passed: String = "%d of %d tests passed" % [tests.size() - _count_failed(tests), tests.size()]
	print_rich("[color=%s]%s[/color]" % ["green" if failures.is_empty() else "red", passed])
	_append_env("GITHUB_STEP_SUMMARY", "## Unit tests\n\n%s\n\n%s\n\n" % [passed, "\n".join(rows)])
	return failures


func _count_failed(tests: Array) -> int:
	return tests.filter(func(test: Dictionary) -> bool: return not test.failures.is_empty()).size()


func _finish(heading: String, failures: Array[Tester.Failure]) -> void:
	Tester.print_problems(failures, heading)
	if OS.get_environment("GITHUB_ACTIONS") == "true" and not failures.is_empty():
		var summary: PackedStringArray = ["### %s found %d problem(s)" % [heading, failures.size()], ""]
		for failure: Tester.Failure in failures:
			var title: String = failure.test if not failure.test.is_empty() else heading
			var place: String = ""
			if not failure.file.is_empty():
				place = "file=%s,line=%d," % [failure.file.trim_prefix("res://"), maxi(failure.line, 1)]
			print("::error %stitle=%s::%s" % [place, title, failure.message.replace("\n", "%0A")])
			summary.append("- %s" % failure)
		_append_env("GITHUB_STEP_SUMMARY", "\n".join(summary) + "\n")
	quit(1 if not failures.is_empty() else 0)


func _problem(file: String, message: String) -> Tester.Failure:
	return Tester.Failure.new(file if file.is_empty() or file.begins_with("res://") else "res://" + file, 0, message)


func _git(arguments: PackedStringArray) -> PackedStringArray:
	var output: Array = []
	OS.execute("git", arguments, output)
	return "".join(output).strip_edges().split("\n", false)


func _append_env(variable: String, text: String) -> void:
	var path: String = OS.get_environment(variable)
	if path.is_empty():
		return
	
	var mode: FileAccess.ModeFlags = FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE
	var file: FileAccess = FileAccess.open(path, mode)
	if file:
		file.seek_end()
		file.store_string(text)


func _get_arg(index: int) -> String:
	return _args[index] if index < _args.size() else ""


func _get_option(option: String) -> String:
	var at: int = _args.find(option)
	return _get_arg(at + 1) if at >= 0 else ""
