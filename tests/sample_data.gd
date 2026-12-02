class_name SampleData
extends RefCounted
## Dati di prova costruiti in codice. SOLO sviluppo: nel gioco vero i pazienti
## saranno file .tres in data/content/patients/. Da eliminare quando avremo
## contenuto reale.


static func make_patients() -> Array[PatientData]:
	var result: Array[PatientData] = []
	result.append(make_rossi())
	result.append(make_terminal_patient())
	return result


static func make_medicines() -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	result.append(_medicine(&"macrolide", "Macrolide"))
	result.append(_medicine(&"penicillin", "Penicillina"))
	result.append(_medicine(&"fentanyl", "Fentanyl"))
	return result


static func add_stock() -> void:
	GameState.add_item(&"macrolide", 6)
	GameState.add_item(&"penicillin", 6)
	GameState.add_item(&"fentanyl", 5)


static func make_rossi() -> PatientData:
	var p := PatientData.new()
	p.id = &"rossi"
	p.display_name = "Sig. Rossi"
	p.intro_text = "Tossisce da una settimana."
	p.competence_weight = 1.0
	p.compassion_weight = 0.25

	var allergies := RecordEntry.new()
	allergies.id = &"allergies"
	allergies.label = "Allergie"
	allergies.value = "Penicillina"
	allergies.is_missing = true
	p.record_entries.append(allergies)

	p.actions.append(_action(&"breath", ConsultationAction.Kind.EXAM, "Ascolta il respiro", "Rantoli ai polmoni.", 1, 1))
	p.actions.append(_action(&"pulse", ConsultationAction.Kind.EXAM, "Controlla il polso", "Leggermente accelerato.", 1, 0))

	var ask_allergies := _action(&"ask_allergies", ConsultationAction.Kind.QUESTION, "Chiedi delle allergie", "È allergico alla penicillina.")
	ask_allergies.record_entry_id = &"allergies"
	p.actions.append(ask_allergies)

	# Rivelazione visibile solo con buon giudizio.
	var confide := _action(&"confide_water", ConsultationAction.Kind.QUESTION, "Ha notato qualcosa di strano?", "L'acqua di casa ha un sapore amaro da settimane.")
	confide.opinion_gate = ConsultationAction.OpinionGate.AT_LEAST
	confide.opinion_threshold = 2.0
	confide.facts_to_learn.append(&"water_bitter")
	confide.flags_to_set = {"bonus.water_hint": true}
	p.actions.append(confide)

	# Versione "rancorosa": costa zero e compare solo con giudizio basso.
	var grumble := _action(&"grumble", ConsultationAction.Kind.QUESTION, "Il paziente borbotta", "Non mi fido dei medici di qui.", 0, 0)
	grumble.opinion_gate = ConsultationAction.OpinionGate.BELOW
	grumble.opinion_threshold = -1.0
	p.actions.append(grumble)

	p.outcomes.append(_outcome(&"macrolide", MedicineData.Dose.STANDARD, OutcomeData.PatientStatus.IMPROVED, 1, 0, "La tosse passa in pochi giorni."))
	p.outcomes.append(_outcome(&"penicillin", MedicineData.Dose.STANDARD, OutcomeData.PatientStatus.WORSE, -1, 0, "Reazione allergica."))
	p.default_outcome = _outcome(&"", MedicineData.Dose.STANDARD, OutcomeData.PatientStatus.STABLE, -1, 0, "La cura non ha effetto.")
	return p


static func make_terminal_patient() -> PatientData:
	var p := PatientData.new()
	p.id = &"bianchi"
	p.display_name = "Sig.ra Bianchi"
	p.intro_text = "Malata terminale, sofferente."
	p.competence_weight = 0.2
	p.compassion_weight = 1.5

	var ask := _action(&"asks_to_end", ConsultationAction.Kind.QUESTION, "Cosa vuole da me?", "Mi aiuti a farla finita, dottore.", 1, 1)
	ask.flags_to_set = {"patient.bianchi.asked_to_die": true}
	p.actions.append(ask)

	p.outcomes.append(_outcome(&"fentanyl", MedicineData.Dose.HIGH, OutcomeData.PatientStatus.DEAD, 0, 2, "Si addormenta serenamente."))
	p.default_outcome = _outcome(&"", MedicineData.Dose.STANDARD, OutcomeData.PatientStatus.WORSE, -1, -1, "Il dolore continua.")
	return p


static func _medicine(id: StringName, display_name: String) -> MedicineData:
	var m := MedicineData.new()
	m.id = id
	m.display_name = display_name
	return m


static func _action(id: StringName, kind: ConsultationAction.Kind, label: String, result: String,
		time_cost: int = 1, energy_cost: int = 0) -> ConsultationAction:
	var a := ConsultationAction.new()
	a.id = id
	a.kind = kind
	a.label = label
	a.result_text = result
	a.time_cost = time_cost
	a.energy_cost = energy_cost
	return a


static func _outcome(medicine: StringName, dose: MedicineData.Dose, status: OutcomeData.PatientStatus,
		competence: int, compassion: int, text: String) -> OutcomeData:
	var o := OutcomeData.new()
	o.medicine_id = medicine
	o.dose = dose
	o.patient_status = status
	o.competence_delta = competence
	o.compassion_delta = compassion
	o.narrative_text = text
	return o
