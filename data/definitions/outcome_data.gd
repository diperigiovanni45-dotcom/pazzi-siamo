@tool
class_name OutcomeData
extends Resource
## Esito di un consulto. Si scrivono solo i casi che contano: per tutto il resto valgono
## le regole generiche (TreatmentRulesData).
##
## A cosa si applica (`applies_to`), dal più specifico al più generale:
##   TREATMENT      un farmaco preciso, con la sua dose
##   CORRECT, WRONG_DOSE, WRONG_DRUG, ADVERSE
##                  una categoria di esito calcolata dalle regole mediche (solo pazienti
##                  con una malattia): permette di scrivere il testo del paziente senza
##                  elencare ogni farmaco
##   NO_TREATMENT   il paziente viene congedato senza cura
## Un esito TREATMENT senza farmaco vale NO_TREATMENT (compatibilità con i file creati
## prima che esistessero le categorie).
##
## PatientData.default_outcome vale solo per i pazienti SENZA malattia.

enum PatientStatus { IMPROVED, STABLE, WORSE, DEAD }
enum AppliesTo { TREATMENT, CORRECT, WRONG_DOSE, WRONG_DRUG, ADVERSE, NO_TREATMENT }

@export_group("A cosa si applica")
@export var applies_to: AppliesTo = AppliesTo.TREATMENT

@export_group("Trattamento a cui si riferisce")
## Contano solo se applies_to è TREATMENT.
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


## A cosa si applica davvero questo esito (vedi la nota in cima al file).
func get_effective_applies_to() -> AppliesTo:
	if applies_to == AppliesTo.TREATMENT and medicine_id == &"":
		return AppliesTo.NO_TREATMENT
	return applies_to


## Nome leggibile, usato dall'editor e dai messaggi di controllo.
static func applies_to_name(value: int) -> String:
	match value:
		AppliesTo.TREATMENT:
			return "Un farmaco preciso"
		AppliesTo.CORRECT:
			return "Qualsiasi cura corretta"
		AppliesTo.WRONG_DOSE:
			return "Cura corretta, dose sbagliata"
		AppliesTo.WRONG_DRUG:
			return "Farmaco non adatto"
		AppliesTo.ADVERSE:
			return "Reazione avversa"
		AppliesTo.NO_TREATMENT:
			return "Nessuna cura"
	return "?"
