class_name ConsultationSession
extends RefCounted
## Logica di UN consulto, senza nodi né grafica. La UI e la scena 3D ascoltano
## i segnali e chiamano i metodi pubblici; qui non c'è nulla di visivo.
##
## Flusso: get_available_actions() -> perform_action() (0..n volte) -> treat().
##
## Il budget di tempo/energia è del giorno, non del singolo consulto: chi crea la
## sessione passa i valori residui e, a consulto finito, rilegge time_left/energy_left.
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
var time_left: int
var energy_left: int
## Giudizio del paziente sul medico, calcolato UNA volta all'inizio:
## la reputazione "precede" il medico, e il consulto stesso non la cambia a metà.
var opinion: float = 0.0
var is_finished: bool = false
var outcome: OutcomeData = null

var _done_actions: Dictionary = {}      # id azione -> true
var _revealed_entries: Dictionary = {}  # id voce -> true


func _init(p_patient: PatientData, p_time_left: int, p_energy_left: int) -> void:
	patient = p_patient
	time_left = p_time_left
	energy_left = p_energy_left
	var competence: int = int(GameState.get_flag(COMPETENCE_FLAG, 0))
	var compassion: int = int(GameState.get_flag(COMPASSION_FLAG, 0))
	opinion = competence * patient.competence_weight + compassion * patient.compassion_weight
	if OS.is_debug_build():
		for problem in patient.get_validation_errors():
			push_warning("PatientData '%s': %s" % [patient.id, problem])


# --- Cartella e azioni ---------------------------------------------------------

func is_entry_missing(entry: RecordEntry) -> bool:
	return entry.is_missing and not _revealed_entries.has(entry.id)


## Azioni attualmente proponibili (non ancora fatte e con le condizioni soddisfatte).
## Possono includere azioni non permesse dal budget: la UI usa can_perform().
func get_available_actions() -> Array[ConsultationAction]:
	var result: Array[ConsultationAction] = []
	for action in patient.actions:
		if action != null and _is_available(action):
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
		record_entry_revealed.emit(patient.find_entry(action.record_entry_id))

	_apply_effects(action.facts_to_learn, action.flags_to_set)
	action_performed.emit(action, action.result_text)
	return true


# --- Trattamento ---------------------------------------------------------------

## medicine_id vuoto = nessuna cura (dose ignorata).
func can_treat(medicine_id: StringName, dose: MedicineData.Dose) -> bool:
	if is_finished:
		return false
	if medicine_id == &"":
		return true
	return GameState.get_item_count(medicine_id) >= MedicineData.units_for(dose)


## Chiude il consulto. Ritorna l'esito, o null se il trattamento non è possibile
## (scorte insufficienti o consulto già concluso).
func treat(medicine_id: StringName, dose: MedicineData.Dose) -> OutcomeData:
	if not can_treat(medicine_id, dose):
		return null

	if medicine_id != &"":
		GameState.consume_item(medicine_id, MedicineData.units_for(dose))

	var result := _find_outcome(medicine_id, dose)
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


# --- Interni -------------------------------------------------------------------

func _find_available_action(action_id: StringName) -> ConsultationAction:
	for action in get_available_actions():
		if action.id == action_id:
			return action
	return null


func _is_available(action: ConsultationAction) -> bool:
	if _done_actions.has(action.id):
		return false

	if action.record_entry_id != &"":
		var entry := patient.find_entry(action.record_entry_id)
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


func _find_outcome(medicine_id: StringName, dose: MedicineData.Dose) -> OutcomeData:
	for candidate in patient.outcomes:
		if candidate == null or candidate.medicine_id != medicine_id:
			continue
		if medicine_id == &"" or candidate.dose == dose:
			return candidate
	if patient.default_outcome != null:
		return patient.default_outcome
	push_error("ConsultationSession: paziente '%s' senza default_outcome." % patient.id)
	return OutcomeData.new()


func _apply_effects(facts: Array[StringName], flags: Dictionary) -> void:
	for fact in facts:
		GameState.learn_fact(GameState.Character.DOCTOR, fact)
	for key in flags:
		GameState.set_flag(StringName(key), flags[key])
