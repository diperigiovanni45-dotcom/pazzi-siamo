@tool
class_name TreatmentRulesData
extends Resource
## Parametri di bilanciamento delle regole mediche, modificabili dall'Inspector
## senza toccare il codice. Gli esiti generici sono normali OutcomeData: di ciascuno
## contano lo stato del paziente, le variazioni di reputazione e il testo
## (medicine_id e dose vengono ignorati).
##
## Gli `outcomes` scritti a mano su un PatientData hanno sempre la precedenza.

@export_group("Esiti generici")
## Farmaco corretto (specifico o alternativa) alla dose giusta, senza reazioni avverse.
@export var correct: OutcomeData
## Farmaco corretto ma dose sbagliata (troppo bassa o troppo alta): esito intermedio.
@export var wrong_dose: OutcomeData
## Farmaco non indicato per la malattia (ma senza reazione avversa).
@export var wrong_drug: OutcomeData
## Allergene o controindicazione: ha la precedenza su tutto il resto.
@export var adverse: OutcomeData
## Paziente congedato senza cura.
@export var no_treatment: OutcomeData

@export_group("Domande standard sulla cartella")
## Costo delle domande generate automaticamente per le voci "Allergie" e
## "Condizioni e terapie" quando non sono scritte in cartella.
@export var record_question_time_cost: int = 1
@export var record_question_energy_cost: int = 0
