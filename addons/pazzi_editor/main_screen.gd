@tool
extends VBoxContainer
## Schermata "Giornate". Due viste sullo stesso GraphEdit:
##   giornata: Giornata -> Paziente -> Paziente ... (il filo decide l'ordine)
##   paziente: Paziente -> azioni, voci di cartella, esiti
## Le Resource sono il modello: i campi le modificano subito, i fili vengono
## riportati nelle liste da _sync_day() / _sync_patient().

const Store := preload("content_store.gd")
const Widgets := preload("widgets.gd")
const Validator := preload("validator.gd")
const Registry := preload("registry.gd")

# Tipi di porta: si collegano solo porte dello stesso tipo.
const PORT_CHAIN := 0
const PORT_ACTION := 1
const PORT_ENTRY := 2
const PORT_OUTCOME := 3
const PORT_RECOVER := 4

# Porte in uscita del nodo paziente, nell'ordine in cui sono create.
const OUT_ACTIONS := 0
const OUT_ENTRIES := 1
const OUT_OUTCOMES := 2
const OUT_DEFAULT := 3

const COLORS: Array[Color] = [Color.WHITE, Color(0.4, 0.7, 1.0), Color(0.9, 0.75, 0.35),
		Color(0.55, 0.85, 0.55), Color(0.85, 0.55, 0.85)]

var _day: DayData
var _patient: PatientData  # null = vista giornata
var _catalog: MedicalCatalog
var _names: Dictionary = {}
var _items: Dictionary = {}  # nome del nodo -> Resource rappresentata
var _root_name := ""         # nodo Giornata o nodo Paziente della vista corrente
var _next_node := 0
var _dirty := false

var _day_picker: OptionButton
var _day_paths := PackedStringArray()
var _day_tools: HBoxContainer
var _patient_tools: HBoxContainer
var _status: Label
var _graph: GraphEdit
var _problems: RichTextLabel
var _check_timer: Timer
var _existing_menu: PopupMenu
var _existing_paths := PackedStringArray()


func _ready() -> void:
	_build_layout()


## Chiamata quando si apre la scheda: rilegge catalogo e nomi.
func activate() -> void:
	_catalog = MedicalCatalog.load_from_file(MedicalCatalog.DEFAULT_PATH)
	_names = Store.load_names()
	_fill_day_picker()
	if _day == null and not _day_paths.is_empty():
		_open_day(_day_paths[0])
	else:
		_rebuild()


func is_dirty() -> bool:
	return _dirty


func save_if_dirty() -> void:
	if _dirty:
		_save()


# --- Layout --------------------------------------------------------------------

func _build_layout() -> void:
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	_day_picker = OptionButton.new()
	_day_picker.custom_minimum_size.x = 220.0
	_day_picker.item_selected.connect(func(index: int) -> void: _open_day(_day_paths[index]))
	toolbar.add_child(_day_picker)
	toolbar.add_child(Widgets.button("Nuova giornata", func() -> void: _ask_name("Nome della giornata", _create_day)))
	toolbar.add_child(Widgets.button("Salva", _save))
	toolbar.add_child(VSeparator.new())

	_day_tools = HBoxContainer.new()
	toolbar.add_child(_day_tools)
	_day_tools.add_child(Widgets.button("+ Paziente", _on_new_patient_pressed))
	_day_tools.add_child(Widgets.button("+ Paziente esistente", _show_existing_patients))
	_day_tools.add_child(Widgets.button("Regole generiche", _on_rules_pressed,
			"Apre nell'Inspector gli esiti usati quando non c'è un esito scritto a mano."))

	_patient_tools = HBoxContainer.new()
	toolbar.add_child(_patient_tools)
	_patient_tools.add_child(Widgets.button("← Giornata", func() -> void: _show_patient.call_deferred(null)))
	_patient_tools.add_child(Widgets.button("+ Esame", func() -> void: _add_action(ConsultationAction.Kind.EXAM)))
	_patient_tools.add_child(Widgets.button("+ Domanda", func() -> void: _add_action(ConsultationAction.Kind.QUESTION)))
	_patient_tools.add_child(Widgets.button("+ Voce cartella", _add_entry))
	_patient_tools.add_child(Widgets.button("+ Esito", func() -> void: _add_outcome(OUT_OUTCOMES)))
	_patient_tools.add_child(Widgets.button("+ Esito predefinito", func() -> void: _add_outcome(OUT_DEFAULT)))

	toolbar.add_child(Widgets.button("Duplica selezione", _duplicate_selected, "Ctrl+D"))
	toolbar.add_child(Widgets.button("Importa fatti e flag", _import_names,
			"Registra in story_flags.cfg i nomi già usati nei pazienti e non ancora registrati."))
	_status = Label.new()
	toolbar.add_child(_status)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	_graph = GraphEdit.new()
	_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graph.right_disconnects = true
	_graph.connection_request.connect(_on_connection_request)
	_graph.disconnection_request.connect(_on_disconnection_request)
	_graph.delete_nodes_request.connect(_on_delete_nodes_request)
	_graph.duplicate_nodes_request.connect(_duplicate_selected)
	split.add_child(_graph)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 260.0
	split.add_child(side)
	side.add_child(Widgets.label("Controlli"))
	_problems = RichTextLabel.new()
	_problems.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_problems.selection_enabled = true
	side.add_child(_problems)

	_check_timer = Timer.new()
	_check_timer.one_shot = true
	_check_timer.wait_time = 0.5
	_check_timer.timeout.connect(_run_checks)
	add_child(_check_timer)

	_existing_menu = PopupMenu.new()
	_existing_menu.index_pressed.connect(func(index: int) -> void:
		_add_patient_to_day(load(_existing_paths[index]) as PatientData))
	add_child(_existing_menu)


func _ask_name(title: String, on_confirmed: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = title
	var field := LineEdit.new()
	field.custom_minimum_size.x = 300.0
	dialog.add_child(field)
	dialog.register_text_enter(field)
	dialog.confirmed.connect(func() -> void:
		var written := field.text.strip_edges()
		if not written.is_empty():
			on_confirmed.call(written)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
	field.grab_focus()


# --- Giornate e pazienti ---------------------------------------------------------

func _on_new_patient_pressed() -> void:
	if _day != null:
		_ask_name("Nome del paziente", _create_patient)


func _on_rules_pressed() -> void:
	if _day != null and _day.treatment_rules != null:
		EditorInterface.edit_resource(_day.treatment_rules)


func _fill_day_picker() -> void:
	_day_paths = Store.list_files(Store.DAYS_DIR)
	_day_picker.clear()
	for index in _day_paths.size():
		_day_picker.add_item(_day_paths[index].get_file().get_basename())
		if _day != null and _day.resource_path == _day_paths[index]:
			_day_picker.select(index)
	if _day == null:
		_day_picker.select(-1)


func _create_day(display_name: String) -> void:
	save_if_dirty()
	_day = Store.create_day(display_name)
	_patient = null
	_fill_day_picker()
	_rebuild()


func _open_day(path: String) -> void:
	save_if_dirty()
	_day = load(path) as DayData
	_patient = null
	_fill_day_picker()
	_rebuild()


func _create_patient(display_name: String) -> void:
	_add_patient_to_day(Store.create_patient(display_name))


func _show_existing_patients() -> void:
	if _day == null:
		return
	_existing_paths = PackedStringArray()
	_existing_menu.clear()
	var present := _day_patients_and_loose()
	for path in Store.list_files(Store.PATIENTS_DIR):
		if present.has(load(path)):
			continue
		_existing_paths.append(path)
		_existing_menu.add_item(path.get_file().get_basename())
	if _existing_paths.is_empty():
		_existing_menu.add_item("(nessun altro paziente)")
		_existing_menu.set_item_disabled(0, true)
	_existing_menu.position = DisplayServer.mouse_get_position()
	_existing_menu.reset_size()
	_existing_menu.popup()


## Il nuovo paziente va in fondo alla coda.
func _add_patient_to_day(patient: PatientData) -> void:
	if _day == null or patient == null:
		return
	var queue: Array[PatientData] = []
	queue.append_array(_day.patients)
	queue.append(patient)
	_day.patients = queue
	patient.set_meta("graph_pos_day", Vector2(380.0 + 320.0 * (queue.size() - 1), 40.0))
	_changed()
	_rebuild()


func _day_patients_and_loose() -> Array:
	var result: Array = []
	result.append_array(_day.patients)
	result.append_array(_day.get_meta("editor_loose", []))
	return result


func _show_patient(patient: PatientData) -> void:
	_patient = patient
	_graph.scroll_offset = Vector2.ZERO
	_rebuild()


# --- Costruzione del grafo -------------------------------------------------------

func _rebuild() -> void:
	_graph.clear_connections()
	for child in _graph.get_children():
		if child is GraphNode:
			_graph.remove_child(child)
			child.queue_free()
	_items.clear()
	_root_name = ""
	_day_tools.visible = _patient == null
	_patient_tools.visible = _patient != null
	if _day != null and _catalog != null:
		if _patient == null:
			_build_day_view()
		else:
			_build_patient_view()
	_update_status()
	_check_timer.start()


## Crea un nodo vuoto legato a una Resource; la posizione è salvata nei suoi metadati.
func _make_node(resource: Resource, title: String, fallback: Vector2, pos_key: String = "graph_pos") -> GraphNode:
	var node := GraphNode.new()
	_next_node += 1
	node.name = "n%d" % _next_node
	node.title = title
	node.position_offset = resource.get_meta(pos_key, fallback)
	resource.set_meta(pos_key, node.position_offset)
	node.position_offset_changed.connect(func() -> void:
		if resource.get_meta(pos_key) != node.position_offset:
			resource.set_meta(pos_key, node.position_offset)
			_mark_dirty())
	# L'ordine verticale decide l'ordine delle liste: si ricalcola a fine trascinamento.
	node.dragged.connect(func(_from: Vector2, _to: Vector2) -> void:
		if _patient != null:
			_sync_patient.call_deferred())
	_graph.add_child(node)
	_items[String(node.name)] = resource
	return node


## Prima riga del nodo, con le eventuali porte. Le porte stanno sempre in testa.
func _port_row(node: GraphNode, text: String, left: int = -1, right: int = -1) -> void:
	var slot := node.get_child_count()
	node.add_child(Widgets.label(text))
	node.set_slot(slot, left >= 0, maxi(left, 0), COLORS[maxi(left, 0)],
			right >= 0, maxi(right, 0), COLORS[maxi(right, 0)])


func _body(node: GraphNode) -> VBoxContainer:
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = Widgets.FIELD_WIDTH
	node.add_child(body)
	return body


func _add_close_button(node: GraphNode, tooltip: String) -> void:
	var node_name := String(node.name)
	node.get_titlebar_hbox().add_child(Widgets.button("×",
			func() -> void: _delete_nodes.call_deferred([node_name]), tooltip))


func _set_value(resource: Resource, property: String, value: Variant) -> void:
	resource.set(property, value)
	_changed()


## Opzioni [id, nome] di una sezione del catalogo.
func _options(source: Dictionary, prefix: String, empty_text: String = "") -> Array:
	var result: Array = []
	if not empty_text.is_empty():
		result.append(["", empty_text])
	for id in source:
		result.append([String(id), _names.get("%s.%s" % [prefix, id], id)])
	return result


# --- Vista giornata --------------------------------------------------------------

func _build_day_view() -> void:
	var node := _make_node(_day, "Giornata", Vector2(20.0, 40.0))
	_root_name = String(node.name)
	_port_row(node, "Primo paziente ▶", -1, PORT_CHAIN)
	var body := _body(node)
	var day := _day
	Widgets.row(body, "Nome", Widgets.line(day.display_name, func(v: String) -> void: _set_value(day, "display_name", v)))
	Widgets.row(body, "Tempo", Widgets.number(day.time_budget, 0, 999, 1, func(v: float) -> void: _set_value(day, "time_budget", int(v))))
	Widgets.row(body, "Energia", Widgets.number(day.energy_budget, 0, 999, 1, func(v: float) -> void: _set_value(day, "energy_budget", int(v))))
	Widgets.row(body, "Pausa (s)", Widgets.number(day.pause_between_patients, 0, 60, 0.1,
			func(v: float) -> void: _set_value(day, "pause_between_patients", v)))
	var stock := Widgets.section(body, "Scorte consegnate", node, true)
	for id in _catalog.medicines:
		var key := String(id)
		Widgets.row(stock, _names.get("medicine." + key, key), Widgets.number(int(day.stock.get(key, 0)), 0, 999, 1,
				func(v: float) -> void: _set_stock(key, int(v))))

	var previous := String(node.name)
	var index := 0
	for patient in day.patients:
		if patient == null:
			continue
		var patient_node := _make_patient_summary(patient, index)
		_graph.connect_node(previous, 0, patient_node.name, 0)
		previous = String(patient_node.name)
		index += 1
	for patient in day.get_meta("editor_loose", []):
		_make_patient_summary(patient, index)
		index += 1


func _set_stock(medicine_id: String, units: int) -> void:
	var stock := _day.stock.duplicate()
	if units > 0:
		stock[medicine_id] = units
	else:
		stock.erase(medicine_id)
	_day.stock = stock
	_changed()


func _make_patient_summary(patient: PatientData, index: int) -> GraphNode:
	var node := _make_node(patient, patient.display_name, Vector2(380.0 + 320.0 * index, 40.0), "graph_pos_day")
	_port_row(node, "◀ prima        dopo ▶", PORT_CHAIN, PORT_CHAIN)
	var body := _body(node)
	var disease_key := String(patient.disease_id)
	body.add_child(Widgets.label("Malattia: %s" % _names.get("disease." + disease_key, "narrativo" if disease_key.is_empty() else disease_key)))
	body.add_child(Widgets.label("Azioni: %d   Esiti: %d" % [patient.actions.size(), patient.outcomes.size()]))
	var buttons := HBoxContainer.new()
	body.add_child(buttons)
	buttons.add_child(Widgets.button("Apri", func() -> void: _show_patient.call_deferred(patient)))
	buttons.add_child(Widgets.button("Duplica", func() -> void:
		_add_patient_to_day.call_deferred(Store.clone_patient(patient))))
	_add_close_button(node, "Togli dalla giornata (il file del paziente resta)")
	return node


## Riporta i fili nella coda: si segue la catena partendo dal nodo Giornata.
func _sync_day() -> void:
	var queue: Array[PatientData] = []
	var current := _root_name
	var visited := {}
	while true:
		var following := ""
		for link in _graph.get_connection_list():
			if String(link["from_node"]) == current:
				following = String(link["to_node"])
		if following.is_empty() or visited.has(following):
			break
		visited[following] = true
		queue.append(_items[following] as PatientData)
		current = following
	var loose: Array = []
	for node_name in _items:
		if node_name != _root_name and not visited.has(node_name):
			loose.append(_items[node_name])
	_day.patients = queue
	_day.set_meta("editor_loose", loose)
	_changed()


# --- Vista paziente --------------------------------------------------------------

func _build_patient_view() -> void:
	var patient := _patient
	var node := _make_node(patient, "Paziente", Vector2(20.0, 40.0))
	_root_name = String(node.name)
	_port_row(node, "Azioni ▶", -1, PORT_ACTION)
	_port_row(node, "Voci di cartella ▶", -1, PORT_ENTRY)
	_port_row(node, "Esiti ▶", -1, PORT_OUTCOME)
	_port_row(node, "Predefinito (solo senza malattia) ▶", -1, PORT_OUTCOME)

	var body := _body(node)
	Widgets.row(body, "Id", Widgets.line(String(patient.id), func(v: String) -> void: _set_value(patient, "id", StringName(v))))
	Widgets.row(body, "Nome", Widgets.line(patient.display_name, func(v: String) -> void: _set_value(patient, "display_name", v)))
	Widgets.text_area(body, "Cosa racconta all'arrivo", patient.intro_text,
			func(v: String) -> void: _set_value(patient, "intro_text", v))

	var judge := Widgets.section(body, "Come giudica il medico", node)
	Widgets.row(judge, "Competenza", Widgets.number(patient.competence_weight, 0, 2, 0.05,
			func(v: float) -> void: _set_value(patient, "competence_weight", v)))
	Widgets.row(judge, "Compassione", Widgets.number(patient.compassion_weight, 0, 2, 0.05,
			func(v: float) -> void: _set_value(patient, "compassion_weight", v)))

	var clinical := Widgets.section(body, "Caso clinico", node, true)
	Widgets.row(clinical, "Malattia", Widgets.choice(_options(_catalog.diseases, "disease", "(solo narrativo)"),
			_current_id(patient.disease_id, patient.disease),
			func(v: String) -> void:
				patient.disease = null
				_set_value(patient, "disease_id", StringName(v))
				_rebuild.call_deferred()))
	var reported: Array = []
	for id in patient.reported_symptom_ids:
		reported.append(String(id))
	for tag in patient.reported_symptoms:
		reported.append(String(tag.id))
	Widgets.row(clinical, "Sintomi detti", Widgets.multi_choice(_options(_catalog.symptoms, "symptom"), reported,
			func(ids: Array) -> void:
				var none: Array[MedicalTagData] = []
				patient.reported_symptoms = none
				_set_value(patient, "reported_symptom_ids", Widgets.to_string_names(ids))))
	Widgets.row(clinical, "Allergene", Widgets.choice(_options(_catalog.allergens, "allergen", "(nessuno)"),
			_current_id(patient.allergen_id, patient.allergen),
			func(v: String) -> void:
				patient.allergen = null
				_set_value(patient, "allergen_id", StringName(v))))
	clinical.add_child(Widgets.check("Allergie scritte in cartella", patient.allergy_in_record,
			func(v: bool) -> void:
				_set_value(patient, "allergy_in_record", v)
				_rebuild.call_deferred()))
	Widgets.row(clinical, "Condizione", Widgets.choice(_options(_catalog.conditions, "condition", "(nessuna)"),
			_current_id(patient.condition_id, patient.condition),
			func(v: String) -> void:
				patient.condition = null
				_set_value(patient, "condition_id", StringName(v))))
	clinical.add_child(Widgets.check("Condizioni scritte in cartella", patient.condition_in_record,
			func(v: bool) -> void:
				_set_value(patient, "condition_in_record", v)
				_rebuild.call_deferred()))
	clinical.add_child(Widgets.check("Dilemma: nessuna cura sicura ammessa", patient.allow_no_safe_treatment,
			func(v: bool) -> void: _set_value(patient, "allow_no_safe_treatment", v)))

	var loose: Array = patient.get_meta("editor_loose", [])
	var entry_nodes := {}  # id voce -> nome del nodo
	var row := 0
	# Voci generate dal gioco: non si salvano, servono solo per collegarci un'azione.
	if patient.disease != null or patient.disease_id != &"":
		if not patient.allergy_in_record:
			entry_nodes[&"allergy"] = _make_automatic_entry(&"allergy", "Allergie", Vector2(420.0, 40.0 + 230.0 * row))
			row += 1
		if not patient.condition_in_record:
			entry_nodes[&"condition"] = _make_automatic_entry(&"condition", "Condizioni e terapie", Vector2(420.0, 40.0 + 230.0 * row))
			row += 1
	var all_record_entries: Array = []
	all_record_entries.append_array(patient.record_entries)
	all_record_entries.append_array(loose.filter(func(r: Resource) -> bool: return r is RecordEntry))
	for entry in all_record_entries:
		if entry == null:
			continue
		var entry_node := _make_entry_node(entry, Vector2(420.0, 40.0 + 230.0 * row))
		entry_nodes[entry.id] = String(entry_node.name)
		if patient.record_entries.has(entry):
			_graph.connect_node(_root_name, OUT_ENTRIES, entry_node.name, 0)
		row += 1

	row = 0
	var all_actions: Array = []
	all_actions.append_array(patient.actions)
	all_actions.append_array(loose.filter(func(r: Resource) -> bool: return r is ConsultationAction))
	for action in all_actions:
		if action == null:
			continue
		var action_node := _make_action_node(action, Vector2(800.0, 40.0 + 420.0 * row))
		if patient.actions.has(action):
			_graph.connect_node(_root_name, OUT_ACTIONS, action_node.name, 0)
		if action.record_entry_id != &"" and entry_nodes.has(action.record_entry_id):
			_graph.connect_node(entry_nodes[action.record_entry_id], 0, action_node.name, 1)
		row += 1

	var outcomes: Array = []
	outcomes.append_array(patient.outcomes)
	if patient.default_outcome != null:
		outcomes.append(patient.default_outcome)
	outcomes.append_array(loose.filter(func(r: Resource) -> bool: return r is OutcomeData))
	row = 0
	for outcome in outcomes:
		if outcome == null:
			continue
		var is_default: bool = outcome == patient.default_outcome
		var outcome_node := _make_outcome_node(outcome, Vector2(1180.0, 40.0 + 440.0 * row), is_default)
		if is_default:
			_graph.connect_node(_root_name, OUT_DEFAULT, outcome_node.name, 0)
		elif patient.outcomes.has(outcome):
			_graph.connect_node(_root_name, OUT_OUTCOMES, outcome_node.name, 0)
		row += 1


## Id da mostrare: quello salvato, oppure quello di un riferimento diretto già presente.
func _current_id(saved: StringName, direct: Resource) -> String:
	if saved == &"" and direct != null:
		return String(direct.get("id"))
	return String(saved)


func _make_entry_node(entry: RecordEntry, fallback: Vector2) -> GraphNode:
	var node := _make_node(entry, "Voce di cartella", fallback)
	var node_name := String(node.name)
	_port_row(node, "◀ paziente      recuperata da ▶", PORT_ENTRY, PORT_RECOVER)
	var body := _body(node)
	Widgets.row(body, "Id", Widgets.line(String(entry.id), func(v: String) -> void:
		entry.id = StringName(v)
		# Le azioni collegate seguono il nuovo id.
		for link in _graph.get_connection_list():
			if String(link["from_node"]) == node_name:
				_items[String(link["to_node"])].set("record_entry_id", entry.id)
		_changed()))
	Widgets.row(body, "Etichetta", Widgets.line(entry.label, func(v: String) -> void: _set_value(entry, "label", v)))
	Widgets.text_area(body, "Contenuto", entry.value, func(v: String) -> void: _set_value(entry, "value", v))
	body.add_child(Widgets.check("Mancante / illeggibile", entry.is_missing,
			func(v: bool) -> void: _set_value(entry, "is_missing", v)))
	_add_close_button(node, "Elimina")
	return node


func _make_automatic_entry(entry_id: StringName, title: String, fallback: Vector2) -> String:
	var entry := RecordEntry.new()
	entry.id = entry_id
	entry.is_missing = true
	entry.set_meta("automatic", true)
	var node := _make_node(entry, "Voce automatica: " + title, fallback)
	_port_row(node, "recuperata da ▶", -1, PORT_RECOVER)
	var body := _body(node)
	var info := Widgets.label("Senza fili il gioco crea la domanda da solo. Se colleghi una tua azione, la sostituisce.")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = Widgets.FIELD_WIDTH
	body.add_child(info)
	return String(node.name)


func _make_action_node(action: ConsultationAction, fallback: Vector2) -> GraphNode:
	var node := _make_node(action, "Azione", fallback)
	_port_row(node, "◀ paziente", PORT_ACTION)
	_port_row(node, "◀ recupera una voce", PORT_RECOVER)
	var body := _body(node)
	Widgets.row(body, "Tipo", Widgets.choice([[ConsultationAction.Kind.EXAM, "Esame"], [ConsultationAction.Kind.QUESTION, "Domanda"]],
			action.kind, func(v: int) -> void: _set_value(action, "kind", v)))
	Widgets.row(body, "Id", Widgets.line(String(action.id), func(v: String) -> void: _set_value(action, "id", StringName(v))))
	Widgets.row(body, "Etichetta", Widgets.line(action.label, func(v: String) -> void: _set_value(action, "label", v)))
	Widgets.text_area(body, "Risultato", action.result_text, func(v: String) -> void: _set_value(action, "result_text", v))
	Widgets.row(body, "Costo tempo", Widgets.number(action.time_cost, 0, 99, 1, func(v: float) -> void: _set_value(action, "time_cost", int(v))))
	Widgets.row(body, "Costo energia", Widgets.number(action.energy_cost, 0, 99, 1, func(v: float) -> void: _set_value(action, "energy_cost", int(v))))

	var revealed: Array = []
	for id in action.reveals_symptom_ids:
		revealed.append(String(id))
	for tag in action.reveals_symptoms:
		revealed.append(String(tag.id))
	Widgets.row(body, "Rivela sintomi", Widgets.multi_choice(_options(_catalog.symptoms, "symptom"), revealed,
			func(ids: Array) -> void:
				var none: Array[MedicalTagData] = []
				action.reveals_symptoms = none
				_set_value(action, "reveals_symptom_ids", Widgets.to_string_names(ids))))
	Widgets.row(body, "Competenza ±", Widgets.number(action.competence_delta, -99, 99, 1,
			func(v: float) -> void: _set_value(action, "competence_delta", int(v))))
	Widgets.row(body, "Compassione ±", Widgets.number(action.compassion_delta, -99, 99, 1,
			func(v: float) -> void: _set_value(action, "compassion_delta", int(v))))
	var conditions := Widgets.section(body, "Disponibile solo se", node)
	Widgets.row(conditions, "Giudizio", Widgets.choice([[ConsultationAction.OpinionGate.ANY, "sempre"],
			[ConsultationAction.OpinionGate.AT_LEAST, "almeno la soglia"], [ConsultationAction.OpinionGate.BELOW, "sotto la soglia"]],
			action.opinion_gate, func(v: int) -> void: _set_value(action, "opinion_gate", v)))
	Widgets.row(conditions, "Soglia", Widgets.number(action.opinion_threshold, -100, 100, 0.25,
			func(v: float) -> void: _set_value(action, "opinion_threshold", v)))
	Widgets.row(conditions, "Fatto noto", _picker(Registry.FACTS, String(action.requires_fact),
			func(v: String) -> void: _set_value(action, "requires_fact", StringName(v))))
	Widgets.row(conditions, "Flag attivo", _picker(Registry.FLAGS, String(action.requires_flag),
			func(v: String) -> void: _set_value(action, "requires_flag", StringName(v))))
	_add_effects(Widgets.section(body, "Effetti", node), action, node)
	_add_close_button(node, "Elimina")
	return node


## Opzioni [valore, nome] di "Si applica a" (le stesse usate dai messaggi di controllo).
func _applies_to_options() -> Array:
	var result: Array = []
	for value in OutcomeData.AppliesTo.values():
		result.append([value, OutcomeData.applies_to_name(value)])
	return result


func _make_outcome_node(outcome: OutcomeData, fallback: Vector2, is_default: bool) -> GraphNode:
	var node := _make_node(outcome, "Esito predefinito" if is_default else "Esito", fallback)
	_port_row(node, "◀ paziente", PORT_OUTCOME)
	var body := _body(node)
	# "Target" e "Treatment" si mostrano o nascondono: _sync_patient li ritrova per nome.
	var target := VBoxContainer.new()
	target.name = "Target"
	target.visible = not is_default
	body.add_child(target)
	var treatment := VBoxContainer.new()
	treatment.name = "Treatment"
	treatment.visible = not is_default and outcome.applies_to == OutcomeData.AppliesTo.TREATMENT
	body.add_child(treatment)
	Widgets.row(target, "Si applica a", Widgets.choice(_applies_to_options(), outcome.applies_to,
			func(v: int) -> void:
				_set_value(outcome, "applies_to", v)
				treatment.visible = v == OutcomeData.AppliesTo.TREATMENT
				node.reset_size()))
	Widgets.row(treatment, "Farmaco", Widgets.choice(_options(_catalog.medicines, "medicine", "(nessuna cura)"),
			String(outcome.medicine_id), func(v: String) -> void: _set_value(outcome, "medicine_id", StringName(v))))
	Widgets.row(treatment, "Dose", Widgets.choice([[MedicineData.Dose.LOW, "bassa"], [MedicineData.Dose.STANDARD, "standard"],
			[MedicineData.Dose.HIGH, "alta"]], outcome.dose, func(v: int) -> void: _set_value(outcome, "dose", v)))
	Widgets.text_area(body, "Cosa succede", outcome.narrative_text,
			func(v: String) -> void: _set_value(outcome, "narrative_text", v))
	Widgets.row(body, "Paziente", Widgets.choice([[OutcomeData.PatientStatus.IMPROVED, "migliora"],
			[OutcomeData.PatientStatus.STABLE, "stabile"], [OutcomeData.PatientStatus.WORSE, "peggiora"],
			[OutcomeData.PatientStatus.DEAD, "muore"]], outcome.patient_status,
			func(v: int) -> void: _set_value(outcome, "patient_status", v)))
	Widgets.row(body, "Competenza ±", Widgets.number(outcome.competence_delta, -99, 99, 1,
			func(v: float) -> void: _set_value(outcome, "competence_delta", int(v))))
	Widgets.row(body, "Compassione ±", Widgets.number(outcome.compassion_delta, -99, 99, 1,
			func(v: float) -> void: _set_value(outcome, "compassion_delta", int(v))))
	_add_effects(Widgets.section(body, "Effetti", node), outcome, node)
	_add_close_button(node, "Elimina")
	return node


## Fatti e flag: stessi campi per azioni ed esiti.
func _add_effects(parent: Control, resource: Resource, node: GraphNode) -> void:
	parent.add_child(Widgets.label("Impara fatti"))
	var fact_rows := VBoxContainer.new()
	parent.add_child(fact_rows)
	for fact in resource.get("facts_to_learn"):
		_add_fact_row(fact_rows, resource, node, String(fact))
	parent.add_child(Widgets.button("+ Fatto", func() -> void: _add_fact_row(fact_rows, resource, node, "")))

	parent.add_child(Widgets.label("Imposta flag"))
	var flag_rows := VBoxContainer.new()
	parent.add_child(flag_rows)
	var flags: Dictionary = resource.get("flags_to_set")
	for key in flags:
		_add_flag_row(flag_rows, resource, node, str(key), flags[key])
	parent.add_child(Widgets.button("+ Flag", func() -> void: _add_flag_row(flag_rows, resource, node, "", true)))


## Ogni riga ricorda il proprio valore nei metadati; la Resource si riscrive da tutte le righe.
func _add_fact_row(rows: VBoxContainer, resource: Resource, node: GraphNode, fact: String) -> void:
	var line := HBoxContainer.new()
	line.set_meta("key", fact)
	rows.add_child(line)
	var picker := _picker(Registry.FACTS, fact, func(v: String) -> void:
		line.set_meta("key", v)
		_write_facts(rows, resource))
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(picker)
	line.add_child(Widgets.button("×", func() -> void:
		rows.remove_child(line)
		line.queue_free()
		_write_facts(rows, resource)
		node.reset_size()))


func _write_facts(rows: VBoxContainer, resource: Resource) -> void:
	var facts: Array[StringName] = []
	for line in rows.get_children():
		var key := StringName(str(line.get_meta("key")))
		if key != &"" and not facts.has(key):
			facts.append(key)
	_set_value(resource, "facts_to_learn", facts)


func _add_flag_row(rows: VBoxContainer, resource: Resource, node: GraphNode, flag: String, value: Variant) -> void:
	var line := HBoxContainer.new()
	line.set_meta("key", flag)
	line.set_meta("value", value)
	rows.add_child(line)
	var picker := _picker(Registry.FLAGS, flag, func(v: String) -> void:
		line.set_meta("key", v)
		_write_flags(rows, resource))
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(picker)

	var kinds: Array = [["true", "vero"], ["false", "falso"], ["number", "numero"]]
	var kind := "number"
	if value is bool:
		kind = "true" if value else "false"
	elif not value is int:
		kind = "other"
		kinds.append(["other", str(value)])  # valore scritto a mano: lo conserviamo
	var number := Widgets.number(value if value is int else 1, -9999, 9999, 1, func(v: float) -> void:
		line.set_meta("value", int(v))
		_write_flags(rows, resource))
	number.visible = kind == "number"
	line.add_child(Widgets.choice(kinds, kind, func(v: String) -> void:
		number.visible = v == "number"
		if v == "number":
			line.set_meta("value", int(number.value))
		elif v == "other":
			line.set_meta("value", value)
		else:
			line.set_meta("value", v == "true")
		_write_flags(rows, resource)
		node.reset_size()))
	line.add_child(number)
	line.add_child(Widgets.button("×", func() -> void:
		rows.remove_child(line)
		line.queue_free()
		_write_flags(rows, resource)
		node.reset_size()))


func _write_flags(rows: VBoxContainer, resource: Resource) -> void:
	var flags := {}
	for line in rows.get_children():
		var key := str(line.get_meta("key"))
		if not key.is_empty():
			flags[key] = line.get_meta("value")
	_set_value(resource, "flags_to_set", flags)


# --- Registro di fatti e flag ----------------------------------------------------

func _picker(section: String, current: String, on_picked: Callable) -> MenuButton:
	return Widgets.name_picker(current, _names_for.bind(section), on_picked, _ask_new_name.bind(section))


func _names_for(section: String) -> Dictionary:
	var result := Registry.entries(section)
	if section == Registry.FLAGS:
		var patient_ids: Array = []
		for patient in _day_patients_and_loose():
			patient_ids.append(patient.id)
		for flag in Registry.automatic_flags(patient_ids):
			result[flag] = "Creato dal gioco"
	return result


func _ask_new_name(on_added: Callable, section: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "Nuovo flag" if section == Registry.FLAGS else "Nuovo fatto"
	dialog.dialog_hide_on_ok = false  # resta aperta se il nome non è valido
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420.0
	dialog.add_child(box)
	var key_field := LineEdit.new()
	key_field.placeholder_text = "world.acqua_contaminata" if section == Registry.FLAGS else "acqua_amara"
	box.add_child(key_field)
	var description := LineEdit.new()
	description.placeholder_text = "Descrizione"
	box.add_child(description)
	var warning := Widgets.label("")
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(warning)
	dialog.confirmed.connect(func() -> void:
		var key := key_field.text.strip_edges()
		var problem := Registry.name_problem(section, key)
		if not problem.is_empty():
			warning.text = problem
			return
		if not Registry.add({section: {key: description.text.strip_edges()}}):
			warning.text = "Salvataggio fallito: guarda il pannello Output."
			return
		EditorInterface.get_resource_filesystem().scan()
		on_added.call(key)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()
	key_field.grab_focus()


func _import_names() -> void:
	var found := {Registry.FACTS: {}, Registry.FLAGS: {}}
	var patients: Array = []
	for path in Store.list_files(Store.PATIENTS_DIR):
		patients.append(load(path))
	if _day != null:
		patients.append_array(_day_patients_and_loose())  # include le modifiche non salvate
	for patient in patients:
		var used := Validator.used_names(patient)
		for section in used:
			for key in used[section]:
				if not Registry.is_known(section, key):
					found[section][key] = ""
	var count: int = found[Registry.FACTS].size() + found[Registry.FLAGS].size()
	if count > 0 and not Registry.add(found):
		_status.text = "Importazione fallita: guarda il pannello Output."
		return
	_status.text = "Nomi importati: %d" % count
	_check_timer.start()


## Riporta nel paziente ciò che è collegato; l'ordine è quello verticale sul grafo.
func _sync_patient() -> void:
	if _patient == null:
		return
	var port_of := {}  # nome nodo -> porta del paziente a cui è collegato
	for link in _graph.get_connection_list():
		if String(link["from_node"]) == _root_name:
			port_of[String(link["to_node"])] = int(link["from_port"])

	var node_names: Array = _items.keys()
	node_names.erase(_root_name)
	node_names.sort_custom(func(a: String, b: String) -> bool:
		var first: Vector2 = _items[a].get_meta("graph_pos")
		var second: Vector2 = _items[b].get_meta("graph_pos")
		return first.y < second.y if first.y != second.y else first.x < second.x)

	var actions: Array[ConsultationAction] = []
	var entries: Array[RecordEntry] = []
	var outcomes: Array[OutcomeData] = []
	var default_outcome: OutcomeData = null
	var loose: Array = []
	for node_name in node_names:
		var item: Resource = _items[node_name]
		if item.has_meta("automatic"):
			continue
		var port: int = port_of.get(node_name, -1)
		if item is OutcomeData:
			var node := _graph.get_node(NodePath(node_name)) as GraphNode
			node.title = "Esito predefinito" if port == OUT_DEFAULT else "Esito"
			var target := node.find_child("Target", true, false) as Control
			var treatment := node.find_child("Treatment", true, false) as Control
			var is_default := port == OUT_DEFAULT
			target.visible = not is_default
			treatment.visible = not is_default and (item as OutcomeData).applies_to == OutcomeData.AppliesTo.TREATMENT
			node.reset_size()
		if port < 0:
			loose.append(item)
		elif item is ConsultationAction:
			actions.append(item)
		elif item is RecordEntry:
			entries.append(item)
		elif port == OUT_DEFAULT:
			default_outcome = item as OutcomeData
		else:
			outcomes.append(item)
	_patient.actions = actions
	_patient.record_entries = entries
	_patient.outcomes = outcomes
	_patient.default_outcome = default_outcome
	_patient.set_meta("editor_loose", loose)
	_changed()


# --- Creazione, collegamento, eliminazione ---------------------------------------

## Posizione libera sotto i nodi dello stesso tipo.
func _free_position(x: float, matches: Callable) -> Vector2:
	var y := 40.0
	for node_name in _items:
		if matches.call(_items[node_name]):
			var node := _graph.get_node(NodePath(node_name)) as GraphNode
			x = node.position_offset.x
			y = maxf(y, node.position_offset.y + node.size.y + 30.0)
	return Vector2(x, y)


func _unused_id(prefix: String, items: Array) -> StringName:
	var index := 1
	while items.any(func(r: Resource) -> bool: return str(r.get("id")) == "%s_%d" % [prefix, index]):
		index += 1
	return StringName("%s_%d" % [prefix, index])


func _add_action(kind: ConsultationAction.Kind) -> void:
	if _patient == null:
		return
	var action := ConsultationAction.new()
	action.kind = kind
	action.id = _unused_id("esame" if kind == ConsultationAction.Kind.EXAM else "domanda", _items.values())
	var node := _make_action_node(action, _free_position(800.0, func(r: Resource) -> bool: return r is ConsultationAction))
	_graph.connect_node(_root_name, OUT_ACTIONS, node.name, 0)
	_sync_patient()


func _add_entry() -> void:
	if _patient == null:
		return
	var entry := RecordEntry.new()
	entry.id = _unused_id("voce", _items.values())
	var node := _make_entry_node(entry, _free_position(420.0, func(r: Resource) -> bool: return r is RecordEntry))
	_graph.connect_node(_root_name, OUT_ENTRIES, node.name, 0)
	_sync_patient()


func _add_outcome(port: int) -> void:
	if _patient == null:
		return
	if port == OUT_DEFAULT and _patient.default_outcome != null:
		_status.text = "C'è già un esito predefinito."
		return
	if port == OUT_DEFAULT and (_patient.disease != null or _patient.disease_id != &""):
		_status.text = "Con una malattia l'esito predefinito è ignorato: usa + Esito e scegli 'Si applica a'."
		return
	var outcome := OutcomeData.new()
	var node := _make_outcome_node(outcome, _free_position(1180.0, func(r: Resource) -> bool: return r is OutcomeData),
			port == OUT_DEFAULT)
	_graph.connect_node(_root_name, port, node.name, 0)
	_sync_patient()


func _disconnect_where(matches: Callable) -> void:
	for link in _graph.get_connection_list():
		if matches.call(link):
			_graph.disconnect_node(link["from_node"], link["from_port"], link["to_node"], link["to_port"])
			var source: Resource = _items.get(String(link["from_node"]))
			if source is RecordEntry:
				_items[String(link["to_node"])].set("record_entry_id", &"")


func _on_connection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	if from_node == to_node:
		return
	if _patient == null:
		# La coda è una catena: un solo successivo, un solo precedente, niente anelli.
		var current := String(to_node)
		for step in _items.size():
			for link in _graph.get_connection_list():
				if String(link["from_node"]) == current:
					current = String(link["to_node"])
					break
			if current == String(from_node):
				_status.text = "Collegamento rifiutato: creerebbe un anello."
				return
		_disconnect_where(func(l: Dictionary) -> bool: return l["from_node"] == from_node or l["to_node"] == to_node)
		_graph.connect_node(from_node, from_port, to_node, to_port)
		_sync_day()
		return

	# Ogni ingresso ha un solo filo; c'è un solo esito predefinito.
	var new_default := String(from_node) == _root_name and from_port == OUT_DEFAULT
	_disconnect_where(func(l: Dictionary) -> bool:
		var same_input: bool = l["to_node"] == to_node and l["to_port"] == to_port
		var old_default: bool = new_default and l["from_node"] == from_node and l["from_port"] == from_port
		return same_input or old_default)
	_graph.connect_node(from_node, from_port, to_node, to_port)
	var source: Resource = _items[String(from_node)]
	if source is RecordEntry:
		var entry := source as RecordEntry
		_items[String(to_node)].set("record_entry_id", entry.id)
		if not entry.is_missing:
			entry.is_missing = true
			_changed()
			_rebuild.call_deferred()  # aggiorna la casella "Mancante"
			return
	_sync_patient()


func _on_disconnection_request(from_node: StringName, from_port: int, to_node: StringName, to_port: int) -> void:
	_disconnect_where(func(l: Dictionary) -> bool:
		var same_source: bool = l["from_node"] == from_node and l["from_port"] == from_port
		var same_target: bool = l["to_node"] == to_node and l["to_port"] == to_port
		return same_source and same_target)
	if _patient == null:
		_sync_day()
	else:
		_sync_patient()


func _on_delete_nodes_request(nodes: Array[StringName]) -> void:
	var node_names: Array = []
	for node_name in nodes:
		node_names.append(String(node_name))
	_delete_nodes(node_names)


## Il nodo radice (Giornata o Paziente) non si elimina. Nella vista giornata il
## paziente viene solo tolto dalla coda: il suo file resta su disco.
func _delete_nodes(node_names: Array) -> void:
	var removed := false
	for node_name in node_names:
		if node_name == _root_name or not _items.has(node_name) or _items[node_name].has_meta("automatic"):
			continue
		var previous: Array = []
		var following: Array = []
		for link in _graph.get_connection_list():
			if String(link["to_node"]) == node_name:
				previous.append(link["from_node"])
			if String(link["from_node"]) == node_name:
				following.append(link["to_node"])
		_disconnect_where(func(l: Dictionary) -> bool:
			return String(l["from_node"]) == node_name or String(l["to_node"]) == node_name)
		if _patient == null:
			Store.save(_items[node_name])
			if not previous.is_empty() and not following.is_empty():
				_graph.connect_node(previous[0], 0, following[0], 0)  # richiude la catena
		var node := _graph.get_node(NodePath(node_name))
		_graph.remove_child(node)
		node.queue_free()
		_items.erase(node_name)
		removed = true
	if not removed:
		return
	if _patient == null:
		_sync_day()
	else:
		_sync_patient()


func _duplicate_selected() -> void:
	# Si raccolgono le Resource, non i nomi dei nodi: aggiungere un paziente ricrea il grafo.
	var selected: Array = []
	for node_name in _items:
		var node := _graph.get_node(NodePath(node_name)) as GraphNode
		if node.selected and node_name != _root_name and not _items[node_name].has_meta("automatic"):
			selected.append(_items[node_name])
	if selected.is_empty():
		return

	if _patient == null:
		for original in selected:
			_add_patient_to_day(Store.clone_patient(original))
		return

	# Le copie restano collegate al paziente; la copia di un predefinito diventa un esito normale.
	var actions: Array[ConsultationAction] = _patient.actions.duplicate()
	var entries: Array[RecordEntry] = _patient.record_entries.duplicate()
	var outcomes: Array[OutcomeData] = _patient.outcomes.duplicate()
	var known: Array = _items.values()
	for original: Resource in selected:
		var copy := Store.clone_item(original)
		copy.set_meta("graph_pos", (original.get_meta("graph_pos") as Vector2) + Vector2(40.0, 60.0))
		if copy is ConsultationAction:
			var action := copy as ConsultationAction
			action.id = _unused_id(String(action.id), known)
			action.record_entry_id = &""
			actions.append(action)
		elif copy is RecordEntry:
			var entry := copy as RecordEntry
			entry.id = _unused_id(String(entry.id), known)
			entries.append(entry)
		else:
			outcomes.append(copy as OutcomeData)
		known.append(copy)
	_patient.actions = actions
	_patient.record_entries = entries
	_patient.outcomes = outcomes
	_changed()
	_rebuild()


# --- Salvataggio e controlli -----------------------------------------------------

func _mark_dirty() -> void:
	_dirty = true
	_update_status()


func _changed() -> void:
	_mark_dirty()
	_check_timer.start()


func _update_status() -> void:
	if _day == null:
		_status.text = "Crea una giornata per iniziare."
		return
	var where := _day.display_name
	if _patient != null:
		where += " › " + _patient.display_name
	_status.text = where + ("  (modifiche non salvate)" if _dirty else "")


func _save() -> void:
	if _day == null:
		return
	var ok := true
	for patient in _day_patients_and_loose():
		ok = Store.save(patient) and ok
	ok = Store.save(_day) and ok
	_dirty = not ok
	_update_status()
	if not ok:
		_status.text = "Salvataggio fallito: guarda il pannello Output."


func _run_checks() -> void:
	if _day == null or _catalog == null:
		_problems.text = ""
		return
	var found := PackedStringArray()
	if _patient == null:
		found = Validator.check_day(_day, _catalog, _names)
	else:
		found = Validator.check_patient(_patient, _day, _catalog, _names)
	_problems.text = "Nessun problema." if found.is_empty() else "• " + "\n\n• ".join(found)
