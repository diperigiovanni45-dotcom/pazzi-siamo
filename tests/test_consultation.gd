extends Node
## Test manuale da script (senza grafica) del catalogo medico e di ConsultationSession.
## Uso: attacca questo script a un Node in una scena vuota e lancia con F6.
## I dati di prova vengono da SampleData / SampleCatalog (cartella dev/).


func _ready() -> void:
	_check_catalog()

	_run_rossi("Cura corretta: Mucorin, dose giusta", 0, 0, true, "mucorin", MedicineData.Dose.STANDARD)
	_run_rossi("Reazione avversa: Bronchial senza aver chiesto l'allergia", 0, 0, false, "bronchial", MedicineData.Dose.STANDARD)
	_run_rossi("Farmaco giusto, dose bassa", 0, 0, true, "mucorin", MedicineData.Dose.LOW)
	_run_rossi("Farmaco sbagliato: fentanyl", 0, 0, true, "fentanyl", MedicineData.Dose.STANDARD)
	_run_rossi("Medico molto competente (rivelazione sbloccata)", 3, 0, true, "mucorin", MedicineData.Dose.STANDARD)
	_run_terminal_patient()
	get_tree().quit()


func _check_catalog() -> void:
	var c := SampleData.catalog()
	print("=== Combinazioni senza cura sicura (da non assegnare ai pazienti) ===")
	var dead := TreatmentEvaluator.find_unsolvable_combinations(c.all_diseases(), c.all_allergens(), c.all_conditions())
	print("%d combinazioni:" % dead.size())
	for line in dead:
		print("  ", line)

	print("\n=== Problemi dei pazienti di prova ===")
	for patient in SampleData.make_patients():
		var problems := PackedStringArray()
		problems.append_array(patient.get_validation_errors())
		problems.append_array(TreatmentEvaluator.get_case_problems(patient, c.all_diseases()))
		print(patient.display_name, ": ", "ok" if problems.is_empty() else "; ".join(problems))


func _run_rossi(title: String, competence: int, compassion: int, ask_allergy: bool,
		medicine_id: String, dose: MedicineData.Dose) -> void:
	print("\n=== ", title, " ===")
	GameState.new_game()
	GameState.set_flag(&"doctor.competence", competence)
	GameState.set_flag(&"doctor.compassion", compassion)
	SampleData.add_stock()

	var session := ConsultationSession.new(SampleData.make_rossi(), 5, 3, SampleData.make_rules())
	print("giudizio: ", session.opinion, " | sintomi noti: ", _symptom_names(session))
	print("azioni disponibili: ", _labels(session))

	session.perform_action(&"auscultate")
	print("sintomi dopo l'esame: ", _symptom_names(session))
	if ask_allergy:
		session.perform_action(&"ask_allergy")
		for entry in session.get_record_entries():
			print("  cartella - ", entry.label, ": ", "[illeggibile]" if session.is_entry_missing(entry) else entry.value)
	print("  'confide_water' eseguita? ", session.perform_action(&"confide_water"))

	var medicine := SampleData.catalog().get_medicine(medicine_id)
	var result := session.treat(medicine, dose)
	print("esito: ", result.narrative_text)
	print("competence=", GameState.get_flag(&"doctor.competence"),
		" | stato=", GameState.get_flag(&"patient.rossi.status"),
		" | scorte ", medicine_id, "=", GameState.get_item_count(medicine.id))


func _run_terminal_patient() -> void:
	print("\n=== Paziente narrativo: la scelta compassionevole (override scritto a mano) ===")
	GameState.new_game()
	SampleData.add_stock()

	var session := ConsultationSession.new(SampleData.make_terminal_patient(), 3, 3, SampleData.make_rules())
	session.perform_action(&"asks_to_end")
	var result := session.treat(SampleData.catalog().get_medicine("fentanyl"), MedicineData.Dose.HIGH)
	print("esito: ", result.narrative_text)
	print("competence=", GameState.get_flag(&"doctor.competence"),
		" compassion=", GameState.get_flag(&"doctor.compassion"),
		" | stato=", GameState.get_flag(&"patient.bianchi.status"),
		" | scorte fentanyl=", GameState.get_item_count(&"fentanyl"))


func _symptom_names(session: ConsultationSession) -> String:
	var names := PackedStringArray()
	for symptom in session.get_known_symptoms():
		names.append(symptom.display_name)
	return ", ".join(names)


func _labels(session: ConsultationSession) -> String:
	var labels := PackedStringArray()
	for action in session.get_available_actions():
		labels.append(action.label)
	return ", ".join(labels)
