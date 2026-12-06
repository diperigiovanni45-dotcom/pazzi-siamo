@tool
class_name OutcomeData
extends Resource
## Esito di un trattamento. Si scrivono solo le combinazioni che contano:
## tutto il resto ricade su PatientData.default_outcome.
##
## Il "nessun trattamento" è medicine_id vuoto (la dose viene ignorata).

enum PatientStatus { IMPROVED, STABLE, WORSE, DEAD }

@export_group("Trattamento a cui si riferisce")
@export var medicine_id: StringName = &""
@export var dose: MedicineData.Dose = MedicineData.Dose.STANDARD

@export_group("Esito")
@export_multiline var narrative_text: String
@export var patient_status: PatientStatus = PatientStatus.STABLE
## Variazioni delle due reputazioni globali. La scelta compassionevole non è un
## "errore": un'overdose richiesta da un malato terminale può dare competence 0
## e compassion positiva.
@export var competence_delta: int = 0
@export var compassion_delta: int = 0
@export var facts_to_learn: Array[StringName] = []
@export var flags_to_set: Dictionary = {}
