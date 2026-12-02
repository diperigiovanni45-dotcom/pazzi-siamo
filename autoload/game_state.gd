extends Node
## GameState (Autoload)
##
## Contiene SOLO dati persistenti e segnali di cambiamento:
## flag di mondo, fatti noti a ciascun personaggio, inventario, indice del capitolo.
## Nessuna logica di gameplay: chi decide COSA succede sono le scene/modalità.
##
## Convenzione dei flag (registrarli in docs/FLAGS.md):
##   doctor.*        eventi/scelte della modalità medico
##   inspector.*     eventi/scelte della modalità ispettore
##   world.*         verità oggettive del mondo di gioco
##   bonus.*         vantaggi OPZIONALI generati da una modalità per l'altra
##   patient.<id>.*  stato di un paziente (es. patient.rossi.trust)
##
## REGOLA ANTI SOFT-LOCK: il percorso critico di una modalità non deve mai
## leggere flag "bonus.*" o "doctor.*"/"inspector.*" dell'altra modalità.

enum Character { DOCTOR, INSPECTOR }

signal flag_changed(flag: StringName, value: Variant)
signal fact_learned(character: Character, fact_id: StringName)
signal inventory_changed(item_id: StringName, amount: int)

const SAVE_PATH := "user://savegame.save"
const SAVE_VERSION := 1
## Usati solo in debug per intercettare refusi nei nomi dei flag.
const FLAG_PREFIXES: PackedStringArray = ["doctor.", "inspector.", "world.", "bonus.", "patient."]

## Posizione nella campagna (letta da SceneManager).
var chapter_index: int = 0

# Dictionary non tipizzati di proposito: si serializzano in modo più prevedibile.
var _flags: Dictionary = {}      # flag (StringName) -> Variant (bool, int, ...)
var _facts: Dictionary = {}      # Character (int) -> { fact_id: true }
var _inventory: Dictionary = {}  # item_id (StringName) -> int


func _init() -> void:
	_reset_data()


# --- Nuova partita -----------------------------------------------------------

func new_game() -> void:
	_reset_data()


func _reset_data() -> void:
	chapter_index = 0
	_flags = {}
	_inventory = {}
	_facts = {}
	for character in Character.values():
		_facts[character] = {}


# --- Flag --------------------------------------------------------------------

func set_flag(flag: StringName, value: Variant = true) -> void:
	_validate_flag(flag)
	if _flags.has(flag) and _flags[flag] == value:
		return
	_flags[flag] = value
	flag_changed.emit(flag, value)


func get_flag(flag: StringName, default: Variant = false) -> Variant:
	return _flags.get(flag, default)


## Vero se il flag esiste ed è "truthy" (true, int != 0, ...).
func has_flag(flag: StringName) -> bool:
	return bool(_flags.get(flag, false))


## Utile per contatori come la fiducia dei pazienti. Ritorna il nuovo valore.
func add_to_flag(flag: StringName, delta: int) -> int:
	var new_value: int = int(_flags.get(flag, 0)) + delta
	set_flag(flag, new_value)
	return new_value


# --- Fatti noti per personaggio ---------------------------------------------
# Servono a sbloccare opzioni di dialogo/interazione. NON tracciano cosa sa il
# giocatore (quello lo sa già lui), ma cosa sa il personaggio che sta controllando.

func learn_fact(character: Character, fact_id: StringName) -> void:
	var known: Dictionary = _facts[character]
	if known.has(fact_id):
		return
	known[fact_id] = true
	fact_learned.emit(character, fact_id)


func knows_fact(character: Character, fact_id: StringName) -> bool:
	return (_facts[character] as Dictionary).has(fact_id)


# --- Inventario / scorte -----------------------------------------------------

func get_item_count(item_id: StringName) -> int:
	return int(_inventory.get(item_id, 0))


func add_item(item_id: StringName, amount: int = 1) -> void:
	_set_item_count(item_id, get_item_count(item_id) + amount)


## Ritorna false (senza modificare nulla) se non ce n'è abbastanza.
func consume_item(item_id: StringName, amount: int = 1) -> bool:
	var current := get_item_count(item_id)
	if current < amount:
		return false
	_set_item_count(item_id, current - amount)
	return true


func _set_item_count(item_id: StringName, amount: int) -> void:
	amount = maxi(amount, 0)
	if amount == 0:
		_inventory.erase(item_id)
	else:
		_inventory[item_id] = amount
	inventory_changed.emit(item_id, amount)


# --- Salvataggio -------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"chapter_index": chapter_index,
		"flags": _flags.duplicate(true),
		"facts": _facts.duplicate(true),
		"inventory": _inventory.duplicate(true),
	}


## Ritorna false se i dati non sono validi (lo stato corrente viene lasciato intatto).
func from_dict(data: Dictionary) -> bool:
	if int(data.get("version", 0)) != SAVE_VERSION:
		push_warning("GameState: versione di salvataggio non supportata (%s)." % str(data.get("version")))
		return false
	_reset_data()
	chapter_index = int(data.get("chapter_index", 0))
	_flags = (data.get("flags", {}) as Dictionary).duplicate(true)
	_inventory = (data.get("inventory", {}) as Dictionary).duplicate(true)
	var saved_facts: Dictionary = data.get("facts", {})
	for character in Character.values():
		_facts[character] = (saved_facts.get(character, {}) as Dictionary).duplicate(true)
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Scrive su file temporaneo e poi rinomina: un crash a metà scrittura
## non corrompe il salvataggio precedente.
func save_game() -> bool:
	var tmp_path := SAVE_PATH + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_error("GameState: impossibile scrivere il salvataggio (%s)." % error_string(FileAccess.get_open_error()))
		return false
	# var_to_str è testuale (leggibile per il debug) e mantiene la distinzione int/float,
	# a differenza di JSON che trasformerebbe ogni numero in float.
	file.store_string(var_to_str(to_dict()))
	file.close()
	var err := DirAccess.rename_absolute(tmp_path, SAVE_PATH)
	if err != OK:
		push_error("GameState: rinomina del salvataggio fallita (%s)." % error_string(err))
		return false
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var parsed: Variant = str_to_var(FileAccess.get_file_as_string(SAVE_PATH))
	if not (parsed is Dictionary):
		push_error("GameState: file di salvataggio illeggibile.")
		return false
	return from_dict(parsed)


# --- Interni -----------------------------------------------------------------

func _validate_flag(flag: StringName) -> void:
	if not OS.is_debug_build():
		return
	for prefix in FLAG_PREFIXES:
		if String(flag).begins_with(prefix):
			return
	push_warning("GameState: il flag '%s' non ha un prefisso valido. Registralo in docs/FLAGS.md." % flag)
