@tool
extends RefCounted
## Piccoli controlli riutilizzati nei nodi del grafo. Ogni controllo riceve il valore
## iniziale e una funzione da chiamare quando l'utente lo cambia.

const FIELD_WIDTH := 280.0


static func label(text: String) -> Label:
	var result := Label.new()
	result.text = text
	return result


static func button(text: String, on_pressed: Callable, tooltip: String = "") -> Button:
	var result := Button.new()
	result.text = text
	result.tooltip_text = tooltip
	result.pressed.connect(on_pressed)
	return result


static func row(parent: Control, caption: String, control: Control) -> void:
	var box := HBoxContainer.new()
	var title := label(caption)
	title.custom_minimum_size.x = 100.0
	box.add_child(title)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(control)
	parent.add_child(box)


static func line(value: String, on_changed: Callable, placeholder: String = "") -> LineEdit:
	var result := LineEdit.new()
	result.text = value
	result.placeholder_text = placeholder
	result.custom_minimum_size.x = 160.0
	result.text_changed.connect(on_changed)
	return result


static func text_area(parent: Control, caption: String, value: String, on_changed: Callable) -> void:
	parent.add_child(label(caption))
	var result := TextEdit.new()
	result.text = value
	result.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	result.custom_minimum_size = Vector2(FIELD_WIDTH, 70.0)
	result.text_changed.connect(func() -> void: on_changed.call(result.text))
	parent.add_child(result)


static func number(value: float, minimum: float, maximum: float, step: float, on_changed: Callable) -> SpinBox:
	var result := SpinBox.new()
	result.min_value = minimum
	result.max_value = maximum
	result.step = step
	result.value = value
	result.value_changed.connect(on_changed)
	return result


static func check(text: String, value: bool, on_changed: Callable) -> CheckBox:
	var result := CheckBox.new()
	result.text = text
	result.button_pressed = value
	result.toggled.connect(on_changed)
	return result


## options: Array di coppie [valore, testo]. on_changed riceve il valore scelto.
static func choice(options: Array, value: Variant, on_changed: Callable) -> OptionButton:
	var result := OptionButton.new()
	for index in options.size():
		result.add_item(str(options[index][1]))
		if options[index][0] == value:
			result.select(index)
	result.item_selected.connect(func(index: int) -> void: on_changed.call(options[index][0]))
	return result


## Selezione multipla. options: Array di coppie [id (String), testo].
static func multi_choice(options: Array, selected: Array, on_changed: Callable) -> MenuButton:
	var result := MenuButton.new()
	result.flat = false
	result.clip_text = true
	result.custom_minimum_size.x = 160.0
	var popup := result.get_popup()
	popup.hide_on_checkable_item_selection = false
	var chosen: Array = selected.duplicate()
	for index in options.size():
		popup.add_check_item(str(options[index][1]), index)
		popup.set_item_checked(index, chosen.has(options[index][0]))
	var refresh := func() -> void:
		var names := PackedStringArray()
		for option in options:
			if chosen.has(option[0]):
				names.append(str(option[1]))
		result.text = ", ".join(names) if not names.is_empty() else "(nessuno)"
		result.tooltip_text = result.text
	popup.index_pressed.connect(func(index: int) -> void:
		var id: String = options[index][0]
		if chosen.has(id):
			chosen.erase(id)
		else:
			chosen.append(id)
		popup.set_item_checked(index, chosen.has(id))
		refresh.call()
		on_changed.call(chosen.duplicate()))
	refresh.call()
	return result


## Sezione richiudibile. Ritorna il contenitore in cui mettere i controlli.
static func section(parent: Control, title: String, node: GraphNode, open: bool = false) -> VBoxContainer:
	var toggle := Button.new()
	toggle.toggle_mode = true
	toggle.button_pressed = open
	toggle.flat = true
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.text = ("▼ " if open else "▶ ") + title
	var content := VBoxContainer.new()
	content.visible = open
	toggle.toggled.connect(func(pressed: bool) -> void:
		content.visible = pressed
		toggle.text = ("▼ " if pressed else "▶ ") + title
		node.reset_size())
	parent.add_child(toggle)
	parent.add_child(content)
	return content


# --- Conversioni -------------------------------------------------------------

static func to_string_names(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for value in values:
		var text := str(value).strip_edges()
		if not text.is_empty():
			result.append(StringName(text))
	return result


# --- Fatti e flag ------------------------------------------------------------

## Menu che si ricompila a ogni apertura. `list_names` ritorna nome -> descrizione;
## `on_new` riceve una funzione da chiamare con il nome appena registrato.
static func name_picker(current: String, list_names: Callable, on_picked: Callable, on_new: Callable) -> MenuButton:
	var result := MenuButton.new()
	result.flat = false
	result.clip_text = true
	result.custom_minimum_size.x = 150.0
	result.text = current if not current.is_empty() else "(nessuno)"
	result.tooltip_text = result.text
	var popup := result.get_popup()
	var offered: Array = []
	var pick := func(value: String) -> void:
		result.text = value if not value.is_empty() else "(nessuno)"
		result.tooltip_text = result.text
		on_picked.call(value)
	result.about_to_popup.connect(func() -> void:
		popup.clear()
		offered.clear()
		popup.add_item("(nessuno)")
		offered.append("")
		var names: Dictionary = list_names.call()
		for key in names:
			popup.add_item(key)
			popup.set_item_tooltip(popup.item_count - 1, names[key])
			offered.append(key)
		popup.add_separator()
		offered.append("")
		popup.add_item("+ Nuovo..."))
	popup.index_pressed.connect(func(index: int) -> void:
		if index == popup.item_count - 1:
			on_new.call(pick)
		else:
			pick.call(offered[index]))
	return result
