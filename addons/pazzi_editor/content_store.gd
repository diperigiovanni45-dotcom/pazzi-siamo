@tool
extends RefCounted
## Lettura e scrittura dei file di contenuto (giornate, pazienti, regole).

const DAYS_DIR := "res://data/content/days"
const PATIENTS_DIR := "res://data/content/patients"
const RULES_PATH := "res://data/content/default_rules.tres"
const NAMES_PATH := "res://data/content/text/it.cfg"


static func list_files(dir: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return result
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".tres"):
			result.append(dir.path_join(file))
	result.sort()
	return result


static func slug(text: String) -> String:
	var result := ""
	for character in text.to_lower():
		if "abcdefghijklmnopqrstuvwxyz0123456789".contains(character):
			result += character
		elif not result.is_empty() and not result.ends_with("_"):
			result += "_"
	result = result.trim_suffix("_")
	return result if not result.is_empty() else "nuovo"


## Id libero: nessun file con lo stesso nome nella cartella.
static func unique_id(dir: String, wanted: String) -> String:
	var candidate := wanted
	var index := 2
	while FileAccess.file_exists(dir.path_join(candidate + ".tres")):
		candidate = "%s_%d" % [wanted, index]
		index += 1
	return candidate


static func save(resource: Resource, path: String = "") -> bool:
	if path == "":
		path = resource.resource_path
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var error := ResourceSaver.save(resource, path)
	if error != OK:
		push_error("Editor giornate: salvataggio di '%s' fallito (%s)." % [path, error_string(error)])
		return false
	if resource.resource_path != path:
		resource.take_over_path(path)
	EditorInterface.get_resource_filesystem().update_file(path)
	return true


static func create_patient(display_name: String) -> PatientData:
	var patient := PatientData.new()
	var new_id := unique_id(PATIENTS_DIR, slug(display_name))
	patient.id = StringName(new_id)
	patient.display_name = display_name
	save(patient, PATIENTS_DIR.path_join(new_id + ".tres"))
	return patient


static func create_day(display_name: String) -> DayData:
	var day := DayData.new()
	var new_id := unique_id(DAYS_DIR, slug(display_name))
	day.id = StringName(new_id)
	day.display_name = display_name
	day.treatment_rules = load_rules()
	save(day, DAYS_DIR.path_join(new_id + ".tres"))
	return day


## Regole generiche condivise tra le giornate; create alla prima richiesta.
static func load_rules() -> TreatmentRulesData:
	if ResourceLoader.exists(RULES_PATH):
		return load(RULES_PATH) as TreatmentRulesData
	var rules := TreatmentRulesData.new()
	rules.correct = _generic(OutcomeData.PatientStatus.IMPROVED, 1, "outcome.correct")
	rules.wrong_dose = _generic(OutcomeData.PatientStatus.STABLE, 0, "outcome.wrong_dose")
	rules.wrong_drug = _generic(OutcomeData.PatientStatus.STABLE, 0, "outcome.wrong_drug")
	rules.adverse = _generic(OutcomeData.PatientStatus.WORSE, -1, "outcome.adverse")
	rules.no_treatment = _generic(OutcomeData.PatientStatus.WORSE, 0, "outcome.no_treatment")
	save(rules, RULES_PATH)
	return rules


static func _generic(status: OutcomeData.PatientStatus, competence: int, text: String) -> OutcomeData:
	var outcome := OutcomeData.new()
	outcome.patient_status = status
	outcome.competence_delta = competence
	outcome.narrative_text = text
	return outcome


## Copia di un'azione, voce o esito: array e dizionari non restano condivisi.
static func clone_item(source: Resource) -> Resource:
	var copy := source.duplicate()
	for property in source.get_property_list():
		if not (int(property["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		var property_name: String = property["name"]
		var value: Variant = source.get(property_name)
		if value is Array or value is Dictionary:
			copy.set(property_name, value.duplicate())
	return copy


static func clone_patient(source: PatientData) -> PatientData:
	var copy := clone_item(source) as PatientData
	var copies := {}  # originale -> copia, per le liste di nodi scollegati
	var entries: Array[RecordEntry] = []
	for entry in source.record_entries:
		if entry != null:
			entries.append(clone_item(entry) as RecordEntry)
	var actions: Array[ConsultationAction] = []
	for action in source.actions:
		if action != null:
			actions.append(clone_item(action) as ConsultationAction)
	var outcomes: Array[OutcomeData] = []
	for outcome in source.outcomes:
		if outcome != null:
			outcomes.append(clone_item(outcome) as OutcomeData)
	copy.record_entries = entries
	copy.actions = actions
	copy.outcomes = outcomes
	if source.default_outcome != null:
		copy.default_outcome = clone_item(source.default_outcome) as OutcomeData
	var loose: Array = []
	for item in source.get_meta("editor_loose", []):
		copies[item] = clone_item(item)
		loose.append(copies[item])
	copy.set_meta("editor_loose", loose)

	var new_id := unique_id(PATIENTS_DIR, String(source.id) + "_copia")
	copy.id = StringName(new_id)
	copy.display_name = source.display_name + " (copia)"
	copy.remove_meta("graph_pos_day")
	save(copy, PATIENTS_DIR.path_join(new_id + ".tres"))
	return copy


## Nomi italiani del catalogo, letti direttamente dal file di lingua (così l'editor
## non tocca le traduzioni di Godot). Ritorna "sezione.id" -> nome.
static func load_names() -> Dictionary:
	var names := {}
	var config := ConfigFile.new()
	if config.load(NAMES_PATH) != OK:
		return names
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			names["%s.%s" % [section, key]] = str(config.get_value(section, key))
	return names
