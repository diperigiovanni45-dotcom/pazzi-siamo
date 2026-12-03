class_name ConsultationUi
extends CanvasLayer
## Interfaccia GREZZA del consulto, costruita interamente da codice: nessun nodo
## da creare a mano, basta aggiungere un CanvasLayer con questo script.
## Quando l'API sarà stabile la sostituiremo con una scena disegnata, mantenendo
## gli stessi metodi pubblici (open, set_reference_available) e gli stessi segnali.
##
## Solo presentazione: legge lo stato da ConsultationSession e chiama i suoi metodi.
## NON tocca Input.mouse_mode (lo gestisce FirstPersonController tramite il focus).
## Ogni testo mostrato passa da Loc.text(): può essere testo semplice o una chiave.

signal closed
## Il giocatore vuole consultare il prontuario (la gestione spetta a chi ascolta).
signal reference_requested

const PANEL_WIDTH := 480.0

var _session: ConsultationSession
var _medicines: Array[MedicineData] = []

var _title: Label
var _budget: Label
var _intro: Label
var _symptoms: Label
var _reference_button: Button
var _record_title: Label
var _record_box: VBoxContainer
var _actions_section: VBoxContainer
var _actions_title: Label
var _actions_list: VBoxContainer
var _log: Label
var _treatment_section: VBoxContainer
var _treatment_title: Label
var _medicine_option: OptionButton
var _dose_option: OptionButton
var _treat_button: Button
var _dismiss_button: Button
var _continue_button: Button


func _ready() -> void:
	_build_layout()
	hide()


## Mostra o nasconde il pulsante del prontuario (nascosto se non c'è un visualizzatore).
func set_reference_available(available: bool) -> void:
	_reference_button.visible = available


## Apre l'interfaccia per un consulto. `medicines` è l'elenco dei farmaci esistenti
## (le quantità si leggono da GameState); vengono mostrati in ordine alfabetico.
func open(session: ConsultationSession, medicines: Array[MedicineData]) -> void:
	_session = session
	_medicines = medicines.duplicate()
	_medicines.sort_custom(_compare_medicines)
	_session.action_performed.connect(_on_action_performed)
	_session.treatment_applied.connect(_on_treatment_applied)

	_apply_static_texts()
	_title.text = Loc.text(session.patient.display_name)
	_intro.text = Loc.text(session.patient.intro_text)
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

	_title = _make_label()
	_title.add_theme_font_size_override("font_size", 24)
	root.add_child(_title)
	_budget = _make_label()
	root.add_child(_budget)
	_intro = _make_label()
	root.add_child(_intro)
	_symptoms = _make_label()
	root.add_child(_symptoms)
	_reference_button = Button.new()
	_reference_button.pressed.connect(func() -> void: reference_requested.emit())
	root.add_child(_reference_button)

	root.add_child(HSeparator.new())
	_record_title = _make_label()
	root.add_child(_record_title)
	_record_box = VBoxContainer.new()
	root.add_child(_record_box)

	root.add_child(HSeparator.new())
	_actions_section = VBoxContainer.new()
	_actions_title = _make_label()
	_actions_section.add_child(_actions_title)
	_actions_list = VBoxContainer.new()
	_actions_section.add_child(_actions_list)
	root.add_child(_actions_section)

	_log = _make_label()
	root.add_child(_log)

	root.add_child(HSeparator.new())
	_treatment_section = VBoxContainer.new()
	_treatment_section.add_theme_constant_override("separation", 6)
	_treatment_title = _make_label()
	_treatment_section.add_child(_treatment_title)
	_medicine_option = OptionButton.new()
	_medicine_option.item_selected.connect(_on_selection_changed)
	_treatment_section.add_child(_medicine_option)
	_dose_option = OptionButton.new()
	_dose_option.item_selected.connect(_on_selection_changed)
	_treatment_section.add_child(_dose_option)
	_treat_button = Button.new()
	_treat_button.pressed.connect(_on_treat_pressed)
	_treatment_section.add_child(_treat_button)
	_dismiss_button = Button.new()
	_dismiss_button.pressed.connect(_on_dismiss_pressed)
	_treatment_section.add_child(_dismiss_button)
	root.add_child(_treatment_section)

	_continue_button = Button.new()
	_continue_button.pressed.connect(_on_continue_pressed)
	root.add_child(_continue_button)


func _make_label(text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## Testi fissi, riapplicati a ogni apertura: seguono quindi la lingua corrente.
func _apply_static_texts() -> void:
	_reference_button.text = Loc.text("ui.reference")
	_record_title.text = Loc.text("ui.record_title")
	_actions_title.text = Loc.text("ui.actions_title")
	_treatment_title.text = Loc.text("ui.treatment_title")
	_treat_button.text = Loc.text("ui.administer")
	_dismiss_button.text = Loc.text("ui.dismiss")
	_continue_button.text = Loc.text("ui.continue")

	_dose_option.clear()
	_dose_option.add_item(Loc.text("ui.dose_low") % MedicineData.units_for(MedicineData.Dose.LOW), MedicineData.Dose.LOW)
	_dose_option.add_item(Loc.text("ui.dose_standard") % MedicineData.units_for(MedicineData.Dose.STANDARD), MedicineData.Dose.STANDARD)
	_dose_option.add_item(Loc.text("ui.dose_high") % MedicineData.units_for(MedicineData.Dose.HIGH), MedicineData.Dose.HIGH)
	_dose_option.select(1)


# --- Aggiornamento -------------------------------------------------------------

func _refresh() -> void:
	_budget.text = Loc.text("ui.budget") % [_session.time_left, _session.energy_left]

	var symptom_names := PackedStringArray()
	for symptom in _session.get_known_symptoms():
		symptom_names.append(Loc.text(symptom.display_name))
	_symptoms.visible = _session.patient.disease != null
	_symptoms.text = Loc.text("ui.known_symptoms") % (", ".join(symptom_names) if not symptom_names.is_empty() else Loc.text("ui.none"))

	_clear(_record_box)
	for entry in _session.get_record_entries():
		var value := Loc.text("ui.illegible") if _session.is_entry_missing(entry) else Loc.text(entry.value)
		_record_box.add_child(_make_label("%s: %s" % [Loc.text(entry.label), value]))

	_clear(_actions_list)
	var actions := _session.get_available_actions()
	if actions.is_empty():
		_actions_list.add_child(_make_label(Loc.text("ui.nothing_more")))
	for action in actions:
		var kind_key := "ui.kind_exam" if action.kind == ConsultationAction.Kind.EXAM else "ui.kind_question"
		var button := Button.new()
		button.text = "[%s] %s  (%s)" % [Loc.text(kind_key), Loc.text(action.label), _cost_text(action)]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = not _session.can_perform(action)
		button.pressed.connect(_on_action_pressed.bind(action.id))
		_actions_list.add_child(button)

	_refresh_treat_button()


func _refresh_treat_button() -> void:
	var medicine := _selected_medicine()
	_treat_button.disabled = medicine == null or not _session.can_treat(medicine, _selected_dose())


func _fill_medicine_options() -> void:
	_medicine_option.clear()
	for medicine in _medicines:
		_medicine_option.add_item("%s (x%d)" % [Loc.text(medicine.display_name), GameState.get_item_count(medicine.id)])
	if _medicine_option.item_count > 0:
		_medicine_option.select(0)


func _selected_medicine() -> MedicineData:
	var index := _medicine_option.selected
	if index < 0 or index >= _medicines.size():
		return null
	return _medicines[index]


func _selected_dose() -> MedicineData.Dose:
	return _dose_option.get_selected_id() as MedicineData.Dose


func _cost_text(action: ConsultationAction) -> String:
	var parts := PackedStringArray()
	if action.time_cost > 0:
		parts.append(Loc.text("ui.cost_time") % action.time_cost)
	if action.energy_cost > 0:
		parts.append(Loc.text("ui.cost_energy") % action.energy_cost)
	return Loc.text("ui.cost_free") if parts.is_empty() else ", ".join(parts)


func _compare_medicines(a: MedicineData, b: MedicineData) -> bool:
	return Loc.text(a.display_name).naturalnocasecmp_to(Loc.text(b.display_name)) < 0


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
	_append_log("%s\n%s" % [Loc.text(action.label), Loc.text(result_text)])


func _on_selection_changed(_index: int) -> void:
	_refresh_treat_button()


func _on_treat_pressed() -> void:
	_session.treat(_selected_medicine(), _selected_dose())


func _on_dismiss_pressed() -> void:
	_session.treat(null, MedicineData.Dose.STANDARD)


func _on_treatment_applied(outcome: OutcomeData) -> void:
	_append_log(Loc.text(outcome.narrative_text))
	_actions_section.hide()
	_treatment_section.hide()
	_continue_button.show()


func _on_continue_pressed() -> void:
	_session.action_performed.disconnect(_on_action_performed)
	_session.treatment_applied.disconnect(_on_treatment_applied)
	_session = null
	hide()
	closed.emit()
