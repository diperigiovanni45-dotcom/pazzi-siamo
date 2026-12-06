@tool
extends EditorPlugin

const MainScreen := preload("main_screen.gd")

var _screen: MainScreen


func _enter_tree() -> void:
	_screen = MainScreen.new()
	_screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(_screen)
	_screen.hide()


func _exit_tree() -> void:
	if _screen != null:
		_screen.queue_free()
		_screen = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _screen == null:
		return
	_screen.visible = visible
	if visible:
		_screen.activate()


func _get_plugin_name() -> String:
	return "Giornate"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GraphEdit", "EditorIcons")


## Chiamata da Godot con Ctrl+S e prima di avviare il gioco.
func _save_external_data() -> void:
	if _screen != null:
		_screen.save_if_dirty()


func _get_unsaved_status(for_scene: String) -> String:
	if for_scene == "" and _screen != null and _screen.is_dirty():
		return "Salvare le modifiche alla giornata?"
	return ""
