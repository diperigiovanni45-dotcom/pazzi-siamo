extends Node
## Banco di prova per un PatientData REALE (file .tres), configurabile dall'Inspector.
##
## Uso: attacca questo script a un Node in una scena vuota (es. res://dev/test_patient.tscn),
## trascina il tuo .tres nel campo `patient`, imposta gli altri campi e lancia con F6.
## Cambia i parametri e rilancia per provare reputazioni, scorte e scelte diverse.

@export var patient: PatientData

@export_group("Stato iniziale")
@export var time_budget: int = 5
@export var energy_budget: int = 3
@export var competence: int = 0
@export var compassion: int = 0
## item_id -> quantità. Esempio: { "macrolide": 6 }
@export var stock: Dictionary = {}

@export_group("Cosa fa il giocatore")
## Id delle azioni da eseguire, nell'ordine. Quelle non disponibili vengono segnalate.
@export var action_ids: Array[StringName] = []
## Vuoto = nessuna cura.
@export var medicine_id: StringName = &""
@export var dose: MedicineData.Dose = MedicineData.Dose.STANDARD


func _ready() -> void:
	if patient == null:
		push_error("Assegna un PatientData al campo 'patient' nell'Inspector.")
		get_tree().quit()
		return

	GameState.new_game()
	GameState.set_flag(&"doctor.competence", competence)
	GameState.set_flag(&"doctor.compassion", compassion)
	for item_id in stock:
		GameState.add_item(StringName(item_id), int(stock[item_id]))

	var session := ConsultationSession.new(patient, time_budget, energy_budget)
	session.action_performed.connect(
		func(action: ConsultationAction, text: String) -> void:
			print("    -> [%s] %s" % [action.label, text])
	)
	session.record_entry_revealed.connect(
		func(entry: RecordEntry) -> void:
			print("    -> voce recuperata: %s = %s" % [entry.label, entry.value])
	)

	print("\n=== %s ===" % patient.display_name)
	print(patient.intro_text)
	print("giudizio sul medico: ", session.opinion)
	_print_record(session)
	_print_available(session, "azioni disponibili all'inizio")

	for action_id in action_ids:
		var ok := session.perform_action(action_id)
		print("  esegui '%s': %s" % [action_id, "ok" if ok else "NON POSSIBILE (non disponibile o budget insufficiente)"])

	print("budget residuo: tempo=%d energia=%d" % [session.time_left, session.energy_left])
	_print_available(session, "azioni ancora disponibili")

	var result := session.treat(medicine_id, dose)
	if result == null:
		print("TRATTAMENTO IMPOSSIBILE (scorte insufficienti?)")
	else:
		print("esito: ", result.narrative_text)
		print("stato paziente: ", OutcomeData.PatientStatus.keys()[result.patient_status])
		print("competence=%s compassion=%s" % [GameState.get_flag(&"doctor.competence"), GameState.get_flag(&"doctor.compassion")])
		print("scorte rimaste: ", _stock_summary())
	get_tree().quit()


func _print_record(session: ConsultationSession) -> void:
	print("cartella:")
	for entry in patient.record_entries:
		print("  %s: %s" % [entry.label, "[illeggibile]" if session.is_entry_missing(entry) else entry.value])


func _print_available(session: ConsultationSession, title: String) -> void:
	print(title, ":")
	for action in session.get_available_actions():
		var affordable := "" if session.can_perform(action) else "  (budget insufficiente)"
		print("  - %s [%s] costo tempo=%d energia=%d%s" % [action.id, action.label, action.time_cost, action.energy_cost, affordable])


func _stock_summary() -> String:
	var parts := PackedStringArray()
	for item_id in stock:
		parts.append("%s=%d" % [item_id, GameState.get_item_count(StringName(item_id))])
	return ", ".join(parts)
