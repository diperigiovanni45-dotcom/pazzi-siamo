class_name ProntuarioReader
extends DocumentReader
## Il prontuario come oggetto nella stanza: stesso comportamento di DocumentReader,
## ma il documento viene generato dal catalogo medico (sempre allineato ai dati e nella
## lingua corrente). Nell'Inspector dell'Interactable imposta prompt_text a
## "ui.read_prontuario" (è una chiave di traduzione).


func _get_document() -> DocumentData:
	return ProntuarioBuilder.build(MedicalCatalog.get_default())
