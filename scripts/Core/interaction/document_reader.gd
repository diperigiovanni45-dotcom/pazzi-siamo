class_name DocumentReader
extends Node
## Collega un Interactable a un DocumentViewer: quando il giocatore interagisce,
## i controlli del player si bloccano (cursore libero), si apre il documento e, alla
## chiusura, i controlli tornano. Riusabile per qualsiasi oggetto leggibile
## (lettere, cartelle, libri) in entrambe le modalità.
##
## Per documenti generati a runtime (es. il prontuario) crea una sottoclasse e
## sovrascrivi `_get_document()`.
##
## Assegna nell'Inspector:
##   interactable -> l'Interactable dell'oggetto
##   viewer       -> il DocumentViewer della scena
##   document     -> il documento fisso (vuoto se la sottoclasse lo genera)

@export var interactable: Interactable
@export var viewer: DocumentViewer
@export var document: DocumentData


func _ready() -> void:
	if interactable == null or viewer == null:
		push_error("DocumentReader: assegna 'interactable' e 'viewer' nell'Inspector.")
		return
	interactable.interacted.connect(_on_interacted)


## Da sovrascrivere nelle sottoclassi che generano il documento.
func _get_document() -> DocumentData:
	return document


func _on_interacted(interactor: Node) -> void:
	var doc := _get_document()
	if doc == null or doc.pages.is_empty():
		push_warning("DocumentReader: nessun documento da mostrare.")
		return

	var player := interactor as FirstPersonController
	if player == null:
		push_warning("DocumentReader: l'interactor non è un FirstPersonController, i controlli non verranno bloccati.")
	else:
		player.controls_enabled = false
	interactable.enabled = false

	viewer.open(doc)
	await viewer.closed

	interactable.enabled = true
	if player != null:
		player.controls_enabled = true
