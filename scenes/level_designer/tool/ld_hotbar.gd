class_name LDHotbar
extends LDComponent

const STATE_KEY: String = "hotbar_rows"
const ROW_KEY: String = "hotbar_row"
const LEGACY_IDS_KEY: String = "hotbar"
const LEGACY_VALUES_KEY: String = "hotbar_values"
const ROW_COUNT: int = 8
const SLOT_CLASS: String = "Hotbar"
const ROW_CLASS: String = "HotbarRow"
const ACTIVE_ROW_CLASS: String = "HotbarRowActive"
const SHELF_SLOT_SIZE: Vector2 = Vector2(30.0, 30.0)
const SHELF_DURATION: float = 0.18
const EXPANDED_CLASS: String = "BarExpanded"
const TUCK_MARGIN: float = 12.0
const ICON_INSET: float = 3.0
const SHADED_ICON: StringName = &"ShadedIcon"

@export var slots: Array[LDHotbarSlot]
@export var placement_panel: LDPlacementPanel
@export var pin_icon: Texture2D
@export var expand_button: BaseButton
@export var bar: Control
@export var tool_rail: Control
@export var shelf: Control
@export var shelf_rows: VBoxContainer

var _rows: Array[Array] = []
var _row: int = 0
var _clock: int = 0
var _shelf_open: bool = false
var _shelf_tween: Tween
var _shelf_lines: Array[Control] = []
var _rail_tween: Tween
var _rail_home: Vector2
var _rail_tucked: bool = false
var _shelf_slots: Array[Array] = []


func _input(event: InputEvent) -> void:
	if not _shelf_open:
		return
	
	if event.is_action_pressed(&"ui_cancel"):
		close_shelf()
		get_viewport().set_input_as_handled()
		return
	
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press and press.pressed and not bar.get_global_rect().has_point(press.position):
		close_shelf()


func _unhandled_input(event: InputEvent) -> void:
	if not editor.accepts_shortcuts():
		return
	
	if event.is_action_pressed(&"ld_hotbar_next") or event.is_action_pressed(&"ld_hotbar_previous"):
		cycle(1 if event.is_action(&"ld_hotbar_next") else -1)
		get_viewport().set_input_as_handled()
		return
	
	for i: int in slots.size():
		if event.is_action_pressed(StringName("ld_hotbar_%d" % (i + 1))):
			var key: InputEventKey = event as InputEventKey
			if key and key.shift_pressed:
				assign(i, editor.tool_handler.armed)
			else:
				activate(i)
			get_viewport().set_input_as_handled()
			return


func _setup() -> void:
	for i: int in slots.size():
		var slot: LDHotbarSlot = slots[i]
		slot.index = i
		slot.pin_icon = pin_icon
		slot.tapped.connect(func(tapped: LDHotbarSlot) -> void: activate(tapped.index))
		slot.held.connect(func(held: LDHotbarSlot) -> void: toggle_pin(held.index))
		slot.secondary_tapped.connect(func(tapped: LDHotbarSlot) -> void: edit_slot(tapped.index))
		slot.secondary_held.connect(func(held: LDHotbarSlot) -> void: clear_slot(held.index))
		slot.gui_input.connect(_on_slot_input.bind(i))
	
	expand_button.pressed.connect(toggle_shelf)
	shelf.visible = false
	_build_shelf()
	editor.level_handler.level_opened.connect(_load)
	editor.tool_handler.armed_changed.connect(_on_armed_changed)
	editor.interface_handler.panel_changed.connect(close_shelf.unbind(1))
	_load()


func activate(index: int) -> void:
	var slot: Dictionary = _slot(index)
	var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(slot["id"])
	if entry == null:
		editor.object_handler.browser.open()
		return
	
	editor.tool_handler.arm(entry, slot["values"])


func assign(index: int, entry: ObjectRegistry.Entry) -> void:
	if entry == null:
		return
	
	for slot: Dictionary in _rows[_row]:
		if slot["id"] == String(entry.id) and not slot["pinned"]:
			_empty(slot)
	
	var target: Dictionary = _slot(index)
	if target["id"] != String(entry.id):
		target["values"] = {}
	target["id"] = String(entry.id)
	target["pinned"] = true
	_clock += 1
	target["used"] = _clock
	_save()


func toggle_pin(index: int) -> void:
	var slot: Dictionary = _slot(index)
	if String(slot["id"]).is_empty():
		return
	
	slot["pinned"] = not slot["pinned"]
	SFX.play(SFX.LD_SELECT if slot["pinned"] else SFX.LD_BACK)
	_save()


func clear_slot(index: int) -> void:
	var slot: Dictionary = _slot(index)
	if String(slot["id"]).is_empty():
		return
	
	SFX.play(SFX.LD_BACK)
	_empty(slot)
	_save()


func cycle(direction: int) -> void:
	var filled: Array[int] = []
	var ids: PackedStringArray = PackedStringArray()
	for i: int in slots.size():
		ids.append(_slot(i)["id"])
		if ObjectRegistry.get_entry(_slot(i)["id"]):
			filled.append(i)
	
	if filled.is_empty():
		return
	
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	var current: int = filled.find(ids.find(String(armed.id)) if armed else -1)
	var next: int = posmod(current + direction, filled.size()) if current >= 0 else 0
	activate(filled[next])


func edit_slot(index: int) -> void:
	var slot: Dictionary = _slot(index)
	var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(slot["id"])
	if entry == null:
		return
	
	placement_panel.edit(entry, slot["values"], _save)


func set_row(row: int) -> void:
	_row = clampi(row, 0, ROW_COUNT - 1)
	_save()


func toggle_shelf() -> void:
	if _shelf_open:
		close_shelf()
	else:
		open_shelf()


func open_shelf() -> void:
	if _shelf_open:
		return
	
	_shelf_open = true
	_refresh_shelf()
	shelf_rows.reset_size()
	shelf.custom_minimum_size.x = shelf_rows.size.x
	shelf.visible = true
	GDSS.add_class(bar, EXPANDED_CLASS)
	_animate_shelf(shelf_rows.size.y)
	_tuck_rail(true)
	LD.set_active(expand_button, true)


func close_shelf() -> void:
	if not _shelf_open:
		return
	
	_shelf_open = false
	GDSS.remove_class(bar, EXPANDED_CLASS)
	_tuck_rail(false)
	LD.set_active(expand_button, false)
	_animate_shelf(0.0).finished.connect(
			func() -> void:
				if not _shelf_open:
					shelf.visible = false
	)


func _slot(index: int) -> Dictionary:
	return _rows[_row][index]


func _empty(slot: Dictionary) -> void:
	slot["id"] = ""
	slot["values"] = {}
	slot["pinned"] = false
	slot["used"] = 0


func _remember(entry: ObjectRegistry.Entry) -> void:
	if not entry.browsable:
		return
	
	_clock += 1
	var row: Array = _rows[_row]
	for slot: Dictionary in row:
		if slot["id"] == String(entry.id):
			slot["used"] = _clock
			return
	
	var target: Dictionary = {}
	for slot: Dictionary in row:
		if not slot["pinned"] and String(slot["id"]).is_empty():
			target = slot
			break
	
	if target.is_empty():
		for slot: Dictionary in row:
			if not slot["pinned"] and (target.is_empty() or slot["used"] < target["used"]):
				target = slot
	
	if target.is_empty():
		return
	
	target["id"] = String(entry.id)
	target["values"] = {}
	target["used"] = _clock


func _build_shelf() -> void:
	for row: int in ROW_COUNT:
		var line: PanelContainer = PanelContainer.new()
		var box: HBoxContainer = HBoxContainer.new()
		box.add_theme_constant_override(&"separation", 4)
		var number: Label = Label.new()
		number.text = str(row + 1)
		number.custom_minimum_size.x = 14.0
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		GDSS.set_classes(number, PackedStringArray(["Mute"]))
		box.add_child(number)
		var buttons: Array[Button] = []
		for index: int in slots.size():
			var button: Button = Button.new()
			button.custom_minimum_size = SHELF_SLOT_SIZE
			button.focus_mode = Control.FOCUS_NONE
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			GDSS.set_classes(button, PackedStringArray(["EditorButton", SLOT_CLASS]))
			button.pressed.connect(_on_shelf_pressed.bind(row, index))
			box.add_child(button)
			buttons.append(button)
		line.add_child(box)
		shelf_rows.add_child(line)
		shelf_rows.move_child(line, 0)
		_shelf_lines.append(line)
		_shelf_slots.append(buttons)


func _refresh_shelf() -> void:
	for row: int in ROW_COUNT:
		GDSS.set_classes(
				_shelf_lines[row],
				PackedStringArray([ACTIVE_ROW_CLASS if row == _row else ROW_CLASS]),
		)
		for index: int in slots.size():
			var slot: Dictionary = _rows[row][index]
			var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(slot["id"])
			var button: Button = _shelf_slots[row][index]
			_set_icon(button, entry, slot["values"])
			Tooltip.set_text(
					button,
					entry.display_name if entry else "Empty slot",
					Tooltip.Placement.ABOVE,
			)


func _set_icon(button: Button, entry: ObjectRegistry.Entry, values: Dictionary) -> void:
	var icon: Texture2D = entry.get_icon(values) if entry else null
	var icon_material: Material = entry.icon_material if entry else null
	var shaded: TextureRect = button.get_node_or_null(NodePath(SHADED_ICON)) as TextureRect
	if icon_material and shaded == null:
		shaded = TextureRect.new()
		shaded.name = SHADED_ICON
		shaded.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shaded.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shaded.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shaded.set_anchors_preset(Control.PRESET_FULL_RECT)
		shaded.offset_left = ICON_INSET
		shaded.offset_top = ICON_INSET
		shaded.offset_right = -ICON_INSET
		shaded.offset_bottom = -ICON_INSET
		button.add_child(shaded)
	button.icon = null if icon_material else icon
	if shaded:
		shaded.visible = icon_material != null
		shaded.texture = icon
		shaded.material = icon_material


func _animate_shelf(height: float) -> Tween:
	if _shelf_tween and _shelf_tween.is_valid():
		_shelf_tween.kill()
	
	var length: float = SHELF_DURATION if Settings.ui.animations.current_value else 0.0
	_shelf_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_shelf_tween.tween_method(_set_shelf_height, shelf.custom_minimum_size.y, height, length)
	return _shelf_tween


func _tuck_rail(tucked: bool) -> void:
	if tucked == _rail_tucked or (tucked and not _overlaps_rail()):
		return
	
	if _rail_tween and _rail_tween.is_valid():
		_rail_tween.kill()
	
	if tucked:
		_rail_home = tool_rail.position
	_rail_tucked = tucked
	var hidden: Vector2 = Vector2(-tool_rail.size.x - TUCK_MARGIN, _rail_home.y)
	var length: float = SHELF_DURATION if Settings.ui.animations.current_value else 0.0
	_rail_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	_rail_tween.set_trans(Tween.TRANS_CUBIC)
	_rail_tween.tween_property(tool_rail, ^"position", hidden if tucked else _rail_home, length)
	_rail_tween.tween_property(
			tool_rail,
			^"modulate",
			Color.TRANSPARENT if tucked else Color.WHITE,
			length,
	)


func _overlaps_rail() -> bool:
	if not tool_rail.is_visible_in_tree() or tool_rail.get_parent() != bar.get_parent():
		return false
	
	var rail: Rect2 = tool_rail.get_global_rect()
	var span: Rect2 = bar.get_global_rect()
	return rail.position.x < span.end.x and rail.end.x > span.position.x


func _set_shelf_height(height: float) -> void:
	shelf.custom_minimum_size.y = height
	shelf_rows.position.y = height - shelf_rows.size.y
	shelf_rows.modulate.a = clampf(height / maxf(shelf_rows.size.y, 1.0), 0.0, 1.0)


func _placeable_id(id: String) -> String:
	var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(id)
	return id if entry and entry.browsable else ""


func _load() -> void:
	var state: Dictionary = editor.level_handler.editor_state
	var saved: Array = state.get(STATE_KEY, [])
	_rows.clear()
	_clock = 0
	for row: int in ROW_COUNT:
		var slots_data: Array = saved[row] if row < saved.size() and saved[row] is Array else []
		var row_slots: Array[Dictionary] = []
		for index: int in slots.size():
			var data: Dictionary = (
					slots_data[index]
					if index < slots_data.size() and slots_data[index] is Dictionary
					else {}
			)
			var slot: Dictionary = {
				"id": _placeable_id(String(data.get("id", ""))),
				"values": (
						(data["values"] as Dictionary).duplicate()
						if data.get("values") is Dictionary
						else {}
				),
				"pinned": bool(data.get("pinned", false)),
				"used": int(data.get("used", 0)),
			}
			_clock = maxi(_clock, slot["used"])
			row_slots.append(slot)
		_rows.append(row_slots)
	
	if saved.is_empty():
		_migrate(state)
	_row = clampi(int(state.get(ROW_KEY, 0)), 0, ROW_COUNT - 1)
	_refresh()


func _migrate(state: Dictionary) -> void:
	var ids: Array = state.get(LEGACY_IDS_KEY, [])
	var values: Array = state.get(LEGACY_VALUES_KEY, [])
	for index: int in mini(ids.size(), slots.size()):
		if String(ids[index]).is_empty():
			continue
		
		var slot: Dictionary = _rows[0][index]
		slot["id"] = String(ids[index])
		slot["pinned"] = true
		if index < values.size() and values[index] is Dictionary:
			slot["values"] = (values[index] as Dictionary).duplicate()


func _save() -> void:
	var state: Dictionary = editor.level_handler.editor_state
	state[STATE_KEY] = _rows.duplicate(true)
	state[ROW_KEY] = _row
	state.erase(LEGACY_IDS_KEY)
	state.erase(LEGACY_VALUES_KEY)
	_refresh()


func _refresh() -> void:
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	for i: int in slots.size():
		var slot: LDHotbarSlot = slots[i]
		var data: Dictionary = _slot(i)
		var entry: ObjectRegistry.Entry = ObjectRegistry.get_entry(data["id"])
		_set_icon(slot, entry, data["values"])
		slot.pinned = entry != null and data["pinned"]
		var key: int = (i + 1) % 10
		var hint: String = "Hold to unpin" if slot.pinned else "Hold to pin"
		var custom: String = (
				"\nCustom placement (right-click to edit)"
				if entry and not (data["values"] as Dictionary).is_empty()
				else ""
		)
		Tooltip.set_text(
				slot,
				(
						"%s (%d)\n%s%s" % [entry.display_name, key, hint, custom]
						if entry
						else "Empty slot (%d)" % key
				),
				Tooltip.Placement.ABOVE,
		)
		LD.set_active(slot, entry != null and entry == armed)
	
	if _shelf_open:
		_refresh_shelf()


func _on_armed_changed(entry: ObjectRegistry.Entry) -> void:
	if entry:
		_remember(entry)
		_save()
	else:
		_refresh()


func _on_shelf_pressed(row: int, index: int) -> void:
	set_row(row)
	if ObjectRegistry.get_entry(_slot(index)["id"]):
		activate(index)
	close_shelf()


func _on_slot_input(event: InputEvent, index: int) -> void:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or not mouse_button.pressed:
		return
	
	if mouse_button.button_index == MOUSE_BUTTON_MIDDLE:
		clear_slot(index)
		slots[index].accept_event()
