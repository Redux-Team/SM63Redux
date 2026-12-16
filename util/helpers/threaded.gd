class_name Threaded


static func run(work: Callable, tree: SceneTree) -> void:
	if not OS.has_feature("threads"):
		work.call()
		return
	
	var thread: Thread = Thread.new()
	thread.start(work)
	while thread.is_alive():
		await tree.process_frame
	thread.wait_to_finish()


static func defer(work: Callable, then: Callable, tree: SceneTree) -> bool:
	return Singleton.defer_threaded(Threaded._skip, Threaded._run_then.bind(work, then, tree))


static func _run_then(work: Callable, then: Callable, tree: SceneTree) -> void:
	await run(work, tree)
	if then.is_valid():
		await then.call()


static func _skip() -> void:
	pass
