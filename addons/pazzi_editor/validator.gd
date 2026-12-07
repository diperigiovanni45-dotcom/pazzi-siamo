@tool
extends RefCounted
## Controlli mostrati nel pannello laterale: riusa quelli del gioco e ne aggiunge
## alcuni sulla giornata.

const Registry := preload("registry.gd")


static func check_day(day: DayData, catalog: MedicalCatalog, names: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	if day.patients.is_empty():
		problems.append("Giornata: nessun paziente collegato.")
	var loose: Array = day.get_meta("editor_loose", [])
	if not loose.is_empty():
		problems.append("Giornata: %d pazienti scollegati, non compariranno nel gioco." % loose.size())
	if day.treatment_rules == null:
		problems.append("Giornata: mancano le regole generiche.")
	var seen := {}
	for patient in day.patients:
		if patient == null:
			continue
		if seen.has(patient.id):
			problems.append("Giornata: id paziente '%s' presente due volte." % patient.id)
		seen[patient.id] = true
		for problem in check_patient(patient, day, catalog, names):
			problems.append("%s: %s" % [patient.display_name, problem])
	return problems


static func check_patient(source: PatientData, day: DayData, catalog: MedicalCatalog, names: Dictionary) -> PackedStringArray:
	var patient := CatalogLinker.resolve(source, catalog)
	var problems := PackedStringArray()
	problems.append_array(patient.get_validation_errors())
	problems.append_array(TreatmentEvaluator.get_case_problems(patient, catalog.all_diseases()))

	for action in source.actions:
		if action == null:
			continue
		if action.label.is_empty():
			problems.append("l'azione '%s' non ha un'etichetta." % action.id)
		if action.result_text.is_empty():
			problems.append("l'azione '%s' non ha un testo di risultato." % action.id)
		if patient.disease != null and (action.id == &"ask_allergy" or action.id == &"ask_condition"):
			problems.append("l'id '%s' è riservato alle domande generate in automatico." % action.id)

	for entry in source.record_entries:
		if entry == null:
			continue
		if patient.disease != null and (entry.id == &"allergy" or entry.id == &"condition"):
			problems.append("la voce '%s' è già generata in automatico." % entry.id)
		var recovers := func(a: ConsultationAction) -> bool: return a != null and a.record_entry_id == entry.id
		if entry.is_missing and not source.actions.any(recovers):
			problems.append("la voce mancante '%s' non ha un'azione che la recuperi." % entry.id)

	for outcome in source.outcomes:
		if outcome == null:
			continue
		if outcome.narrative_text.is_empty():
			problems.append("un esito non ha testo.")
		if outcome.get_effective_applies_to() != OutcomeData.AppliesTo.TREATMENT:
			continue
		if not catalog.medicines.has(String(outcome.medicine_id)):
			problems.append("esito con farmaco inesistente '%s'." % outcome.medicine_id)
		elif int(day.stock.get(String(outcome.medicine_id), 0)) < MedicineData.units_for(outcome.dose):
			problems.append("esito per '%s': la giornata non consegna scorte sufficienti (ignora se ne restano dai giorni prima)." % outcome.medicine_id)

	var safe := TreatmentEvaluator.get_safe_options(patient)
	var in_stock := func(m: MedicineData) -> bool:
		return int(day.stock.get(String(m.id), 0)) >= MedicineData.units_for(m.correct_dose)
	if not safe.is_empty() and not safe.any(in_stock):
		problems.append("nessuna cura sicura ha scorte sufficienti in questa giornata (ignora se ne restano dai giorni prima).")

	var used := used_names(source)
	for section in used:
		for key in used[section]:
			if not Registry.is_known(section, key):
				var kind := "il fatto" if section == Registry.FACTS else "il flag"
				problems.append("%s '%s' non è registrato in story_flags.cfg." % [kind, key])

	# I controlli del gioco citano le chiavi di traduzione: le sostituiamo con i nomi.
	for index in problems.size():
		for key in names:
			if String(key).get_slice(".", 0) in ["symptom", "allergen", "condition", "disease", "medicine"]:
				problems[index] = problems[index].replace(key, names[key])
	return problems


## Fatti e flag citati da un paziente: sezione -> { nome: true }.
static func used_names(patient: PatientData) -> Dictionary:
	var facts := {}
	var flags := {}
	var items: Array = []
	items.append_array(patient.actions)
	items.append_array(patient.outcomes)
	items.append(patient.default_outcome)
	for item in items:
		if item == null:
			continue
		for fact in item.facts_to_learn:
			facts[String(fact)] = true
		for flag in item.flags_to_set:
			flags[str(flag)] = true
		if item is ConsultationAction:
			if item.requires_fact != &"":
				facts[String(item.requires_fact)] = true
			if item.requires_flag != &"":
				flags[String(item.requires_flag)] = true
	return {Registry.FACTS: facts, Registry.FLAGS: flags}
