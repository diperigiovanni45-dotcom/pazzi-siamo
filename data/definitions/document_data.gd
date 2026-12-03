class_name DocumentData
extends Resource
## Un documento consultabile (prontuario, lettera, cartella, ...) mostrato da DocumentViewer.
## Per ora solo testo; le immagini (fotografie) verranno aggiunte quando servirà il lato ispettore.

@export var id: StringName
@export var title: String
@export var pages: Array[DocumentPage] = []
