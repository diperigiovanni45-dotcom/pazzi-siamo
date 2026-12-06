@tool
extends RefCounted
## Registro di fatti e flag (data/content/story_flags.cfg).

const PATH := "res://data/content/story_flags.cfg"
const FACTS := "facts"
const FLAGS := "flags"
const FLAG_PREFIXES: PackedStringArray = ["doctor.", "inspector.", "world.", "bonus.", "patient."]
const HEADER := "; Registro di fatti e flag: nome=\"descrizione\".\n; Riscritto dall'editor: metti le note nella descrizione, non nei commenti.\n"


## Nome -> descrizione. Il file viene riletto ogni volta, così le modifiche a mano si vedono subito.
static func entries(section: String) -> Dictionary:
	var result := {}
	var config := ConfigFile.new()
	if config.load(PATH) != OK or not config.has_section(section):
		return result
	for key in config.get_section_keys(section):
		result[str(key)] = str(config.get_value(section, key))
	return result


## Flag che il gioco crea da solo: si possono usare senza registrarli.
static func automatic_flags(patient_ids: Array) -> PackedStringArray:
	var result := PackedStringArray(["doctor.competence", "doctor.compassion"])
	for patient_id in patient_ids:
		result.append("patient.%s.status" % patient_id)
		result.append("patient.%s.seen" % patient_id)
	return result


static func is_known(section: String, key: String) -> bool:
	if section == FLAGS:
		if key == "doctor.competence" or key == "doctor.compassion":
			return true
		if key.begins_with("patient.") and (key.ends_with(".status") or key.ends_with(".seen")):
			return true
	return entries(section).has(key)


## Ritorna il motivo per cui il nome non è valido, oppure "" se va bene.
static func name_problem(section: String, key: String) -> String:
	var pattern := RegEx.create_from_string("^[A-Za-z0-9_.]+$")
	if pattern.search(key) == null:
		return "Usa solo lettere senza accenti, numeri, _ e punto (niente spazi)."
	if section == FLAGS:
		for prefix in FLAG_PREFIXES:
			if key.begins_with(prefix) and key.length() > prefix.length():
				return ""
		return "Il flag deve iniziare con: %s" % ", ".join(FLAG_PREFIXES)
	return ""


## Aggiunge i nomi mancanti. `added`: sezione -> { nome: descrizione }.
static func add(added: Dictionary) -> bool:
	var data := {FACTS: entries(FACTS), FLAGS: entries(FLAGS)}
	# Un file esistente ma illeggibile non va sovrascritto.
	if FileAccess.file_exists(PATH) and ConfigFile.new().load(PATH) != OK:
		push_error("Editor giornate: '%s' contiene errori, correggilo prima di aggiungere nomi." % PATH)
		return false
	for section in added:
		for key in added[section]:
			if not data[section].has(key):
				data[section][key] = added[section][key]
	var text := HEADER
	for section in [FACTS, FLAGS]:
		text += "\n[%s]\n\n" % section
		var keys: Array = data[section].keys()
		keys.sort()
		for key in keys:
			text += "%s=\"%s\"\n" % [key, str(data[section][key]).c_escape()]
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_error("Editor giornate: impossibile scrivere '%s'." % PATH)
		return false
	file.store_string(text)
	file.close()
	return true
