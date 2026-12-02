class_name Interactable
extends Area3D
## Componente di interazione: si aggiunge come figlio a qualsiasi oggetto
## (porta, documento, cartella clinica, armadietto...).
##
## Aggiungi come figlio un CollisionShape3D che definisce la zona in cui
## il giocatore può "puntare" l'oggetto. La zona deve sporgere leggermente
## DAVANTI alla superficie fisica dell'oggetto, altrimenti il collider
## dell'oggetto stesso la copre e il raycast non la vede.
##
## L'oggetto reagisce collegando il segnale `interacted`: questo componente
## non sa nulla di porte, documenti o pazienti.

## Emesso quando il giocatore preme il tasto di interazione su questo oggetto.
## `interactor` è il nodo che ha interagito (normalmente il FirstPersonController).
signal interacted(interactor: Node)

## Testo mostrato nel prompt a schermo. Può essere cambiato a runtime
## (es. "Apri" -> "Chiudi"): l'HUD lo rilegge ogni frame.
@export var prompt_text: String = "Interagisci"
## Se false l'oggetto non viene proposto e non risponde (es. porta bloccata).
@export var enabled: bool = true


func _ready() -> void:
	# Layer 3 = "interactable". Non rileva nulla: viene solo "visto" dal raycast.
	collision_layer = 0
	set_collision_layer_value(3, true)
	collision_mask = 0


func interact(interactor: Node) -> void:
	if not enabled:
		return
	interacted.emit(interactor)
