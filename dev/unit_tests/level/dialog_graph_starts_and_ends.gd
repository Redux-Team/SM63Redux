static func run_test() -> void:
	var graph: DialogGraph = DialogGraph.from_text("Hello")
	assert(graph.starts.size() == 1)
	var first: String = graph.starts[0]["id"]
	var hello: Dictionary = graph.messages[0]
	assert(graph.get_start(false) == hello["id"])
	assert(graph.ends_of(first).size() == 1)
	
	var second: Dictionary = graph.add_start()
	assert(graph.ends_of(second["id"]).size() == 1)
	var later: Dictionary = graph.add_message(-1, second["id"])
	assert(graph.messages_of(second["id"]) == [later])
	assert(graph.get_start(false, second["id"]) == later["id"])
	assert(graph.get_start(false, "missing") == hello["id"])
	assert(graph.resolve_next(hello) == "")
	
	var end: Dictionary = graph.ends_of(first)[0]
	assert(end["start"] == first)
	hello["next"] = end["id"]
	assert(graph.is_end(end["id"]))
	assert(graph.resolve_next(hello) == end["id"])
	assert(graph.targets(hello) == [end["id"]])
	
	end["start"] = second["id"]
	var copy: DialogGraph = DialogGraph.from_json(graph.to_json())
	assert(copy.starts.size() == 2)
	assert(copy.get_end(end["id"])["start"] == second["id"])
	assert(copy.messages_of(second["id"]).size() == 1)
	
	graph.remove_end(end["id"])
	assert(graph.is_end(end["id"]))
	var extra: Dictionary = graph.add_end(first)
	graph.remove_end(extra["id"])
	assert(not graph.is_end(extra["id"]))
	
	graph.remove_start(second["id"])
	assert(graph.starts.size() == 1)
	assert(graph.index_of(later["id"]) < 0)
	assert(end["start"] == first)
	graph.remove_start(first)
	assert(graph.starts.size() == 1)
	
	var old: DialogGraph = DialogGraph.from_json('{"messages": [{"id": "a", "text": "Hi"}]}')
	assert(old.messages[0]["start"] == old.starts[0]["id"])
	assert(old.ends.size() == 1)
	assert(DialogGraph.from_json("not json").starts.size() == 1)
