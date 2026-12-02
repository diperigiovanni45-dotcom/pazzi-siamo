extends Node
## SceneManager (Autoload)
##
## - Cambio scena con dissolvenza in nero.
## - Sequenza della campagna (alternanza giorno/notte).
##
## Non possiede stato proprio: la posizione nella campagna vive in
## GameState.chapter_index, così viene salvata automaticamente.
##
## Registrare DOPO GameState nell'elenco degli Autoload.

signal scene_change_started(path: String)
signal scene_change_finished(path: String)

const FADE_LAYER := 100

## Sequenza della campagna: un percorso di scena per capitolo.
## VUOTA di proposito: riempila man mano che crei le scene reali, per esempio
## alternando la scena clinica e quella investigativa (che leggerà
## GameState.chapter_index per sapere quale giornata/notte caricare).
const CAMPAIGN: Array[String] = [
	# "res://modes/clinic/scenes/clinic_session.tscn",
	# "res://modes/investigation/levels/orphanage.tscn",
]

var _fade_rect: ColorRect
var _tween: Tween
var _is_changing: bool = false


func _ready() -> void:
	# Deve funzionare anche a gioco in pausa (es. cambio scena dal menu di pausa).
	process_mode = Node.PROCESS_MODE_ALWAYS

	var layer := CanvasLayer.new()
	layer.layer = FADE_LAYER
	add_child(layer)

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade_rect)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)


# --- Cambio scena ------------------------------------------------------------

## Usare con `await` solo se serve sapere quando è finita la transizione.
func change_scene(path: String, fade_duration: float = 0.4) -> void:
	if _is_changing:
		push_warning("SceneManager: cambio scena già in corso, richiesta ignorata (%s)." % path)
		return
	if not ResourceLoader.exists(path):
		push_error("SceneManager: la scena '%s' non esiste." % path)
		return

	_is_changing = true
	scene_change_started.emit(path)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP  # blocca i click durante la transizione

	await _fade_to(1.0, fade_duration)

	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("SceneManager: caricamento di '%s' fallito (%s)." % [path, error_string(err)])
	else:
		# Il cambio effettivo avviene a fine frame: aspettiamo che la nuova scena sia pronta.
		await get_tree().process_frame
		await get_tree().process_frame

	await _fade_to(0.0, fade_duration)

	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_changing = false
	scene_change_finished.emit(path)


func _fade_to(alpha: float, duration: float) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	if duration <= 0.0:
		_fade_rect.color.a = alpha
		return
	_tween = create_tween()
	_tween.tween_property(_fade_rect, "color:a", alpha, duration)
	await _tween.finished


# --- Campagna ----------------------------------------------------------------

## "Nuova partita".
func start_campaign() -> void:
	GameState.new_game()
	_go_to_chapter(0)


## "Continua": riprende dal capitolo salvato in GameState (dopo load_game()).
func continue_campaign() -> void:
	_go_to_chapter(GameState.chapter_index)


## Chiamata dalla scena corrente quando il capitolo è finito.
## Salva automaticamente: i capitoli sono i punti di salvataggio sicuri.
func advance_campaign() -> void:
	GameState.chapter_index += 1
	GameState.save_game()
	_go_to_chapter(GameState.chapter_index)


func _go_to_chapter(index: int) -> void:
	if index < 0 or index >= CAMPAIGN.size():
		push_warning("SceneManager: capitolo %d non definito in CAMPAIGN (fine del gioco o lista vuota)." % index)
		return
	change_scene(CAMPAIGN[index])
