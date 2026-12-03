class_name ProntuarioBuilder
extends RefCounted
## Genera il prontuario consultabile dal catalogo medico: nessun testo scritto a mano,
## quindi resta sempre allineato ai dati. Il testo è costruito nella lingua CORRENTE
## al momento della chiamata (ricostruiscilo se cambia la lingua).
##
## Due pagine:
##   Farmaci  -> per ogni farmaco: indicazioni, allergene, controindicazioni
##   Malattie -> per ogni malattia: sintomi, trattamento e alternativa


static func build(catalog: MedicalCatalog) -> DocumentData:
	var document := DocumentData.new()
	document.id = &"prontuario"
	document.title = Loc.text("prontuario.title")
	document.pages.append(_medicines_page(catalog))
	document.pages.append(_diseases_page(catalog))
	return document


static func _medicines_page(catalog: MedicalCatalog) -> DocumentPage:
	var page := DocumentPage.new()
	page.title = Loc.text("prontuario.page_medicines")

	var diseases := _sorted_diseases(catalog)
	var blocks := PackedStringArray()
	for medicine in _sorted_medicines(catalog):
		var indications := PackedStringArray()
		for disease in diseases:
			if disease.specific_treatment != null and disease.specific_treatment.id == medicine.id:
				indications.append("%s (%s)" % [Loc.text(disease.display_name), Loc.text("prontuario.specific")])
			if disease.alternative_treatment != null and disease.alternative_treatment.id == medicine.id:
				indications.append("%s (%s)" % [Loc.text(disease.display_name), Loc.text("prontuario.alternative_short")])
		var indications_text := ", ".join(indications) if not indications.is_empty() else Loc.text("prontuario.special_use")

		var allergen_text := Loc.text("prontuario.none_m")
		if medicine.allergen != null:
			allergen_text = Loc.text(medicine.allergen.display_name)

		var contraindication_names := PackedStringArray()
		for condition in medicine.contraindications:
			contraindication_names.append(Loc.text(condition.display_name))
		var contraindications_text := ", ".join(contraindication_names) if not contraindication_names.is_empty() else Loc.text("prontuario.none_f")

		blocks.append("[b]%s[/b]\n%s: %s\n%s: %s\n%s: %s" % [
			Loc.text(medicine.display_name),
			Loc.text("prontuario.indications"), indications_text,
			Loc.text("prontuario.allergen"), allergen_text,
			Loc.text("prontuario.contraindications"), contraindications_text,
		])
	page.body = "\n\n".join(blocks)
	return page


static func _diseases_page(catalog: MedicalCatalog) -> DocumentPage:
	var page := DocumentPage.new()
	page.title = Loc.text("prontuario.page_diseases")

	var blocks := PackedStringArray()
	for disease in _sorted_diseases(catalog):
		var symptom_names := PackedStringArray()
		for symptom in disease.symptoms:
			symptom_names.append(Loc.text(symptom.display_name))
		var specific_name := Loc.text(disease.specific_treatment.display_name) if disease.specific_treatment != null else "-"
		var alternative_name := Loc.text(disease.alternative_treatment.display_name) if disease.alternative_treatment != null else "-"
		blocks.append("[b]%s[/b]\n%s: %s\n%s: %s  |  %s: %s" % [
			Loc.text(disease.display_name),
			Loc.text("prontuario.symptoms"), ", ".join(symptom_names),
			Loc.text("prontuario.treatment"), specific_name,
			Loc.text("prontuario.alternative"), alternative_name,
		])
	page.body = "\n\n".join(blocks)
	return page


static func _sorted_medicines(catalog: MedicalCatalog) -> Array[MedicineData]:
	var list := catalog.all_medicines()
	list.sort_custom(func(a: MedicineData, b: MedicineData) -> bool:
		return Loc.text(a.display_name).naturalnocasecmp_to(Loc.text(b.display_name)) < 0)
	return list


static func _sorted_diseases(catalog: MedicalCatalog) -> Array[DiseaseData]:
	var list := catalog.all_diseases()
	list.sort_custom(func(a: DiseaseData, b: DiseaseData) -> bool:
		return Loc.text(a.display_name).naturalnocasecmp_to(Loc.text(b.display_name)) < 0)
	return list
