@tool
class_name DiseaseData
extends Resource
## Una malattia: i suoi sintomi e i due farmaci corretti (specifico e alternativa).
## Entrambi i farmaci contano come "corretti" per l'esito: l'alternativa serve quando
## lo specifico è controindicato per il paziente o è finito in scorta.

@export var id: StringName
@export var display_name: String
@export var symptoms: Array[MedicalTagData] = []
@export var specific_treatment: MedicineData
@export var alternative_treatment: MedicineData
