class_name SampleCatalog
extends RefCounted
## Catalogo medico di PROVA, costruito in codice da quattro tabelle che ricalcano lo
## schema di design. SOLO sviluppo: serve a far girare e validare il sistema prima di
## avere i dati veri. Le tabelle sono volutamente semplici da sostituire con le tue.
##
## ATTENZIONE: le righe marcate "ASSUNZIONE" sono correzioni MIE ai due vicoli ciechi
## (Antifeb e Uroxin). Sostituiscile con i valori corretti dalla tua tabella.

const SYMPTOMS: Dictionary = {
	"fever": "Febbre",
	"headache": "Mal di testa",
	"fatigue": "Stanchezza",
	"cough": "Tosse",
	"breathing": "Difficoltà respiratoria",
	"nausea": "Nausea",
	"abdominal_pain": "Dolore addominale",
	"vomiting": "Vomito",
	"burning": "Bruciore",
	"dizziness": "Vertigini",
	"weakness": "Debolezza",
}

## I nomi A01..A05 sono segnaposto: il giocatore ha bisogno di nomi comprensibili.
const ALLERGENS: Dictionary = {
	"a01": "Allergene A01",
	"a02": "Allergene A02",
	"a03": "Allergene A03",
	"a04": "Allergene A04",
	"a05": "Allergene A05",
}

const CONDITIONS: Dictionary = {
	"cardiopathy": "Cardiopatia",
	"anticoagulant": "Terapia anticoagulante",
	"renal": "Insufficienza renale",
	"chronic_gastritis": "Gastrite cronica",
	"sedative": "Terapia sedativa",
}

## farmaco: [nome, allergene ("" = nessuno), [controindicazioni]]
const MEDICINES: Dictionary = {
	"rinosal": ["Rinosal", "a01", []],
	"bronchial": ["Bronchial", "a02", ["cardiopathy"]],
	"mucorin": ["Mucorin", "a03", []],
	"bacterin": ["Bacterin", "a01", ["anticoagulant"]],
	"ceforal": ["Ceforal", "a04", ["renal"]],
	"gastrol": ["Gastrol", "a05", []],
	"digestil": ["Digestil", "a02", ["renal"]],
	"enterol": ["Enterol", "a03", []],
	"uroxin": ["Uroxin", "a04", ["renal"]],                       # ASSUNZIONE (era: terapia anticoagulante)
	"cefalgin": ["Cefalgin", "a05", ["cardiopathy"]],
	"antifeb": ["Antifeb", "a04", ["chronic_gastritis"]],         # ASSUNZIONE (era: allergene A01)
	"allergo": ["Allergo", "a02", ["sedative"]],
	"dermalin": ["Dermalin", "a03", []],
	"fentanyl": ["Fentanyl", "", ["cardiopathy", "renal"]],
}

## malattia: [nome, specifico, alternativa, [sintomi]]
const DISEASES: Dictionary = {
	"m01": ["Rinite", "rinosal", "antifeb", ["fever", "headache", "fatigue", "cough"]],
	"m02": ["Bronchite", "bronchial", "mucorin", ["fever", "headache", "fatigue", "cough", "breathing"]],
	"m03": ["Tonsillite", "bacterin", "ceforal", ["fever", "headache", "fatigue"]],
	"m04": ["Gastrite", "gastrol", "digestil", ["nausea", "abdominal_pain", "vomiting", "burning"]],
	"m05": ["Gastroenterite", "enterol", "digestil", ["fever", "nausea", "fatigue", "abdominal_pain", "vomiting", "weakness"]],
	"m06": ["Cistite", "uroxin", "bacterin", ["fever", "fatigue", "abdominal_pain", "burning"]],
	"m07": ["Emicrania", "cefalgin", "antifeb", ["headache", "nausea", "vomiting", "dizziness", "weakness"]],
	"m08": ["Influenza", "bronchial", "mucorin", ["fever", "headache", "fatigue", "cough", "dizziness", "weakness"]],
	"m09": ["Reazione allergica", "allergo", "dermalin", ["burning", "breathing"]],
}

var symptoms: Dictionary = {}    # id -> MedicalTagData
var allergens: Dictionary = {}
var conditions: Dictionary = {}
var medicines: Dictionary = {}   # id -> MedicineData
var diseases: Dictionary = {}    # id -> DiseaseData


func _init() -> void:
	for id in SYMPTOMS:
		symptoms[id] = _make_tag(id, SYMPTOMS[id], MedicalTagData.Kind.SYMPTOM)
	for id in ALLERGENS:
		allergens[id] = _make_tag(id, ALLERGENS[id], MedicalTagData.Kind.ALLERGEN)
	for id in CONDITIONS:
		conditions[id] = _make_tag(id, CONDITIONS[id], MedicalTagData.Kind.CONDITION)

	for id in MEDICINES:
		var row: Array = MEDICINES[id]
		var medicine := MedicineData.new()
		medicine.id = StringName(id)
		medicine.display_name = row[0]
		if row[1] != "":
			medicine.allergen = allergens[row[1]]
		for condition_id in row[2]:
			medicine.contraindications.append(conditions[condition_id])
		medicines[id] = medicine

	for id in DISEASES:
		var row: Array = DISEASES[id]
		var disease := DiseaseData.new()
		disease.id = StringName(id)
		disease.display_name = row[0]
		disease.specific_treatment = medicines[row[1]]
		disease.alternative_treatment = medicines[row[2]]
		for symptom_id in row[3]:
			disease.symptoms.append(symptoms[symptom_id])
		diseases[id] = disease


func get_disease(id: String) -> DiseaseData:
	return diseases[id]


func get_medicine(id: String) -> MedicineData:
	return medicines[id]


func get_symptom(id: String) -> MedicalTagData:
	return symptoms[id]


func get_allergen(id: String) -> MedicalTagData:
	return allergens[id]


func get_condition(id: String) -> MedicalTagData:
	return conditions[id]


func all_diseases() -> Array[DiseaseData]:
	var result: Array[DiseaseData] = []
	for disease in diseases.values():
		result.append(disease)
	return result


func all_medicines() -> Array[MedicineData]:
	var result: Array[MedicineData] = []
	for medicine in medicines.values():
		result.append(medicine)
	return result


func all_allergens() -> Array[MedicalTagData]:
	var result: Array[MedicalTagData] = []
	for tag in allergens.values():
		result.append(tag)
	return result


func all_conditions() -> Array[MedicalTagData]:
	var result: Array[MedicalTagData] = []
	for tag in conditions.values():
		result.append(tag)
	return result


func _make_tag(id: String, display_name: String, kind: MedicalTagData.Kind) -> MedicalTagData:
	var tag := MedicalTagData.new()
	tag.id = StringName(id)
	tag.display_name = display_name
	tag.kind = kind
	return tag
