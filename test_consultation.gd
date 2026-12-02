extends Node
## Test manuale da script (senza grafica) del modello dati e di ConsultationSession.
## Uso: attacca questo script a un Node in una scena vuota e lancia con F6.
## I dati di prova vengono da SampleData (dev/sample_data.gd).


func _ready() -> void:
	_run_rossi("Reputazione neutra", 0, 0)
	_run_rossi("Medico molto competente", 3, 0)
	_run_rossi("Medico incompetente", -2, 0)
	_run_terminal_patient()
	get_tree().quit()


func _run_rossi(title: String, competence: int, compassion: int) -> void:
	print("\n=== ", title, " ===")
	GameState.new_game()
	GameState.set_flag(&"doctor.competence", competence)
	GameState.set_flag(&"doctor.compassion", compassion)
	SampleData.add_stock()

	var session := ConsultationSession.new(SampleData.make_rossi(), 4, 2)
	session.action_performed.connect(
		func(action: ConsultationAction, text: String) -> void:
			print("  [%s] %s" % [action.label, text])
	)
	print("giudizio del paziente: ", session.opinion)
	print("azioni disponibili: ", _labels(session))

	session.perform_action(&"breath")
	session.perform_action(&"ask_allergies")
	print("  'confide_water' eseguita? ", session.perform_action(&"confide_water"))
	print("  'grumble' eseguita? ", session.perform_action(&"grumble"))
	print("budget residuo: tempo=%d energia=%d" % [session.time_left, session.energy_left])

	var result := session.treat(&"macrolide", MedicineData.Dose.STANDARD)
	print("esito: ", result.narrative_text)
	print("competence=", GameState.get_flag(&"doctor.competence"),
		" | stato paziente=", GameState.get_flag(&"patient.rossi.status"),
		" | scorte macrolide=", GameState.get_item_count(&"macrolide"),
		" | bonus.water_hint=", GameState.has_flag(&"bonus.water_hint"))


func _run_terminal_patient() -> void:
	print("\n=== Paziente terminale: la scelta compassionevole ===")
	GameState.new_game()
	SampleData.add_stock()

	var session := ConsultationSession.new(SampleData.make_terminal_patient(), 3, 3)
	session.perform_action(&"asks_to_end")
	var result := session.treat(&"fentanyl", MedicineData.Dose.HIGH)
	print("esito: ", result.narrative_text)
	print("competence=", GameState.get_flag(&"doctor.competence"),
		" compassion=", GameState.get_flag(&"doctor.compassion"),
		" | stato=", GameState.get_flag(&"patient.bianchi.status"),
		" | scorte fentanyl=", GameState.get_item_count(&"fentanyl"))


func _labels(session: ConsultationSession) -> PackedStringArray:
	var labels := PackedStringArray()
	for action in session.get_available_actions():
		labels.append(action.label)
	return labels
