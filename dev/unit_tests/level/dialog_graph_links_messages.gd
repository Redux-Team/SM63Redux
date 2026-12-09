static func run_test() -> void:
	assert(DialogGraph.split_pages("One\n\n  \nTwo\nstill two\n\n") == PackedStringArray([
		"One",
		"Two\nstill two",
	]))
	assert(DialogGraph.from_text("").messages.is_empty())
	assert(DialogGraph.from_text("Hi\n\nBye").messages.size() == 1)
	
	var graph: DialogGraph = DialogGraph.new()
	var first: Dictionary = graph.add_message()
	var second: Dictionary = graph.add_message()
	var third: Dictionary = graph.add_message()
	first["text"] = "Hello"
	assert(not graph.is_empty())
	assert(graph.resolve_next(first) == second["id"])
	assert(graph.resolve_next(third) == "")
	first["next"] = third["id"]
	assert(graph.resolve_next(first) == third["id"])
	
	second["then"] = DialogGraph.Then.CHOICES
	second["choices"] = [{ "text": "Yes", "next": third["id"] }]
	graph.again = third["id"]
	assert(graph.get_start(false) == first["id"])
	assert(graph.get_start(true) == third["id"])
	
	var copy: DialogGraph = DialogGraph.from_json(graph.to_json())
	assert(copy.messages.size() == 3)
	assert(copy.get_message(second["id"])["choices"][0]["next"] == third["id"])
	assert(copy.again == third["id"])
	
	graph.remove_message(third["id"])
	assert(graph.messages.size() == 2)
	assert(first["next"] == DialogGraph.NEXT_IN_LIST)
	assert(second["choices"][0]["next"] == "")
	assert(graph.again == "")
	
	graph.move_message(second["id"], -1)
	assert(graph.index_of(second["id"]) == 0)
	assert(graph.get_start(false) == second["id"])
	
	var inserted: Dictionary = graph.add_message(0)
	assert(graph.index_of(inserted["id"]) == 1)
	assert(DialogGraph.from_json("not json").messages.is_empty())
