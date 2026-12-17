class_name LDHotbar
extends LDComponent

const SLOT_CLASS: String = "Hotbar"
const ROW_CLASS: String = "HotbarRow"
const ACTIVE_ROW_CLASS: String = "HotbarRowActive"
const SHELF_DURATION: float = 0.18
const EXPANDED_CLASS: String = "BarExpanded"
const TUCK_MARGIN: float = 12.0
const ICON_INSET: float = 3.0
const SHADED_ICON: StringName = &"ShadedIcon"

@export var slots: Array[LDHotbarSlot]
@export var placement_panel: LDPlacementPanel
@export var pin_icon: Texture2D
@export var clear_icon: Texture2D
@export var expand_button: BaseButton
@export var browser_button: Control
@export var browser_separator: Control
@export var bar: Control
@export var tool_rail: Control
@export var shelf: Control
@export var shelf_rows: VBoxContainer

var _store: LDHotbarStore
var _shelf_open: bool = false
var _shelf_tween: Tween
var _shelf_lines: Array[Control] = []
var _rail_tween: Tween
var _rail_home: Vector2
var _rail_tucked: bool = false
var _shelf_slots: Array[Array] = []
var _shelf_numbers: Array[Label] = []
var _shelf_clears: Array[Button] = []
var _regions: Array[ObjectRegistry.Entry] = []
var _last_region: ObjectRegistry.Entry
var _region_button: Button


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
	
	if _in_regions():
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
	_store = LDHotbarStore.new(slots.size())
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
	_build_region_button()
	editor.level_handler.level_opened.connect(_load)
	editor.tool_handler.armed_changed.connect(_on_armed_changed)
	editor.mode_changed.connect(_on_mode_changed)
	editor.interface_handler.panel_changed.connect(close_shelf.unbind(1))
	_load()


func activate(index: int) -> void:
	if _in_regions():
		return
	
	var entry: ObjectRegistry.Entry = _store.get_entry(index)
	if entry == null:
		editor.object_handler.browser.open()
		return
	
	editor.tool_handler.arm(entry, _store.get_slot(index).get("values"))


func assign(index: int, entry: ObjectRegistry.Entry) -> void:
	if entry == null or _in_regions():
		return
	
	_store.assign(index, String(entry.id))
	_save()


func toggle_pin(index: int) -> void:
	if _in_regions() or _store.is_empty(index):
		return
	
	SFX.play(SFX.LD_SELECT if _store.toggle_pin(index) else SFX.LD_BACK)
	_save()


func clear_slot(index: int) -> void:
	if _in_regions() or _store.is_empty(index):
		return
	
	SFX.play(SFX.LD_BACK)
	_store.clear(index)
	_save()


func cycle(direction: int) -> void:
	if _in_regions():
		if not _regions.is_empty():
			var at: int = _regions.find(editor.tool_handler.armed)
			editor.tool_handler.arm(_regions.get(posmod(at + direction, _regions.size())))
		return
	
	var filled: Array[int] = []
	var ids: PackedStringArray = PackedStringArray()
	for i: int in slots.size():
		ids.append(_store.get_slot(i).get("id"))
		if _store.get_entry(i):
			filled.append(i)
	
	if filled.is_empty():
		return
	
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	var current: int = filled.find(ids.find(String(armed.id)) if armed else -1)
	var next: int = posmod(current + direction, filled.size()) if current >= 0 else 0
	activate(filled[next])


func edit_slot(index: int) -> void:
	var entry: ObjectRegistry.Entry = _store.get_entry(index)
	if entry == null or _in_regions():
		return
	
	placement_panel.edit(entry, _store.get_slot(index).get("values"), _save)


func set_row(row: int) -> void:
	_store.row = row
	_save()


func toggle_shelf() -> void:
	if _shelf_open:
		close_shelf()
	else:
		open_shelf()


func open_shelf() -> void:
	if _shelf_open or _in_regions():
		return
	
	_shelf_open = true
	_refresh_shelf()
	_fit_shelf()
	shelf_rows.reset_size()
	shelf.custom_minimum_size.x = shelf_rows.size.x
	shelf.visible = true
	GDSS.add_class(bar, EXPANDED_CLASS)
	_animate_shelf(shelf_rows.size.y)
	_tuck_rail(true)
	LDUi.set_active(expand_button, true)


func close_shelf() -> void:
	if not _shelf_open:
		return
	
	_shelf_open = false
	GDSS.remove_class(bar, EXPANDED_CLASS)
	_tuck_rail(false)
	LDUi.set_active(expand_button, false)
	_animate_shelf(0.0).finished.connect(
			func() -> void:
				if not _shelf_open:
					shelf.visible = false
	)


func _remember(entry: ObjectRegistry.Entry) -> void:
	if entry.browsable and not entry.is_region():
		_store.remember(String(entry.id))


func _build_shelf() -> void:
	for row: int in LDHotbarStore.ROW_COUNT:
		var line: PanelContainer = PanelContainer.new()
		var box: HBoxContainer = HBoxContainer.new()
		var number: Label = Label.new()
		number.text = str(row + 1)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		GDSS.set_classes(number, PackedStringArray([LDStyle.MUTE]))
		box.add_child(number)
		var buttons: Array[Button] = []
		for index: int in slots.size():
			var button: Button = Button.new()
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.focus_mode = Control.FOCUS_NONE
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			GDSS.set_classes(button, PackedStringArray(["EditorButton", SLOT_CLASS]))
			button.pressed.connect(_on_shelf_pressed.bind(row, index))
			box.add_child(button)
			buttons.append(button)
		var clear: Button = Button.new()
		clear.icon = clear_icon
		clear.expand_icon = true
		clear.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		clear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clear.focus_mode = Control.FOCUS_NONE
		clear.add_theme_constant_override(&"icon_max_width", 16)
		clear.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		GDSS.set_classes(clear, PackedStringArray(["EditorButton", "MiniIcon"]))
		Tooltip.set_text(clear, "Clear row", Tooltip.Placement.ABOVE)
		clear.pressed.connect(_clear_row.bind(row))
		box.add_child(clear)
		line.add_child(box)
		shelf_rows.add_child(line)
		shelf_rows.move_child(line, 0)
		_shelf_lines.append(line)
		_shelf_slots.append(buttons)
		_shelf_numbers.append(number)
		_shelf_clears.append(clear)


func _fit_shelf() -> void:
	var first: Control = slots.front()
	var last: Control = slots.back()
	var hotbar: Control = first.get_parent() as Control
	var row: Control = hotbar.get_parent() as Control
	var gap: int = hotbar.get_theme_constant(&"separation")
	var start: float = hotbar.position.x + first.position.x
	var end: float = row.size.x - hotbar.position.x - last.position.x - last.size.x
	for index: int in _shelf_lines.size():
		var line: Control = _shelf_lines.get(index)
		var style: StyleBox = line.get_theme_stylebox(&"panel")
		var box: HBoxContainer = line.get_child(0) as HBoxContainer
		box.add_theme_constant_override(&"separation", gap)
		_shelf_numbers.get(index).custom_minimum_size.x = maxf(start - style.get_margin(SIDE_LEFT) - gap, 0.0)
		_shelf_clears.get(index).custom_minimum_size = Vector2(
				maxf(end - style.get_margin(SIDE_RIGHT) - gap, 0.0), first.size.y
		)
		for button: Button in _shelf_slots.get(index):
			button.custom_minimum_size = first.size


func _refresh_shelf() -> void:
	for row: int in LDHotbarStore.ROW_COUNT:
		var line_class: String = ACTIVE_ROW_CLASS if row == _store.row else ROW_CLASS
		GDSS.set_classes(_shelf_lines.get(row), PackedStringArray([line_class]))
		LDUi.set_disabled(_shelf_clears.get(row), _store.is_row_empty(row))
		for index: int in slots.size():
			var entry: ObjectRegistry.Entry = _store.get_entry(index, row)
			var button: Button = _shelf_slots.get(row).get(index)
			_set_icon(button, entry, _store.get_slot(index, row).get("values"))
			Tooltip.set_text(button, entry.display_name if entry else "Empty slot", Tooltip.Placement.ABOVE)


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
	
	var length: float = LDUi.duration(SHELF_DURATION)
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
	var length: float = LDUi.duration(SHELF_DURATION)
	_rail_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT)
	_rail_tween.set_trans(Tween.TRANS_CUBIC)
	_rail_tween.tween_property(tool_rail, ^"position", hidden if tucked else _rail_home, length)
	_rail_tween.tween_property(tool_rail, ^"modulate", Color.TRANSPARENT if tucked else Color.WHITE, length)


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


func _load() -> void:
	_store.read(editor.level_handler.editor_state)
	_refresh()


func _save() -> void:
	_store.write(editor.level_handler.editor_state)
	_refresh()


func _refresh() -> void:
	var regions: bool = _in_regions()
	expand_button.visible = not regions
	browser_button.visible = not regions
	browser_separator.visible = not regions
	_region_button.visible = regions
	if regions:
		_refresh_regions()
		return
	
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	for i: int in slots.size():
		var slot: LDHotbarSlot = slots[i]
		slot.visible = true
		var data: Dictionary = _store.get_slot(i)
		var entry: ObjectRegistry.Entry = _store.get_entry(i)
		_set_icon(slot, entry, data.get("values"))
		slot.pinned = entry != null and data.get("pinned")
		var key: int = (i + 1) % 10
		var hint: String = "Hold to unpin" if slot.pinned else "Hold to pin"
		var custom: String = (
				"\nCustom placement (right-click to edit)"
				if entry and not (data.get("values") as Dictionary).is_empty()
				else ""
		)
		Tooltip.set_text(
				slot, ("%s (%d)\n%s%s" % [entry.display_name, key, hint, custom] if entry else "Empty slot (%d)" % key),
				Tooltip.Placement.ABOVE
		)
		LDUi.set_active(slot, entry != null and entry == armed)
	
	if _shelf_open:
		_refresh_shelf()


func _on_armed_changed(entry: ObjectRegistry.Entry) -> void:
	if entry and entry.is_region():
		_last_region = entry
	if entry:
		_remember(entry)
		_save()
	else:
		_refresh()


func _refresh_regions() -> void:
	for slot: LDHotbarSlot in slots:
		slot.visible = false
	
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	var region: ObjectRegistry.Entry = armed if armed and armed.is_region() else null
	_region_button.icon = region.get_icon() if region else null
	_region_button.text = region.display_name if region else "Pick a region"


func _build_region_button() -> void:
	_region_button = Button.new()
	_region_button.visible = false
	_region_button.focus_mode = Control.FOCUS_NONE
	_region_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_region_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	GDSS.set_classes(_region_button, PackedStringArray(["EditorButton", LDStyle.REGION_PICKER]))
	_region_button.pressed.connect(editor.object_handler.browser.open)
	(slots.front() as Control).add_sibling(_region_button)


func _region_entries() -> Array[ObjectRegistry.Entry]:
	var entries: Array[ObjectRegistry.Entry] = []
	entries.assign(ObjectRegistry.get_entries().filter(
			func(entry: ObjectRegistry.Entry) -> bool: return entry.is_region()
	))
	entries.sort_custom(
			func(a: ObjectRegistry.Entry, b: ObjectRegistry.Entry) -> bool:
				if a.group != b.group:
					return String(a.group) < String(b.group)
				if a.order != b.order:
					return a.order < b.order
				return a.display_name < b.display_name
	)
	return entries


func _in_regions() -> bool:
	return editor.mode == LDMode.REGION


func _on_mode_changed() -> void:
	if _regions.is_empty():
		_regions = _region_entries()
	close_shelf()
	_refresh()
	var armed: ObjectRegistry.Entry = editor.tool_handler.armed
	if _in_regions() and not _regions.is_empty() and (armed == null or not armed.is_region()):
		editor.tool_handler.arm(_last_region if _last_region else _regions.front())


func _clear_row(row: int) -> void:
	if _in_regions() or _store.is_row_empty(row):
		return
	
	SFX.play(SFX.LD_BACK)
	_store.clear_row(row)
	_save()


func _on_shelf_pressed(row: int, index: int) -> void:
	set_row(row)
	if _store.get_entry(index):
		activate(index)
	close_shelf()


func _on_slot_input(event: InputEvent, index: int) -> void:
	var mouse_button: InputEventMouseButton = event as InputEventMouseButton
	if mouse_button == null or not mouse_button.pressed:
		return
	
	if mouse_button.button_index == MOUSE_BUTTON_MIDDLE:
		clear_slot(index)
		slots[index].accept_event()
