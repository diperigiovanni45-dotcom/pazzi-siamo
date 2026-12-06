@tool
class_name MedicalCatalog
extends RefCounted
## Catalogo medico: sintomi, allergeni, condizioni, farmaci e malattie, caricato da un file
## di testo (data/content/medical_catalog.cfg, formato ConfigFile di Godot).
##
## Il file contiene SOLO struttura (id e relazioni). I nomi mostrati al giocatore stanno nei
## file di lingua (data/content/text/<lingua>.cfg): qui `display_name` vale la chiave di
## traduzione ("symptom.fever", "medicine.mucorin", ...), da passare sempre da Loc.text().
##
## Le Resource create qui sono condivise e in sola lettura, come tutte le Resource di dati.

const DEFAULT_PATH := "res://data/content/medical_catalog.cfg"

static var _default: MedicalCatalog

var symptoms: Dictionary = {}    # id (String) -> MedicalTagData
var allergens: Dictionary = {}
var conditions: Dictionary = {}
var medicines: Dictionary = {}   # id -> MedicineData
var diseases: Dictionary = {}    # id -> DiseaseData


## Catalogo di default, caricato una sola volta.
static func get_default() -> MedicalCatalog:
	if _default == null:
		_default = load_from_file(DEFAULT_PATH)
	return _default


## Se il file manca o è illeggibile ritorna un catalogo vuoto (e logga l'errore):
## così il resto del gioco non va in crash.
static func load_from_file(path: String) -> MedicalCatalog:
	var catalog := MedicalCatalog.new()
	var config := ConfigFile.new()
	var err := config.load(path)
	if err != OK:
		push_error("MedicalCatalog: impossibile leggere '%s' (%s). Per le build esportate controlla il filtro dei file non-risorsa." % [path, error_string(err)])
		return catalog
	catalog._parse(config)
	return catalog


# --- Accesso -------------------------------------------------------------------

func get_disease(id: String) -> DiseaseData:
	return diseases[id]


func get_medicine(id: String) -> MedicineData:
	return medicines[id]


func get_symptom(id: String) -> MedicalTagData:
	return symptoms[id]


func get_allergen(id: String) -> MedicalTagData:
	return allergens[id]


func get_condition(id: String) -> MedicalTagData:
	return conditions[id]


func all_diseases() -> Array[DiseaseData]:
	var result: Array[DiseaseData] = []
	for disease in diseases.values():
		result.append(disease)
	return result


func all_medicines() -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	for medicine in medicines.values():
		result.append(medicine)
	return result


func all_allergens() -> Array[MedicalTagData]:
	var result: Array[MedicalTagData] = []
	for tag in allergens.values():
		result.append(tag)
	return result


func all_conditions() -> Array[MedicalTagData]:
	var result: Array[MedicalTagData] = []
	for tag in conditions.values():
		result.append(tag)
	return result


## Tutte le chiavi di traduzione che il catalogo richiede (da passare a Loc.find_missing).
func all_translation_keys() -> PackedStringArray:
	var keys := PackedStringArray()
	for source: Dictionary in [symptoms, allergens, conditions, medicines, diseases]:
		for item in source.values():
			keys.append(item.display_name)
	return keys


# --- Lettura del file ----------------------------------------------------------

func _parse(config: ConfigFile) -> void:
	# L'ordine conta: i farmaci puntano ai tag, le malattie puntano ai farmaci.
	_add_tags(config, "symptoms", "symptom", MedicalTagData.Kind.SYMPTOM, symptoms)
	_add_tags(config, "allergens", "allergen", MedicalTagData.Kind.ALLERGEN, allergens)
	_add_tags(config, "conditions", "condition", MedicalTagData.Kind.CONDITION, conditions)
	for section in config.get_sections():
		if section.begins_with("medicine."):
			_add_medicine(config, section)
	for section in config.get_sections():
		if section.begins_with("disease."):
			_add_disease(config, section)


func _add_tags(config: ConfigFile, list_section: String, key_prefix: String,
		kind: MedicalTagData.Kind, target: Dictionary) -> void:
	for id in config.get_value(list_section, "ids", []):
		var tag := MedicalTagData.new()
		tag.id = StringName(str(id))
		tag.display_name = "%s.%s" % [key_prefix, id]
		tag.kind = kind
		target[str(id)] = tag


func _add_medicine(config: ConfigFile, section: String) -> void:
	var id := section.trim_prefix("medicine.")
	var medicine := MedicineData.new()
	medicine.id = StringName(id)
	medicine.display_name = "medicine.%s" % id

	var allergen_id := str(config.get_value(section, "allergen", ""))
	if allergen_id != "":
		medicine.allergen = _find_tag(allergens, allergen_id, section)
	for condition_id in config.get_value(section, "contraindications", []):
		var condition := _find_tag(conditions, str(condition_id), section)
		if condition != null:
			medicine.contraindications.append(condition)
	medicine.correct_dose = _parse_dose(str(config.get_value(section, "correct_dose", "standard")), section)
	medicines[id] = medicine


func _add_disease(config: ConfigFile, section: String) -> void:
	var id := section.trim_prefix("disease.")
	var disease := DiseaseData.new()
	disease.id = StringName(id)
	disease.display_name = "disease.%s" % id
	disease.specific_treatment = _find_medicine(str(config.get_value(section, "specific", "")), section)
	disease.alternative_treatment = _find_medicine(str(config.get_value(section, "alternative", "")), section)
	for symptom_id in config.get_value(section, "symptoms", []):
		var symptom := _find_tag(symptoms, str(symptom_id), section)
		if symptom != null:
			disease.symptoms.append(symptom)
	diseases[id] = disease


func _find_tag(source: Dictionary, id: String, context: String) -> MedicalTagData:
	if not source.has(id):
		push_error("MedicalCatalog: id '%s' sconosciuto in [%s]." % [id, context])
		return null
	return source[id]


func _find_medicine(id: String, context: String) -> MedicineData:
	if not medicines.has(id):
		push_error("MedicalCatalog: farmaco '%s' sconosciuto in [%s]." % [id, context])
		return null
	return medicines[id]


func _parse_dose(value: String, context: String) -> MedicineData.Dose:
	match value:
		"low":
			return MedicineData.Dose.LOW
		"standard":
			return MedicineData.Dose.STANDARD
		"high":
			return MedicineData.Dose.HIGH
	push_warning("MedicalCatalog: dose '%s' non valida in [%s] (valori: low, standard, high). Uso standard." % [value, context])
	return MedicineData.Dose.STANDARD
