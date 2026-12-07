class_name ClinicRoom
extends Node3D
## Coordinatore della giornata clinica: gestisce la coda dei pazienti e collega
## player, interazione, camera e UI. Non contiene logica di consulto
## (quella è in ConsultationSession) né presentazione (ConsultationUi).
##
## Ciclo per paziente:
##   arriva (appare e diventa interagibile) -> il giocatore interagisce ->
##   focus della camera + apertura UI -> trattamento -> "Continua" ->
##   la camera torna -> il paziente esce -> pausa -> prossimo paziente.
##
## Tutti i riferimenti si assegnano nell'Inspector: lo script non assume
## nessun percorso di nodo della tua scena.

signal day_finished

@export_group("Riferimenti di scena")
@export var player: FirstPersonController
## Un Node3D (es. Marker3D) posto sul volto del paziente. Durante il consulto il
## giocatore ruota verso questo punto (conta solo la posizione, non l'orientamento).
@export var patient_look_point: Node3D
## Nodo che contiene il modello del paziente: viene mostrato/nascosto.
@export var patient_holder: Node3D
## Interactable posto sul paziente/sedia: "Parla con ...".
@export var patient_seat: Interactable
## CanvasLayer con lo script consultation_ui.gd.
@export var consultation_ui: ConsultationUi
## Opzionale: visualizzatore di documenti, per consultare il prontuario durante il consulto.
@export var document_viewer: DocumentViewer

@export_group("Giornata")
## Giornata creata con l'editor grafico. Se assegnata, sostituisce pazienti, budget,
## pausa e regole qui sotto, e consegna le sue scorte (una sola volta per giornata).
@export var day: DayData
@export var patients: Array[PatientData] = []
## Esiti generici e costi standard (vedi TreatmentRulesData).
@export var treatment_rules: TreatmentRulesData
@export var day_time_budget: int = 8
@export var day_energy_budget: int = 6
@export var pause_between_patients: float = 1.5

## Catalogo medico (da data/content/medical_catalog.cfg).
var catalog: MedicalCatalog
var _queue: Array[PatientData] = []
var _current_patient: PatientData
var _session: ConsultationSession
var _time_left: int
var _energy_left: int


func _ready() -> void:
	if not _references_are_valid():
		return
	catalog = MedicalCatalog.get_default()
	if day != null:
		_apply_day()
	if treatment_rules == null:
		push_warning("ClinicRoom: treatment_rules non assegnato: i pazienti con una malattia non avranno esiti generici.")

	_time_left = day_time_budget
	_energy_left = day_energy_budget
	_queue = patients.duplicate()

	patient_seat.interacted.connect(_on_patient_interacted)
	consultation_ui.closed.connect(_on_consultation_closed)
	consultation_ui.set_reference_available(document_viewer != null)
	consultation_ui.reference_requested.connect(_on_reference_requested)

	patient_holder.hide()
	patient_seat.enabled = false
	_call_next_patient()


func _apply_day() -> void:
	patients = day.patients
	treatment_rules = day.treatment_rules
	day_time_budget = day.time_budget
	day_energy_budget = day.energy_budget
	pause_between_patients = day.pause_between_patients
	# Le scorte si consegnano UNA volta per giornata: il flag viaggia con il salvataggio,
	# quindi "Continua" o il ricaricamento della scena non le raddoppiano.
	var delivered_flag := StringName("world.day.%s.stock_delivered" % day.id)
	if GameState.has_flag(delivered_flag):
		return
	GameState.set_flag(delivered_flag, true)
	for item_id in day.stock:
		GameState.add_item(StringName(item_id), int(day.stock[item_id]))


func _call_next_patient() -> void:
	if _queue.is_empty():
		print("ClinicRoom: giornata terminata (tempo=%d, energia=%d)." % [_time_left, _energy_left])
		_print_reputation("fine giornata")
		day_finished.emit()
		return
	_current_patient = _queue.pop_front()
	patient_holder.show()
	patient_seat.prompt_text = Loc.text("ui.talk_to") % Loc.text(_current_patient.display_name)
	patient_seat.enabled = true


func _on_patient_interacted(_interactor: Node) -> void:
	patient_seat.enabled = false
	_session = ConsultationSession.new(_current_patient, _time_left, _energy_left, treatment_rules)
	await player.enter_focus(patient_look_point)
	consultation_ui.open(_session, catalog.all_medicines())


func _on_reference_requested() -> void:
	if document_viewer != null:
		document_viewer.open(ProntuarioBuilder.build(catalog))


func _on_consultation_closed() -> void:
	# Il budget è del giorno: lo riprendiamo dalla sessione conclusa.
	_time_left = _session.time_left
	_energy_left = _session.energy_left
	_session = null
	await player.exit_focus()
	patient_holder.hide()
	await get_tree().create_timer(pause_between_patients).timeout
	_call_next_patient()


func _references_are_valid() -> bool:
	var missing := PackedStringArray()
	if player == null: missing.append("player")
	if patient_look_point == null: missing.append("patient_look_point")
	if patient_holder == null: missing.append("patient_holder")
	if patient_seat == null: missing.append("patient_seat")
	if consultation_ui == null: missing.append("consultation_ui")
	if missing.is_empty():
		return true
	push_error("ClinicRoom: riferimenti non assegnati nell'Inspector: %s." % ", ".join(missing))
	return false
	
func _print_reputation(context: String) -> void:
	print("[%s] competenza=%d  compassione=%d" % [
			context,
			int(GameState.get_flag(&"doctor.competence", 0)),
			int(GameState.get_flag(&"doctor.compassion", 0))])
