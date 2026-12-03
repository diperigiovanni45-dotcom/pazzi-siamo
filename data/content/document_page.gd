class_name DocumentPage
extends Resource
## Una pagina di un documento. Titolo e corpo possono essere testo semplice
## oppure chiavi di traduzione (vedi Loc). Il corpo accetta BBCode.

@export var title: String
@export_multiline var body: String
