static func run_test() -> void:
	ObjectRegistry.scan()
	var entries: Array[ObjectRegistry.Entry] = ObjectRegistry.get_entries()
	UnitTester.check(entries.size() > 10, "Only %d objects got registered, so the scan is broken" % entries.size())
	
	var ids: Dictionary[StringName, bool] = {}
	for entry: ObjectRegistry.Entry in entries:
		if not UnitTester.check(not entry.id.is_empty(), "The object in %s has no id" % entry.path):
			continue
		
		UnitTester.check(not ids.has(entry.id), "Two objects share the id \"%s\"" % entry.id)
		ids[entry.id] = true
		if entry.browsable:
			UnitTester.check(entry.get_icon() != null, "\"%s\" is in the level designer but has no icon" % entry.id)
		
		for context: GameObject.Context in [GameObject.Context.EDITOR, GameObject.Context.GAME]:
			var where: String = String(GameObject.Context.find_key(context)).to_lower()
			var object: GameObject = ObjectRegistry.spawn(ObjectData.create(entry.id), context)
			if not UnitTester.check(object != null, "\"%s\" doesn't spawn in the %s" % [entry.id, where]):
				continue
			
			var saved: StringName = object.to_data().id
			UnitTester.check(saved == entry.id, "\"%s\" saves itself as \"%s\" in the %s" % [entry.id, saved, where])
			object.free()
