@tool
class_name MedicalTagData
extends Resource
## Etichetta medica riutilizzabile: un sintomo, un allergene o una condizione/terapia.
##
## Nelle altre risorse si usa un RIFERIMENTO DIRETTO a questa Resource (non un id
## testuale): nell'editor non si può scrivere un id sbagliato e il nome mostrato al
## giocatore sta in un solo posto.

enum Kind { SYMPTOM, ALLERGEN, CONDITION }

@export var id: StringName
@export var display_name: String
@export var kind: Kind = Kind.SYMPTOM
