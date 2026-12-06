@tool
class_name CatalogLinker
extends RefCounted
## Traduce gli id di catalogo salvati in un PatientData (disease_id, allergen_id, ...)
## nelle Resource di MedicalCatalog. Ritorna una COPIA: la Resource originale, condivisa
## e in cache, non viene modificata. Un paziente senza id viene restituito com'è.


static func resolve(source: PatientData, catalog: MedicalCatalog = null) -> PatientData:
	if not _uses_ids(source):
		return source
	if catalog == null:
		catalog = MedicalCatalog.get_default()

	var patient: PatientData = source.duplicate()
	if source.disease_id != &"":
		patient.disease = _find(catalog.diseases, source.disease_id, source) as DiseaseData
	if source.allergen_id != &"":
		patient.allergen = _find(catalog.allergens, source.allergen_id, source) as MedicalTagData
	if source.condition_id != &"":
		patient.condition = _find(catalog.conditions, source.condition_id, source) as MedicalTagData
	patient.reported_symptoms = _symptoms(source.reported_symptoms, source.reported_symptom_ids, catalog, source)

	var actions: Array[ConsultationAction] = []
	for original in source.actions:
		if original == null or original.reveals_symptom_ids.is_empty():
			actions.append(original)
			continue
		var action: ConsultationAction = original.duplicate()
		action.reveals_symptoms = _symptoms(original.reveals_symptoms, original.reveals_symptom_ids, catalog, source)
		actions.append(action)
	patient.actions = actions
	return patient


static func _uses_ids(patient: PatientData) -> bool:
	if patient.disease_id != &"" or patient.allergen_id != &"" or patient.condition_id != &"":
		return true
	if not patient.reported_symptom_ids.is_empty():
		return true
	for action in patient.actions:
		if action != null and not action.reveals_symptom_ids.is_empty():
			return true
	return false


static func _symptoms(direct: Array[MedicalTagData], ids: Array[StringName],
		catalog: MedicalCatalog, owner_patient: PatientData) -> Array[MedicalTagData]:
	var result: Array[MedicalTagData] = []
	result.append_array(direct)
	for symptom_id in ids:
		var symptom := _find(catalog.symptoms, symptom_id, owner_patient) as MedicalTagData
		if symptom != null and not result.has(symptom):
			result.append(symptom)
	return result


static func _find(source: Dictionary, id: StringName, patient: PatientData) -> Resource:
	var key := String(id)
	if not source.has(key):
		push_error("CatalogLinker: id '%s' inesistente nel catalogo (paziente '%s')." % [key, patient.id])
		return null
	return source[key]
