@tool
class_name MedicineData
extends Resource
## Definizione di un medicinale. L'id coincide con l'item_id usato nell'inventario di GameState.

## Dosi astratte, non milligrammi: il gioco non è un simulatore medico.
enum Dose { LOW, STANDARD, HIGH }

@export var id: StringName
@export var display_name: String
@export_multiline var description: String

@export_group("Sicurezza")
## Allergene contenuto nel farmaco (vuoto = nessuno).
@export var allergen: MedicalTagData
## Condizioni/terapie con cui il farmaco è controindicato.
@export var contraindications: Array[MedicalTagData] = []

@export_group("Dose")
## L'unica dose corretta per questo farmaco: le altre danno l'esito "dose sbagliata".
@export var correct_dose: Dose = Dose.STANDARD


## Quante unità di scorta consuma una somministrazione.
## Dose più bassa = si risparmia, ma può non bastare (lo decidono gli OutcomeData).
static func units_for(dose: Dose) -> int:
	match dose:
		Dose.LOW:
			return 1
		Dose.STANDARD:
			return 2
		Dose.HIGH:
			return 3
	return 1
