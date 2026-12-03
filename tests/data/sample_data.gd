class_name SampleData
extends RefCounted
## Dati di prova costruiti in codice. SOLO sviluppo: nel gioco vero i pazienti
## saranno file .tres in data/content/patients/. Da eliminare quando avremo
## contenuto reale.

static var _catalog: SampleCatalog


static func catalog() -> SampleCatalog:
	if _catalog == null:
		_catalog = SampleCatalog.new()
	return _catalog


static func make_medicines() -> Array[MedicineData]:
	return catalog().all_medicines()


## Valori iniziali di bilanciamento: tutti modificabili poi da Inspector in un TreatmentRulesData.
static func make_rules() -> TreatmentRulesData:
	var rules := TreatmentRulesData.new()
	rules.correct = _generic_outcome(OutcomeData.PatientStatus.IMPROVED, 1, "La cura funziona: il paziente migliora.")
	rules.wrong_dose = _generic_outcome(OutcomeData.PatientStatus.STABLE, 0, "La dose non è quella giusta: il miglioramento è solo parziale.")
	rules.wrong_drug = _generic_outcome(OutcomeData.PatientStatus.STABLE, 0, "Il farmaco non è adatto: nessun effetto.")
	rules.adverse = _generic_outcome(OutcomeData.PatientStatus.WORSE, -1, "Reazione avversa: il paziente sta peggio.")
	rules.no_treatment = _generic_outcome(OutcomeData.PatientStatus.WORSE, 0, "Senza cura il paziente peggiora.")
	return rules


static func add_stock() -> void:
	for medicine in make_medicines():
		GameState.add_item(medicine.id, 5 if medicine.id == &"fentanyl" else 8)


static func make_patients() -> Array[PatientData]:
	var result: Array[PatientData] = []
	result.append(make_rossi())
	result.append(make_terminal_patient())
	return result


## Bronchite, allergico ad A02 (blocca Bronchial: la cura corretta è Mucorin),
## con l'allergia NON scritta in cartella: va chiesta.
static func make_rossi() -> PatientData:
	var c := catalog()
	var p := PatientData.new()
	p.id = &"rossi"
	p.display_name = "Sig. Rossi"
	p.intro_text = "Operaio in pensione. Parla poco e tende a minimizzare."
	p.competence_weight = 1.0
	p.compassion_weight = 0.25

	p.disease = c.get_disease("m02")
	p.reported_symptoms.append(c.get_symptom("fever"))
	p.reported_symptoms.append(c.get_symptom("cough"))
	p.allergen = c.get_allergen("a02")
	p.allergy_in_record = false

	var auscultate := _action(&"auscultate", ConsultationAction.Kind.EXAM, "Ascolta il respiro", "Respiro affannoso, con rantoli.", 1, 1)
	auscultate.reveals_symptoms.append(c.get_symptom("breathing"))
	p.actions.append(auscultate)

	var feeling := _action(&"feeling", ConsultationAction.Kind.QUESTION, "Come si sente?", "Ha mal di testa e una stanchezza che non passa.", 1, 0)
	feeling.reveals_symptoms.append(c.get_symptom("headache"))
	feeling.reveals_symptoms.append(c.get_symptom("fatigue"))
	p.actions.append(feeling)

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
	return p


## Paziente puramente narrativo: nessuna malattia, esiti scritti a mano.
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

	p.outcomes.append(_override(&"fentanyl", MedicineData.Dose.HIGH, OutcomeData.PatientStatus.DEAD, 0, 2, "Si addormenta serenamente."))
	p.default_outcome = _generic_outcome(OutcomeData.PatientStatus.WORSE, -1, "Il dolore continua.")
	return p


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


## Esito generico (medicine_id e dose non contano).
static func _generic_outcome(status: OutcomeData.PatientStatus, competence: int, text: String) -> OutcomeData:
	var o := OutcomeData.new()
	o.patient_status = status
	o.competence_delta = competence
	o.narrative_text = text
	return o


## Override scritto a mano per una specifica combinazione farmaco+dose.
static func _override(medicine: StringName, dose: MedicineData.Dose, status: OutcomeData.PatientStatus,
		competence: int, compassion: int, text: String) -> OutcomeData:
	var o := _generic_outcome(status, competence, text)
	o.medicine_id = medicine
	o.dose = dose
	o.compassion_delta = compassion
	return o
