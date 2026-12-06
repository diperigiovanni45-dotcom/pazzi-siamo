@tool
class_name RecordEntry
extends Resource
## Una voce della cartella clinica (allergie, terapia precedente, ...).
##
## ATTENZIONE: le Resource sono condivise e restano in cache per tutta la
## sessione di gioco. Non modificare MAI questi campi a runtime: lo stato
## "voce recuperata" vive in ConsultationSession.

@export var id: StringName
## Etichetta mostrata nella cartella, es. "Allergie".
@export var label: String
## Il contenuto reale della voce.
@export_multiline var value: String
## Se true la voce è illeggibile/assente finché il giocatore non la recupera
## con una domanda (ConsultationAction.record_entry_id).
@export var is_missing: bool = false
