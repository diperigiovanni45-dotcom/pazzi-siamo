@tool
class_name DayData
extends Resource
## Una giornata clinica: la coda dei pazienti e le risorse a disposizione.
## Si crea con l'editor grafico (scheda "Giornate") e si assegna a ClinicRoom.day.

@export var id: StringName
@export var display_name: String
## Nell'ordine in cui si presentano.
@export var patients: Array[PatientData] = []
@export var time_budget: int = 8
@export var energy_budget: int = 6
@export var pause_between_patients: float = 1.5
## Scorte consegnate all'inizio della giornata (si sommano a quelle rimaste):
## id farmaco -> unità.
@export var stock: Dictionary = {}
@export var treatment_rules: TreatmentRulesData
