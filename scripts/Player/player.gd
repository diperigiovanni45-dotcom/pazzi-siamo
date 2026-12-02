class_name FirstPersonController
extends CharacterBody3D
## Controller in prima persona condiviso da entrambe le modalità di gioco.
## REGOLA: questo è l'UNICO script che modifica Input.mouse_mode.
## Chi vuole il cursore libero (es. UI del consulto) imposta `controls_enabled = false`.

## Azioni che devono esistere nell'Input Map.
const REQUIRED_ACTIONS: Array[StringName] = [
	&"Up", &"Down", &"Left", &"Right",
	&"Sprint", &"interact", &"pause",
]

signal controls_enabled_changed(enabled: bool)

@export_group("Movimento")
@export var walk_speed: float = 3.0
@export var sprint_speed: float = 5.0
var speed = walk_speed
@export var can_sprint: bool = true
## Quanto in fretta si raggiunge la velocità target (unità/s²).
@export var acceleration: float = 20.0

@export_group("Sguardo")
@export_range(0.0005, 0.01, 0.0005) var mouse_sensitivity: float = 0.002
## Limite massimo guardando verso l'alto.
@export_range(0.0, 89.0) var max_pitch_up_degrees: float = 80.0
## Limite massimo guardando verso il basso.
@export_range(0.0, 89.0) var max_pitch_down_degrees: float = 60.0

@export_group("Head Bob")
@export var head_bob_enabled: bool = true
## Cicli completi (sinistra-destra = 2 passi) al secondo alla velocità di camminata.
@export var bob_frequency: float = 1.6
## Ampiezza dell'oscillazione verticale (metri).
@export var bob_vertical_amplitude: float = 0.04
## Ampiezza dell'oscillazione laterale (metri).
@export var bob_horizontal_amplitude: float = 0.02
## Inclinazione laterale della camera a ogni passo (gradi). 0 = disattivato.
@export var bob_roll_degrees: float = 0.4
## Velocità con cui la camera si adegua / torna a riposo (più alto = più reattivo).
@export var bob_smoothing: float = 10.0

@export_group("Animazioni")
@export var animation_player: AnimationPlayer
@export var idle_anim: StringName = &"idle"
@export var walk_anim: StringName = &"walk"
@export var anim_blend_time: float = 0.2

## Se false: niente movimento né sguardo, cursore libero, interazione disattivata.
var controls_enabled: bool = true:
	set(value):
		if controls_enabled == value:
			return
		controls_enabled = value
		if is_node_ready():
			_apply_controls_state()
		controls_enabled_changed.emit(value)

var _pitch: float = 0.0
var _is_focused: bool = false
var _rest_yaw: float = 0.0
var _rest_pitch: float = 0.0
var _bob_time: float = 0.0
var _head_rest_position: Vector3

@onready var _camera: Node3D = $doc/Camera3D
@onready var _interaction: InteractionRaycast = $doc/Camera3D/InteractionRaycast


func _ready() -> void:
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			push_error("FirstPersonController: azione mancante nell'Input Map: '%s'." % action)
	_head_rest_position = _camera.position
	_apply_controls_state()


func _unhandled_input(event: InputEvent) -> void:
	# TEMPORANEO (solo debug): ESC libera/riprende il mouse per poter chiudere la finestra di test.
	# Verrà sostituito dal menu di pausa.
	if OS.is_debug_build() and event.is_action_pressed(&"pause"):
		controls_enabled = not controls_enabled
		return

	if not controls_enabled:
		return

	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-motion.relative.x * mouse_sensitivity)
		# Pitch positivo = sguardo verso l'alto.
		_pitch = clampf(
			_pitch - motion.relative.y * mouse_sensitivity,
			-deg_to_rad(max_pitch_down_degrees),
			deg_to_rad(max_pitch_up_degrees)
		)
		_camera.rotation.x = _pitch

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var target_velocity := Vector3.ZERO
	if controls_enabled:
		var input_dir := -Input.get_vector(&"Left", &"Right", &"Up", &"Down")
		var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
		speed = walk_speed
		if can_sprint and Input.is_action_pressed(&"Sprint"):
			speed = sprint_speed
		target_velocity = direction * speed

	velocity.x = move_toward(velocity.x, target_velocity.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, acceleration * delta)
	move_and_slide()
	_update_head_bob(delta)
	_update_animation()


func _update_animation() -> void:
	if not animation_player:
		return

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()

	if is_on_floor() and horizontal_speed > 0.1:
		if animation_player.current_animation != walk_anim:
			animation_player.play(walk_anim, anim_blend_time)
		# La velocità dell'animazione segue la velocità reale (utile con lo sprint)
		animation_player.speed_scale = clamp(horizontal_speed / speed, 0.5, 1.6)
	else:
		if animation_player.current_animation != idle_anim:
			animation_player.play(idle_anim, anim_blend_time)
		animation_player.speed_scale = 1.0

func _update_head_bob(delta: float) -> void:
	var target_position := _head_rest_position
	var target_roll := 0.0

	if head_bob_enabled and controls_enabled and is_on_floor():
		var horizontal_speed := Vector2(velocity.x, velocity.z).length()
		if horizontal_speed > 0.1:
			# La frequenza cresce con la velocità (sprint = passi più rapidi).
			_bob_time += delta * bob_frequency * (horizontal_speed / walk_speed)
			var phase := _bob_time * TAU
			# Verticale a frequenza doppia: un "rimbalzo" per ogni passo.
			target_position.y += sin(phase * 2.0) * bob_vertical_amplitude
			target_position.x += sin(phase) * bob_horizontal_amplitude
			target_roll = sin(phase) * deg_to_rad(bob_roll_degrees)

	var weight := 1.0 - exp(-bob_smoothing * delta)
	_camera.position = _camera.position.lerp(target_position, weight)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, weight)


func _apply_controls_state() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if controls_enabled else Input.MOUSE_MODE_VISIBLE
	_interaction.enabled = controls_enabled
	
# --- Modalità focus (consulto, documenti a schermo intero, ...) -----------------

## Blocca i controlli, libera il cursore e ruota il personaggio verso `look_target`
## (conta solo la sua POSIZIONE). Il giocatore non si sposta: girano corpo e testa.
## Usare con `await` per sapere quando ha finito.
func enter_focus(look_target: Node3D, duration: float = 0.7) -> void:
	if _is_focused:
		return
	_is_focused = true
	controls_enabled = false
	_rest_yaw = rotation.y
	_rest_pitch = _pitch

	var to_target := look_target.global_position - _camera.global_position
	var horizontal_distance := Vector2(to_target.x, to_target.z).length()
	var limit := deg_to_rad(max_pitch_up_degrees)
	var target_yaw := atan2(to_target.x, to_target.z)
	var target_pitch := clampf(atan2(to_target.y, horizontal_distance), -limit, limit)
	await _turn_to(target_yaw, target_pitch, duration)


## Riporta lo sguardo dov'era prima del focus e restituisce i controlli.
func exit_focus(duration: float = 0.7) -> void:
	if not _is_focused:
		return
	await _turn_to(_rest_yaw, _rest_pitch, duration)
	_is_focused = false
	controls_enabled = true


func _turn_to(target_yaw: float, target_pitch: float, duration: float) -> void:
	var start_yaw := rotation.y
	var start_pitch := _pitch
	var step := func(t: float) -> void:
		rotation.y = lerp_angle(start_yaw, target_yaw, t)
		_pitch = lerpf(start_pitch, target_pitch, t)
		_camera.rotation.x = _pitch
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(step, 0.0, 1.0, duration)
	await tween.finished
