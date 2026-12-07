@tool
class_name ConsultationAction
extends Resource
## Un'azione eseguibile durante il consulto: un esame o una domanda.
## Un unico tipo di dato per entrambi: cambia solo la categoria mostrata dalla UI.

enum Kind { EXAM, QUESTION }
## ANY = sempre; AT_LEAST = solo se il giudizio del paziente >= soglia;
## BELOW = solo se il giudizio è < soglia (utile per la versione "rancorosa" di una battuta).
enum OpinionGate { ANY, AT_LEAST, BELOW }

@export var id: StringName
@export var kind: Kind = Kind.EXAM
@export var label: String
@export_multiline var result_text: String

@export_group("Costo")
@export var time_cost: int = 1
@export var energy_cost: int = 0

@export_group("Condizioni di disponibilità")
## Se valorizzato: l'azione ESISTE solo se quella voce della cartella è mancante,
## e usandola la voce viene recuperata. Con cartella integra la domanda non compare.
@export var record_entry_id: StringName
@export var opinion_gate: OpinionGate = OpinionGate.ANY
@export var opinion_threshold: float = 0.0
## Il medico deve conoscere questo fatto (GameState, personaggio DOCTOR).
@export var requires_fact: StringName
## Questo flag deve essere attivo (es. un "bonus.*" generato dall'altra modalità).
@export var requires_flag: StringName

@export_group("Effetti")
@export var facts_to_learn: Array[StringName] = []
## nome flag -> valore. Esempio: { "bonus.water_hint": true }
@export var flags_to_set: Dictionary = {}
## Sintomi che questa azione porta alla luce (restano "noti" per il resto del consulto).
@export var reveals_symptoms: Array[MedicalTagData] = []
## Come sopra, ma per id di catalogo (scritto dall'editor grafico).
@export var reveals_symptom_ids: Array[StringName] = []
## Cambia la reputazione del medico quando l'azione viene eseguita (anche negativo).
## Vale dal paziente successivo, perché il giudizio si calcola a inizio consulto.
@export var competence_delta: int = 0
@export var compassion_delta: int = 0
