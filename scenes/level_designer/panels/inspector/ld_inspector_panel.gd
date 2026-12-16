class_name LDInspectorPanel
extends LDPanel

const HIDDEN_GROUP: StringName = &"Style"
const RESET_SIZE: float = 20.0
const CACHED_FORMS: int = 8

static var _collapsed: Dictionary[String, bool] = {}

@export var container: VBoxContainer
@export var empty_label: Label
@export var section_scene: PackedScene
@export var reset_icon: Texture2D

var _bindings: Array[PropertyBinding] = []
var _objects: Array[GameObject] = []
var _signature: Array = []
var _section: Control
var _form: Form
var _forms: Dictionary[Array, Form] = {}


static func make_row(binding: PropertyBinding, default: Variant, icon: Texture2D) -> Control:
	var widget: PropertyWidget = PropertyWidget.create(binding)
	if widget == null:
		return widget
	
	LDForm.compact(widget)
	var row: HBoxContainer = HBoxContainer.new()
	widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(widget)
	if default == null:
		var slot: Control = Control.new()
		slot.custom_minimum_size = Vector2(RESET_SIZE, RESET_SIZE)
		row.add_child(slot)
		return row
	
	var reset: Button = Button.new()
	reset.icon = icon
	reset.expand_icon = true
	reset.custom_minimum_size = Vector2(RESET_SIZE, RESET_SIZE)
	GDSS.add_class(reset, LDStyle.MINI_ICON)
	reset.focus_mode = Control.FOCUS_NONE
	reset.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(binding.set_value.bind(default))
	Tooltip.set_text(reset, "Reset to Default", Tooltip.Placement.ABOVE)
	row.add_child(reset)
	var sync: Callable = func(value: Variant) -> void:
		reset.modulate.a = 0.0 if value == default else 1.0
		reset.mouse_filter = Control.MOUSE_FILTER_IGNORE if value == default else Control.MOUSE_FILTER_STOP
	binding.changed.connect(sync)
	sync.call(binding.get_value())
	return row


static func is_editable(property: ObjectProperty) -> bool:
	return (
			not property.hidden
			and property.type != ObjectProperty.Type.PACKED_VECTOR2
			and property.group != HIDDEN_GROUP
	)


static func get_shared_properties(objects: Array[GameObject]) -> Array[ObjectProperty]:
	var shared: Array[ObjectProperty] = []
	if objects.is_empty():
		return shared
	
	var kinds: Dictionary[StringName, GameObject] = {}
	for object: GameObject in objects:
		if not kinds.has(object.id):
			kinds.set(object.id, object)
	var samples: Array[GameObject] = []
	samples.assign(kinds.values())
	var order: Array[StringName] = [&""]
	for property: ObjectProperty in (objects.front() as GameObject).properties:
		if not is_editable(property):
			continue
		
		if samples.all(
				func(object: GameObject) -> bool:
					return object.get_object_property(property.key) != null
		):
			shared.append(property)
			if not order.has(property.group):
				order.append(property.group)
	
	var sorted: Array[ObjectProperty] = []
	for group: StringName in order:
		sorted.append_array(shared.filter(func(property: ObjectProperty) -> bool: return (property.group == group)))
	return sorted


func _setup() -> void:
	super()
	editor.object_handler.selection.changed.connect(_on_selection_changed)
	editor.object_handler.objects_changed.connect(_refresh)
	_on_selection_changed()


func get_title() -> String:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	if objects.size() == 1:
		return "Properties - %s" % objects.front().display_name
	return "Properties - %d objects" % objects.size()


func _on_open() -> void:
	_rebuild()


func _on_selection_changed() -> void:
	var objects: Array[GameObject] = editor.object_handler.selection.get_objects()
	var empty: bool = get_shared_properties(objects).is_empty()
	LDUi.set_disabled(toggle_button, empty)
	if empty:
		close()
	elif is_open():
		_rebuild()
		editor.interface_handler.window.set_title(get_title())


func _rebuild() -> void:
	var objects: Array[GameObject] = []
	objects.assign(editor.object_handler.selection.get_objects().filter(_is_alive))
	var properties: Array[ObjectProperty] = get_shared_properties(objects)
	var signature: Array = _signature_of(objects, properties)
	if objects != _objects or signature != _signature:
		_release_focus()
	_objects = objects
	if signature == _signature and _form:
		_refresh()
		return
	
	_signature = signature
	if _form:
		_form.set_shown(false)
	_form = null
	_bindings = []
	empty_label.visible = properties.is_empty()
	empty_label.text = "Nothing selected" if objects.is_empty() else "Nothing to edit"
	refit()
	if properties.is_empty():
		return
	
	var cached: Form = _forms.get(signature)
	_forms.erase(signature)
	if _forms.size() >= CACHED_FORMS:
		var oldest: Array = _forms.keys().front()
		(_forms.get(oldest) as Form).free_nodes()
		_forms.erase(oldest)
	_form = cached if cached else _build_form(objects, properties)
	_forms.set(signature, _form)
	_bindings = _form.bindings
	if cached:
		cached.sync_sections(_collapsed)
		cached.set_shown(true)
		_refresh()


func _build_form(objects: Array[GameObject], properties: Array[ObjectProperty]) -> Form:
	_form = Form.new()
	_section = null
	var section: Variant = null
	var added: Dictionary[StringName, PropertyBinding] = {}
	var rows: Dictionary[StringName, Control] = {}
	for property: ObjectProperty in properties:
		if property.group != section:
			section = property.group
			_add_section(String(section) if not section.is_empty() else "Properties")
		
		var key: StringName = property.key
		var getter: Callable = func() -> Variant:
			return _objects.front().get_value(key)
		var setter: Callable = func(value: Variant) -> void:
			editor.object_handler.set_values(_objects, key, value)
		var binding: PropertyBinding = PropertyBinding.new(
				getter, setter, property.get_label(), property.to_info(objects.front().icon)
		)
		rows.set(key, _add(binding, property.coerce(null)))
		added.set(key, binding)
	
	for property: ObjectProperty in properties:
		if added.has(property.disabled_by) and rows.get(property.key):
			_link(rows.get(property.key), added.get(property.disabled_by))
	return _form


func _refresh() -> void:
	if not is_open():
		return
	
	if not _objects.all(_is_alive):
		_rebuild()
		return
	for binding: PropertyBinding in _bindings:
		binding.refresh()


func _release_focus() -> void:
	if not container.is_inside_tree():
		return
	
	var focus: Control = container.get_viewport().gui_get_focus_owner()
	if focus and container.is_ancestor_of(focus):
		focus.release_focus()


func _add(binding: PropertyBinding, default: Variant = null) -> Control:
	var row: Control = make_row(binding, default, reset_icon)
	if row:
		_form.bindings.append(binding)
		if _section:
			_section.add_child(row)
		else:
			container.add_child(row)
			_form.nodes.append(row)
	return row


func _link(row: Control, control: PropertyBinding) -> void:
	var widget: PropertyWidget = row.get_child(0) as PropertyWidget
	var sync: Callable = func(value: Variant) -> void:
		widget.set_editable(value != true)
	control.changed.connect(sync)
	sync.call(control.get_value())


func _add_section(text: String) -> void:
	var section: LDFoldSection = section_scene.instantiate() as LDFoldSection
	container.add_child(section)
	_form.nodes.append(section)
	_form.sections.set(text, section)
	section.setup(text, not _collapsed.has(text))
	section.toggled.connect(
			func(expanded: bool) -> void:
				if expanded:
					_collapsed.erase(text)
				else:
					_collapsed[text] = true
	)
	_section = section.content


func _signature_of(objects: Array[GameObject], properties: Array[ObjectProperty]) -> Array:
	var signature: Array = []
	for property: ObjectProperty in properties:
		signature.append_array([property.key, property.to_info(objects.front().icon), property.coerce(null)])
	
	return signature


func _is_alive(object: GameObject) -> bool:
	return is_instance_valid(object) and object.is_inside_tree() and not object.is_queued_for_deletion()


class Form:
	var nodes: Array[Control] = []
	var bindings: Array[PropertyBinding] = []
	var sections: Dictionary[String, LDFoldSection] = {}
	
	
	func set_shown(shown: bool) -> void:
		for node: Control in nodes:
			node.visible = shown
	
	
	func sync_sections(collapsed: Dictionary[String, bool]) -> void:
		for text: String in sections:
			var section: LDFoldSection = sections.get(text)
			var expanded: bool = not collapsed.has(text)
			if section.toggle_button.button_pressed != expanded:
				section.setup(text, expanded)
	
	
	func free_nodes() -> void:
		for node: Control in nodes:
			node.queue_free()
