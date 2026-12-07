class_name ConsultationSession
extends RefCounted
## Logica di UN consulto, senza nodi né grafica. La UI e la scena 3D ascoltano
## i segnali e chiamano i metodi pubblici; qui non c'è nulla di visivo.
##
## Flusso: get_available_actions() -> perform_action() (0..n volte) -> treat().
##
## Esito del trattamento, in ordine di precedenza (vince il primo che si applica):
##   1. un esito del paziente per quel farmaco preciso e quella dose;
##   2. un esito del paziente per la CATEGORIA (corretto, dose sbagliata, farmaco non
##      adatto, reazione avversa, nessuna cura): solo pazienti con una malattia, più
##      "nessuna cura" per tutti;
##   3. l'esito generico delle regole (TreatmentEvaluator + TreatmentRulesData),
##      solo per pazienti con una malattia;
##   4. `default_outcome` del paziente (pensato per i pazienti senza malattia).
##
## Per i pazienti con una malattia, cartella ("Allergie", "Condizioni e terapie") e
## relative domande sono GENERATE da PatientData: nessun testo da scrivere a mano.
## Una voce presente in cartella non genera nessuna domanda.
##
## Il budget di tempo/energia è del giorno: chi crea la sessione passa i valori
## residui e, a consulto finito, rilegge time_left/energy_left.
##
## Effetti su GameState: le azioni scrivono subito fatti e flag; treat() scrive
## reputazione, stato del paziente e scorte. Il salvataggio avviene solo a fine
## capitolo, quindi uno stato a metà consulto non viene mai persistito.

signal budget_changed(time_left: int, energy_left: int)
signal action_performed(action: ConsultationAction, result_text: String)
signal record_entry_revealed(entry: RecordEntry)
signal treatment_applied(outcome: OutcomeData)

const COMPETENCE_FLAG: StringName = &"doctor.competence"
const COMPASSION_FLAG: StringName = &"doctor.compassion"

var patient: PatientData
var rules: TreatmentRulesData
var time_left: int
var energy_left: int
## Giudizio del paziente sul medico, calcolato UNA volta all'inizio:
## la reputazione "precede" il medico, e il consulto stesso non la cambia a metà.
var opinion: float = 0.0
var is_finished: bool = false
var outcome: OutcomeData = null

# Contenuto effettivo del consulto: quello scritto a mano più quello generato.
# Le Resource del paziente non vengono MAI modificate (sono condivise e in cache).
var _record_entries: Array[RecordEntry] = []
var _actions: Array[ConsultationAction] = []
var _known_symptoms: Array[MedicalTagData] = []
var _done_actions: Dictionary = {}      # id azione -> true
var _revealed_entries: Dictionary = {}  # id voce -> true


func _init(p_patient: PatientData, p_time_left: int, p_energy_left: int, p_rules: TreatmentRulesData = null) -> void:
	patient = CatalogLinker.resolve(p_patient)
	rules = p_rules
	time_left = p_time_left
	energy_left = p_energy_left

	var competence: int = int(GameState.get_flag(COMPETENCE_FLAG, 0))
	var compassion: int = int(GameState.get_flag(COMPASSION_FLAG, 0))
	opinion = competence * patient.competence_weight + compassion * patient.compassion_weight

	_build_content()

	if OS.is_debug_build():
		for problem in patient.get_validation_errors():
			push_warning("PatientData '%s': %s" % [patient.id, problem])
		for problem in TreatmentEvaluator.get_case_problems(patient):
			push_warning("PatientData '%s': %s" % [patient.id, problem])


# --- Cartella, sintomi e azioni ------------------------------------------------

func get_record_entries() -> Array[RecordEntry]:
	return _record_entries


func get_known_symptoms() -> Array[MedicalTagData]:
	return _known_symptoms


func is_entry_missing(entry: RecordEntry) -> bool:
	return entry.is_missing and not _revealed_entries.has(entry.id)


## Azioni attualmente proponibili (non ancora fatte e con le condizioni soddisfatte).
## Possono includere azioni non permesse dal budget: la UI usa can_perform().
func get_available_actions() -> Array[ConsultationAction]:
	var result: Array[ConsultationAction] = []
	for action in _actions:
		if _is_available(action):
			result.append(action)
	return result


func can_perform(action: ConsultationAction) -> bool:
	return not is_finished and time_left >= action.time_cost and energy_left >= action.energy_cost


## Ritorna false se l'azione non esiste, non è disponibile o il budget non basta.
func perform_action(action_id: StringName) -> bool:
	var action := _find_available_action(action_id)
	if action == null or not can_perform(action):
		return false

	time_left -= action.time_cost
	energy_left -= action.energy_cost
	_done_actions[action.id] = true
	budget_changed.emit(time_left, energy_left)

	if action.record_entry_id != &"":
		_revealed_entries[action.record_entry_id] = true
		record_entry_revealed.emit(_find_entry(action.record_entry_id))

	for symptom in action.reveals_symptoms:
		_learn_symptom(symptom)
	_apply_effects(action.facts_to_learn, action.flags_to_set)
	if action.competence_delta != 0:
		GameState.add_to_flag(COMPETENCE_FLAG, action.competence_delta)
	if action.compassion_delta != 0:
		GameState.add_to_flag(COMPASSION_FLAG, action.compassion_delta)
	action_performed.emit(action, action.result_text)
	return true


# --- Trattamento ---------------------------------------------------------------

## medicine null = nessuna cura (dose ignorata).
func can_treat(medicine: MedicineData, dose: MedicineData.Dose) -> bool:
	if is_finished:
		return false
	if medicine == null:
		return true
	return GameState.get_item_count(medicine.id) >= MedicineData.units_for(dose)


## Chiude il consulto. Ritorna l'esito, o null se il trattamento non è possibile
## (scorte insufficienti o consulto già concluso).
func treat(medicine: MedicineData, dose: MedicineData.Dose) -> OutcomeData:
	if not can_treat(medicine, dose):
		return null

	if medicine != null:
		GameState.consume_item(medicine.id, MedicineData.units_for(dose))

	var result := _resolve_outcome(medicine, dose)
	GameState.add_to_flag(COMPETENCE_FLAG, result.competence_delta)
	GameState.add_to_flag(COMPASSION_FLAG, result.compassion_delta)

	var prefix := "patient.%s." % patient.id
	GameState.set_flag(StringName(prefix + "status"), int(result.patient_status))
	GameState.set_flag(StringName(prefix + "seen"), true)
	_apply_effects(result.facts_to_learn, result.flags_to_set)

	outcome = result
	is_finished = true
	treatment_applied.emit(result)
	return result


# --- Costruzione del contenuto -------------------------------------------------

func _build_content() -> void:
	for entry in patient.record_entries:
		if entry != null:
			_record_entries.append(entry)
	for action in patient.actions:
		if action != null:
			_actions.append(action)
	for symptom in patient.reported_symptoms:
		_learn_symptom(symptom)

	if patient.disease == null:
		return
	if rules == null:
		push_error("ConsultationSession: paziente '%s' con una malattia ma senza TreatmentRulesData." % patient.id)

	_add_standard_entry(&"allergy", "Allergie", patient.allergen, "Nessuna allergia nota",
			patient.allergy_in_record, "Chiedi delle allergie")
	_add_standard_entry(&"condition", "Condizioni e terapie", patient.condition, "Nessuna condizione o terapia",
			patient.condition_in_record, "Chiedi delle terapie in corso")


## Voce di cartella standard. Se non è scritta in cartella genera anche la domanda
## per scoprirla (che esiste solo finché la voce è mancante).
func _add_standard_entry(entry_id: StringName, entry_label: String, tag: MedicalTagData,
		none_text: String, in_record: bool, question_label: String) -> void:
	var entry := RecordEntry.new()
	entry.id = entry_id
	entry.label = entry_label
	entry.value = tag.display_name if tag != null else none_text
	entry.is_missing = not in_record
	_record_entries.append(entry)

	if in_record:
		return
	var question := ConsultationAction.new()
	question.id = StringName("ask_" + String(entry_id))
	question.kind = ConsultationAction.Kind.QUESTION
	question.label = question_label
	question.result_text = "%s: %s" % [entry_label, entry.value]
	question.time_cost = rules.record_question_time_cost if rules != null else 1
	question.energy_cost = rules.record_question_energy_cost if rules != null else 0
	question.record_entry_id = entry_id
	_actions.append(question)


# --- Interni -------------------------------------------------------------------

func _find_entry(entry_id: StringName) -> RecordEntry:
	for entry in _record_entries:
		if entry.id == entry_id:
			return entry
	return null


func _learn_symptom(symptom: MedicalTagData) -> void:
	if symptom == null:
		return
	for known in _known_symptoms:
		if known.id == symptom.id:
			return
	_known_symptoms.append(symptom)


func _find_available_action(action_id: StringName) -> ConsultationAction:
	for action in get_available_actions():
		if action.id == action_id:
			return action
	return null


func _is_available(action: ConsultationAction) -> bool:
	if _done_actions.has(action.id):
		return false

	if action.record_entry_id != &"":
		var entry := _find_entry(action.record_entry_id)
		if entry == null or not is_entry_missing(entry):
			return false

	match action.opinion_gate:
		ConsultationAction.OpinionGate.AT_LEAST:
			if opinion < action.opinion_threshold:
				return false
		ConsultationAction.OpinionGate.BELOW:
			if opinion >= action.opinion_threshold:
				return false

	if action.requires_fact != &"" and not GameState.knows_fact(GameState.Character.DOCTOR, action.requires_fact):
		return false
	if action.requires_flag != &"" and not GameState.has_flag(action.requires_flag):
		return false
	return true


func _resolve_outcome(medicine: MedicineData, dose: MedicineData.Dose) -> OutcomeData:
	var medicine_id: StringName = &"" if medicine == null else medicine.id
	var has_case := patient.disease != null
	var category: TreatmentEvaluator.Category = TreatmentEvaluator.Category.NO_TREATMENT
	if has_case:
		category = TreatmentEvaluator.evaluate(patient, medicine, dose)

	# 1) Un farmaco preciso, con la sua dose: la scelta più specifica vince.
	for candidate in patient.outcomes:
		if candidate == null or candidate.get_effective_applies_to() != OutcomeData.AppliesTo.TREATMENT:
			continue
		if candidate.medicine_id == medicine_id and candidate.dose == dose:
			return candidate

	# 2) Una categoria. Senza una malattia le categorie non sono calcolabili:
	#    resta solo "nessuna cura".
	if has_case or medicine == null:
		var wanted := _to_applies_to(category)
		for candidate in patient.outcomes:
			if candidate != null and candidate.get_effective_applies_to() == wanted:
				return candidate

	# 3) Esito generico dalle regole (solo se il paziente ha una malattia).
	if has_case and rules != null:
		var generic := TreatmentEvaluator.outcome_for(rules, category)
		if generic != null:
			return generic

	# 4) Esito predefinito del paziente.
	if patient.default_outcome != null:
		return patient.default_outcome
	push_error("ConsultationSession: nessun esito disponibile per il paziente '%s'." % patient.id)
	return OutcomeData.new()


static func _to_applies_to(category: TreatmentEvaluator.Category) -> OutcomeData.AppliesTo:
	match category:
		TreatmentEvaluator.Category.CORRECT:
			return OutcomeData.AppliesTo.CORRECT
		TreatmentEvaluator.Category.WRONG_DOSE:
			return OutcomeData.AppliesTo.WRONG_DOSE
		TreatmentEvaluator.Category.WRONG_DRUG:
			return OutcomeData.AppliesTo.WRONG_DRUG
		TreatmentEvaluator.Category.ADVERSE:
			return OutcomeData.AppliesTo.ADVERSE
	return OutcomeData.AppliesTo.NO_TREATMENT


func _apply_effects(facts: Array[StringName], flags: Dictionary) -> void:
	for fact in facts:
		GameState.learn_fact(GameState.Character.DOCTOR, fact)
	for key in flags:
		GameState.set_flag(StringName(key), flags[key])
