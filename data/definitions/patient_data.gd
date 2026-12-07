@tool
class_name PatientData
extends Resource
## Definizione di un paziente. Un file .tres per paziente, con le sotto-risorse
## (voci di cartella, azioni, esiti) create direttamente negli array.

@export var id: StringName
@export var display_name: String
## Sintomi e preoccupazioni iniziali, come li racconta il paziente.
@export_multiline var intro_text: String

@export_group("Come giudica il medico")
## Quanto pesa la competenza del medico per questo paziente (0 = indifferente).
@export_range(0.0, 2.0, 0.05) var competence_weight: float = 1.0
## Quanto pesa la compassione del medico per questo paziente (0 = indifferente).
@export_range(0.0, 2.0, 0.05) var compassion_weight: float = 1.0

@export_group("Caso clinico (opzionale)")
## Se assegnata, l'esito dei trattamenti è DERIVATO dalle regole mediche.
## Lasciala vuota per pazienti puramente narrativi (esiti scritti a mano).
@export var disease: DiseaseData
## Sintomi che il paziente racconta subito. Gli altri si scoprono con esami e domande.
@export var reported_symptoms: Array[MedicalTagData] = []
@export var allergen: MedicalTagData
@export var condition: MedicalTagData
## Se false la voce NON è scritta in cartella e serve una domanda per scoprirla
## (anche quando il paziente non ha allergie o condizioni).
@export var allergy_in_record: bool = true
@export var condition_in_record: bool = true
## Attivalo solo per un dilemma voluto: nessuna cura sicura per questo paziente.
@export var allow_no_safe_treatment: bool = false

@export_group("Riferimenti al catalogo (per id)")
## Scritti dall'editor grafico. CatalogLinker li traduce nelle Resource di
## medical_catalog.cfg quando inizia il consulto.
@export var disease_id: StringName
@export var allergen_id: StringName
@export var condition_id: StringName
@export var reported_symptom_ids: Array[StringName] = []

@export_group("Contenuto del consulto")
@export var record_entries: Array[RecordEntry] = []
@export var actions: Array[ConsultationAction] = []
@export var outcomes: Array[OutcomeData] = []
## Esito usato per qualsiasi trattamento non elencato in `outcomes`, SOLO per i pazienti
## senza malattia. Con una malattia viene ignorato: usa un esito per categoria.
@export var default_outcome: OutcomeData


func find_entry(entry_id: StringName) -> RecordEntry:
	for entry in record_entries:
		if entry != null and entry.id == entry_id:
			return entry
	return null


## Controlli sui dati: li esegue ConsultationSession in debug e stampa warning.
## Evita di scoprire un refuso nel contenuto solo giocando il paziente.
func get_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("id vuoto.")
	if default_outcome == null and disease == null:
		errors.append("manca default_outcome (necessario se il paziente non ha una malattia).")

	var entry_ids := {}
	for entry in record_entries:
		if entry == null:
			errors.append("slot vuoto in record_entries.")
			continue
		if entry_ids.has(entry.id):
			errors.append("voce di cartella duplicata: '%s'." % entry.id)
		entry_ids[entry.id] = true

	var action_ids := {}
	for action in actions:
		if action == null:
			errors.append("slot vuoto in actions.")
			continue
		if action.id == &"":
			errors.append("azione '%s' senza id." % action.label)
		elif action_ids.has(action.id):
			errors.append("azione duplicata: '%s'." % action.id)
		action_ids[action.id] = true
		if action.record_entry_id != &"":
			var entry := find_entry(action.record_entry_id)
			if entry == null:
				errors.append("azione '%s' punta alla voce inesistente '%s'." % [action.id, action.record_entry_id])
			elif not entry.is_missing:
				errors.append("azione '%s' punta a '%s', che non è mancante: non sarà mai disponibile." % [action.id, action.record_entry_id])

	var outcome_keys := {}
	for outcome in outcomes:
		if outcome == null:
			errors.append("slot vuoto in outcomes.")
			continue
		var applies_to := outcome.get_effective_applies_to()
		var key := "categoria %d" % int(applies_to)
		if applies_to == OutcomeData.AppliesTo.TREATMENT:
			key = "farmaco %s dose %d" % [outcome.medicine_id, int(outcome.dose)]
		if outcome_keys.has(key):
			errors.append("due esiti per lo stesso caso (%s)." % OutcomeData.applies_to_name(applies_to))
		outcome_keys[key] = true
		var is_category := applies_to != OutcomeData.AppliesTo.TREATMENT \
				and applies_to != OutcomeData.AppliesTo.NO_TREATMENT
		if is_category and disease == null:
			errors.append("l'esito '%s' non ha effetto: il paziente non ha una malattia." % OutcomeData.applies_to_name(applies_to))
	if disease != null and default_outcome != null:
		errors.append("l'esito predefinito viene ignorato nei pazienti con una malattia: usa un esito per categoria.")
	return errors
