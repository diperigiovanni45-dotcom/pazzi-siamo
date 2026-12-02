class_name ConsultationUi
extends CanvasLayer
## Interfaccia GREZZA del consulto, costruita interamente da codice: nessun nodo
## da creare a mano, basta aggiungere un CanvasLayer con questo script.
## Quando l'API sarà stabile la sostituiremo con una scena disegnata, mantenendo
## gli stessi metodi pubblici (open) e lo stesso segnale (closed).
##
## Solo presentazione: legge lo stato da ConsultationSession e chiama i suoi metodi.
## NON tocca Input.mouse_mode (lo gestisce FirstPersonController tramite il focus).

signal closed

const PANEL_WIDTH := 480.0

var _session: ConsultationSession
var _medicines: Array[MedicineData] = []

var _title: Label
var _budget: Label
var _intro: Label
var _record_box: VBoxContainer
var _actions_section: VBoxContainer
var _actions_list: VBoxContainer
var _log: Label
var _treatment_section: VBoxContainer
var _medicine_option: OptionButton
var _dose_option: OptionButton
var _treat_button: Button
var _continue_button: Button


func _ready() -> void:
	_build_layout()
	hide()


## Apre l'interfaccia per un consulto. `medicines` è l'elenco dei medicinali che esistono
## nel gioco (le quantità si leggono da GameState).
func open(session: ConsultationSession, medicines: Array[MedicineData]) -> void:
	_session = session
	_medicines = medicines
	_session.action_performed.connect(_on_action_performed)
	_session.treatment_applied.connect(_on_treatment_applied)

	_title.text = session.patient.display_name
	_intro.text = session.patient.intro_text
	_log.text = ""
	_actions_section.show()
	_treatment_section.show()
	_continue_button.hide()
	_fill_medicine_options()
	_refresh()
	show()


# --- Costruzione del layout ----------------------------------------------------

func _build_layout() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_WIDTH
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 16)
	panel.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	scroll.add_child(root)

	_title = _make_label("")
	_title.add_theme_font_size_override("font_size", 24)
	root.add_child(_title)
	_budget = _make_label("")
	root.add_child(_budget)
	_intro = _make_label("")
	root.add_child(_intro)

	root.add_child(HSeparator.new())
	root.add_child(_make_label("CARTELLA CLINICA"))
	_record_box = VBoxContainer.new()
	root.add_child(_record_box)

	root.add_child(HSeparator.new())
	_actions_section = VBoxContainer.new()
	_actions_section.add_child(_make_label("ESAMI E DOMANDE"))
	_actions_list = VBoxContainer.new()
	_actions_section.add_child(_actions_list)
	root.add_child(_actions_section)

	_log = _make_label("")
	root.add_child(_log)

	root.add_child(HSeparator.new())
	_treatment_section = VBoxContainer.new()
	_treatment_section.add_theme_constant_override("separation", 6)
	_treatment_section.add_child(_make_label("TRATTAMENTO"))
	_medicine_option = OptionButton.new()
	_medicine_option.item_selected.connect(_on_selection_changed)
	_treatment_section.add_child(_medicine_option)
	_dose_option = OptionButton.new()
	_dose_option.add_item("Dose bassa (%d unità)" % MedicineData.units_for(MedicineData.Dose.LOW), MedicineData.Dose.LOW)
	_dose_option.add_item("Dose standard (%d unità)" % MedicineData.units_for(MedicineData.Dose.STANDARD), MedicineData.Dose.STANDARD)
	_dose_option.add_item("Dose alta (%d unità)" % MedicineData.units_for(MedicineData.Dose.HIGH), MedicineData.Dose.HIGH)
	_dose_option.select(1)
	_dose_option.item_selected.connect(_on_selection_changed)
	_treatment_section.add_child(_dose_option)
	_treat_button = Button.new()
	_treat_button.text = "Somministra"
	_treat_button.pressed.connect(_on_treat_pressed)
	_treatment_section.add_child(_treat_button)
	var dismiss_button := Button.new()
	dismiss_button.text = "Congeda senza cura"
	dismiss_button.pressed.connect(_on_dismiss_pressed)
	_treatment_section.add_child(dismiss_button)
	root.add_child(_treatment_section)

	_continue_button = Button.new()
	_continue_button.text = "Continua"
	_continue_button.pressed.connect(_on_continue_pressed)
	root.add_child(_continue_button)


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


# --- Aggiornamento -------------------------------------------------------------

func _refresh() -> void:
	_budget.text = "Tempo: %d    Energia: %d" % [_session.time_left, _session.energy_left]

	_clear(_record_box)
	for entry in _session.patient.record_entries:
		if entry == null:
			continue
		var value := "[illeggibile]" if _session.is_entry_missing(entry) else entry.value
		_record_box.add_child(_make_label("%s: %s" % [entry.label, value]))

	_clear(_actions_list)
	var actions := _session.get_available_actions()
	if actions.is_empty():
		_actions_list.add_child(_make_label("(Nient'altro da chiedere o controllare.)"))
	for action in actions:
		var kind_text := "Esame" if action.kind == ConsultationAction.Kind.EXAM else "Domanda"
		var button := Button.new()
		button.text = "[%s] %s  (%s)" % [kind_text, action.label, _cost_text(action)]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = not _session.can_perform(action)
		button.pressed.connect(_on_action_pressed.bind(action.id))
		_actions_list.add_child(button)

	_refresh_treat_button()


func _refresh_treat_button() -> void:
	var medicine_id := _selected_medicine_id()
	_treat_button.disabled = medicine_id == &"" or not _session.can_treat(medicine_id, _selected_dose())


func _fill_medicine_options() -> void:
	_medicine_option.clear()
	for medicine in _medicines:
		_medicine_option.add_item("%s (x%d)" % [medicine.display_name, GameState.get_item_count(medicine.id)])
		_medicine_option.set_item_metadata(_medicine_option.item_count - 1, medicine.id)
	if _medicine_option.item_count > 0:
		_medicine_option.select(0)


func _selected_medicine_id() -> StringName:
	if _medicine_option.item_count == 0 or _medicine_option.selected < 0:
		return &""
	return StringName(_medicine_option.get_item_metadata(_medicine_option.selected))


func _selected_dose() -> MedicineData.Dose:
	return _dose_option.get_selected_id() as MedicineData.Dose


func _cost_text(action: ConsultationAction) -> String:
	var parts := PackedStringArray()
	if action.time_cost > 0:
		parts.append("tempo %d" % action.time_cost)
	if action.energy_cost > 0:
		parts.append("energia %d" % action.energy_cost)
	return "gratis" if parts.is_empty() else ", ".join(parts)


func _clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _append_log(text: String) -> void:
	_log.text = text if _log.text.is_empty() else _log.text + "\n\n" + text


# --- Eventi --------------------------------------------------------------------

func _on_action_pressed(action_id: StringName) -> void:
	_session.perform_action(action_id)
	_refresh()


func _on_action_performed(action: ConsultationAction, result_text: String) -> void:
	_append_log("%s\n%s" % [action.label, result_text])


func _on_selection_changed(_index: int) -> void:
	_refresh_treat_button()


func _on_treat_pressed() -> void:
	_session.treat(_selected_medicine_id(), _selected_dose())


func _on_dismiss_pressed() -> void:
	_session.treat(&"", MedicineData.Dose.STANDARD)


func _on_treatment_applied(outcome: OutcomeData) -> void:
	_append_log(outcome.narrative_text)
	_actions_section.hide()
	_treatment_section.hide()
	_continue_button.show()


func _on_continue_pressed() -> void:
	_session.action_performed.disconnect(_on_action_performed)
	_session.treatment_applied.disconnect(_on_treatment_applied)
	_session = null
	hide()
	closed.emit()
