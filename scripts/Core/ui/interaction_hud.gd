class_name InteractionHud
extends CanvasLayer
## Mostra il prompt dell'oggetto puntato. Solo presentazione: legge lo stato
## dall'InteractionRaycast e non decide nulla.
##
## Assegna nell'Inspector:
##   raycast      -> il nodo InteractionRaycast del player
##   prompt_label -> la Label del prompt

@export var raycast: InteractionRaycast
@export var prompt_label: Label


func _ready() -> void:
	if raycast == null or prompt_label == null:
		push_error("InteractionHud: assegna 'raycast' e 'prompt_label' nell'Inspector.")
		set_process(false)
		return
	prompt_label.hide()


func _process(_delta: float) -> void:
	var target := raycast.current
	if target == null:
		prompt_label.hide()
		return
	# Letto ogni frame: i prompt dinamici ("Apri" -> "Chiudi") funzionano senza segnali extra.
	prompt_label.text = "[E] " + target.prompt_text
	prompt_label.show()
