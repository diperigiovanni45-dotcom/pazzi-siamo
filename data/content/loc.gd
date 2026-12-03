class_name Loc
extends RefCounted
## Localizzazione leggera, senza Autoload e senza import di Godot.
##
## I testi stanno in un file ConfigFile per lingua (data/content/text/<lingua>.cfg):
## la sezione è la categoria e la chiave è l'id, quindi la chiave di traduzione è
## "<sezione>.<chiave>" (es. "ui.administer", "medicine.mucorin", "symptom.fever").
##
## REGOLA DEL PROGETTO: ogni stringa mostrata al giocatore può essere sia testo semplice
## sia una chiave di traduzione. Lo strato di presentazione la passa SEMPRE da Loc.text():
## se è una chiave viene tradotta, altrimenti resta com'è.
##
## Per aggiungere una lingua: crea il file <lingua>.cfg e aggiungila a LANGUAGES.
##
## ATTENZIONE ALL'ESPORTAZIONE: i file .cfg non sono risorse importate. Nelle impostazioni
## di esportazione (scheda Risorse) aggiungi a "Filtri per esportare file non-risorsa":
##   data/content/*, data/content/text/*

const LANGUAGES: PackedStringArray = ["it", "en"]
const TEXT_PATH := "res://data/content/text/%s.cfg"

static var _loaded: bool = false
static var _translations: Dictionary = {}  # lingua -> Translation


## Traduce `key_or_text` nella lingua corrente. Se non è una chiave nota la restituisce invariata.
static func text(key_or_text: String) -> String:
	_ensure_loaded()
	return String(TranslationServer.translate(StringName(key_or_text)))


static func set_language(language: String) -> void:
	_ensure_loaded()
	TranslationServer.set_locale(language)


static func get_language() -> String:
	return TranslationServer.get_locale()


## Elenca "lingua: chiave" per ogni chiave mancante in almeno una lingua.
static func find_missing(keys: PackedStringArray) -> PackedStringArray:
	_ensure_loaded()
	var missing := PackedStringArray()
	for language in LANGUAGES:
		var translation: Translation = _translations.get(language)
		for key in keys:
			if translation == null or translation.get_message(StringName(key)) == &"":
				missing.append("%s: %s" % [language, key])
	return missing


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for language in LANGUAGES:
		var path := TEXT_PATH % language
		var config := ConfigFile.new()
		var err := config.load(path)
		if err != OK:
			push_error("Loc: impossibile leggere '%s' (%s). Per le build esportate controlla il filtro dei file non-risorsa." % [path, error_string(err)])
			continue
		var translation := Translation.new()
		translation.locale = language
		for section in config.get_sections():
			for key in config.get_section_keys(section):
				translation.add_message(StringName("%s.%s" % [section, key]), StringName(str(config.get_value(section, key))))
		TranslationServer.add_translation(translation)
		_translations[language] = translation
