@tool
class_name TreatmentEvaluator
extends RefCounted
## Regole mediche del gioco: funzioni statiche, nessuno stato, nessun nodo.
## Dati in ingresso (paziente, farmaco, dose), giudizio in uscita.
##
## Ordine di valutazione (il primo che si applica vince):
##   nessun farmaco          -> NO_TREATMENT
##   allergene/controindic.  -> ADVERSE   (anche se il farmaco non c'entra con la malattia)
##   non indicato            -> WRONG_DRUG
##   dose diversa da quella corretta -> WRONG_DOSE
##   altrimenti              -> CORRECT

enum Category { CORRECT, WRONG_DOSE, WRONG_DRUG, ADVERSE, NO_TREATMENT }


static func evaluate(patient: PatientData, medicine: MedicineData, dose: MedicineData.Dose) -> Category:
	if medicine == null:
		return Category.NO_TREATMENT
	if is_adverse(patient, medicine):
		return Category.ADVERSE
	if not is_indicated(patient, medicine):
		return Category.WRONG_DRUG
	if dose != medicine.correct_dose:
		return Category.WRONG_DOSE
	return Category.CORRECT


static func outcome_for(rules: TreatmentRulesData, category: Category) -> OutcomeData:
	match category:
		Category.CORRECT:
			return rules.correct
		Category.WRONG_DOSE:
			return rules.wrong_dose
		Category.WRONG_DRUG:
			return rules.wrong_drug
		Category.ADVERSE:
			return rules.adverse
		Category.NO_TREATMENT:
			return rules.no_treatment
	return null


## Allergene del farmaco uguale a quello del paziente, oppure condizione del paziente
## tra le controindicazioni del farmaco.
static func is_adverse(patient: PatientData, medicine: MedicineData) -> bool:
	var same_allergen := patient.allergen != null and medicine.allergen != null \
			and patient.allergen.id == medicine.allergen.id
	if same_allergen:
		return true
	if patient.condition != null:
		for contraindication in medicine.contraindications:
			if contraindication != null and contraindication.id == patient.condition.id:
				return true
	return false


## Il farmaco è lo specifico o l'alternativa della malattia del paziente.
static func is_indicated(patient: PatientData, medicine: MedicineData) -> bool:
	if patient.disease == null:
		return false
	var candidates: Array[MedicineData] = [
		patient.disease.specific_treatment,
		patient.disease.alternative_treatment,
	]
	for candidate in candidates:
		if candidate != null and candidate.id == medicine.id:
			return true
	return false


## Farmaci corretti per la malattia del paziente e non controindicati (ignora le scorte).
static func get_safe_options(patient: PatientData) -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	if patient.disease == null:
		return result
	var candidates: Array[MedicineData] = [
		patient.disease.specific_treatment,
		patient.disease.alternative_treatment,
	]
	for candidate in candidates:
		if candidate != null and not is_adverse(patient, candidate):
			result.append(candidate)
	return result


## Malattie compatibili con i sintomi noti: quelle che li hanno tutti.
static func candidate_diseases(known_symptoms: Array[MedicalTagData], all_diseases: Array[DiseaseData]) -> Array[DiseaseData]:
	var result: Array[DiseaseData] = []
	for disease in all_diseases:
		if disease == null:
			continue
		var compatible := true
		for symptom in known_symptoms:
			if not _has_tag(disease.symptoms, symptom):
				compatible = false
				break
		if compatible:
			result.append(disease)
	return result


# --- Validazione -----------------------------------------------------------------

## Problemi di un paziente con un caso clinico. Se passi anche il catalogo delle malattie
## controlla pure che esista una vera incertezza diagnostica.
static func get_case_problems(patient: PatientData, all_diseases: Array[DiseaseData] = []) -> PackedStringArray:
	var problems := PackedStringArray()
	var disease := patient.disease
	if disease == null:
		return problems

	if patient.allergen != null and patient.allergen.kind != MedicalTagData.Kind.ALLERGEN:
		problems.append("'%s' è usato come allergene ma non è di tipo ALLERGEN." % patient.allergen.display_name)
	if patient.condition != null and patient.condition.kind != MedicalTagData.Kind.CONDITION:
		problems.append("'%s' è usato come condizione ma non è di tipo CONDITION." % patient.condition.display_name)
	if disease.specific_treatment == null or disease.alternative_treatment == null:
		problems.append("la malattia '%s' non ha specifico e alternativa." % disease.display_name)

	if patient.reported_symptoms.is_empty():
		problems.append("nessun sintomo riferito.")
	for symptom in patient.reported_symptoms:
		if symptom != null and not _has_tag(disease.symptoms, symptom):
			problems.append("il sintomo riferito '%s' non appartiene a %s." % [symptom.display_name, disease.display_name])

	# Ogni sintomo della malattia deve essere riferito o scopribile con qualche azione.
	var discoverable: Array[MedicalTagData] = patient.reported_symptoms.duplicate()
	for action in patient.actions:
		if action != null:
			discoverable.append_array(action.reveals_symptoms)
	for symptom in disease.symptoms:
		if symptom != null and not _has_tag(discoverable, symptom):
			problems.append("il sintomo '%s' di %s non è né riferito né scopribile." % [symptom.display_name, disease.display_name])

	if not all_diseases.is_empty():
		var candidates := candidate_diseases(patient.reported_symptoms, all_diseases)
		if candidates.size() <= 1:
			problems.append("avviso: i sintomi riferiti indicano già una sola malattia, esami e domande non servono.")

	if get_safe_options(patient).is_empty() and not patient.allow_no_safe_treatment:
		problems.append("nessuna cura sicura per questa combinazione (se è un dilemma voluto, attiva allow_no_safe_treatment).")
	return problems


## Tutte le combinazioni malattia + allergene + condizione (incluse "nessuno") per cui
## specifico e alternativa sono entrambi controindicati. Serve a decidere quali
## combinazioni non assegnare mai a un paziente.
static func find_unsolvable_combinations(diseases: Array[DiseaseData], allergens: Array[MedicalTagData], conditions: Array[MedicalTagData]) -> PackedStringArray:
	var result := PackedStringArray()
	var allergen_options: Array[MedicalTagData] = [null]
	allergen_options.append_array(allergens)
	var condition_options: Array[MedicalTagData] = [null]
	condition_options.append_array(conditions)

	var probe := PatientData.new()
	for disease in diseases:
		probe.disease = disease
		for allergen in allergen_options:
			probe.allergen = allergen
			for condition in condition_options:
				probe.condition = condition
				if get_safe_options(probe).is_empty():
					var allergen_name := allergen.display_name if allergen != null else "-"
					var condition_name := condition.display_name if condition != null else "-"
					result.append("%s | allergene: %s | condizione: %s" % [disease.display_name, allergen_name, condition_name])
	return result


static func _has_tag(tags: Array[MedicalTagData], tag: MedicalTagData) -> bool:
	if tag == null:
		return false
	for candidate in tags:
		if candidate != null and candidate.id == tag.id:
			return true
	return false
