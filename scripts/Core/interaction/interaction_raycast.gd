class_name InteractionRaycast
extends RayCast3D
## Individua l'Interactable puntato dalla camera e gestisce il tasto di interazione.
## Va posto come figlio della Camera3D. Si configura da solo (lunghezza, layer):
## non servono impostazioni manuali nell'Inspector oltre a `reach` se vuoi cambiarlo.
##
## Il layer 1 (world) è nella maschera di proposito: muri e oggetti solidi
## impediscono di interagire con ciò che sta dietro.

@export var reach: float = 2.0
@export var interact_action: StringName = &"interact"

## Interactable attualmente puntato (null se nessuno). Letto dall'HUD.
var current: Interactable = null


func _ready() -> void:
	target_position = Vector3(0.0, 0.0, -reach)
	collide_with_areas = true
	collide_with_bodies = true
	collision_mask = 0
	set_collision_mask_value(1, true)  # world
	set_collision_mask_value(3, true)  # interactable


func _physics_process(_delta: float) -> void:
	var found: Interactable = null
	# Se il raycast è disattivato (controlli bloccati) il focus viene azzerato.
	if enabled and is_colliding():
		var hit := get_collider() as Interactable
		if hit != null and hit.enabled:
			found = hit
	current = found


func _unhandled_input(event: InputEvent) -> void:
	if current != null and event.is_action_pressed(interact_action):
		# `owner` è la radice della scena che contiene questo nodo (il player).
		current.interact(owner)
		get_viewport().set_input_as_handled()
