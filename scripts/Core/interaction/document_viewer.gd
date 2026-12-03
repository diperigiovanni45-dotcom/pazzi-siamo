class_name DocumentViewer
extends CanvasLayer
## Visualizzatore di documenti a pagine, condiviso da clinica e investigazione.
## Costruito interamente da codice: basta un CanvasLayer con questo script.
## (Come ConsultationUi: lo sostituiremo con una scena disegnata quando l'API sarà stabile.)
##
## Sta sopra le altre interfacce (layer 10) e ne blocca i click: si può aprire anche
## mentre è aperta la UI del consulto. Si chiude con ESC (azioni "ui_cancel" o "pause").
##
## NON tocca Input.mouse_mode e non blocca il player: chi lo apre da un oggetto del
## mondo usa DocumentReader, che disattiva i controlli del FirstPersonController.

signal closed

var _document: DocumentData
var _page_index: int = 0

var _title: Label
var _page_title: Label
var _body: RichTextLabel
var _prev_button: Button
var _next_button: Button
var _counter: Label
var _close_button: Button


func _ready() -> void:
	layer = 10
	_build_layout()
	hide()


func is_open() -> bool:
	return visible


## Ritorna false (senza aprire nulla) se il documento è nullo o senza pagine.
func open(document: DocumentData) -> bool:
	if document == null or document.pages.is_empty():
		push_warning("DocumentViewer: documento nullo o senza pagine.")
		return false
	_document = document
	_page_index = 0
	_close_button.text = Loc.text("ui.viewer_close")
	_prev_button.text = "< " + Loc.text("ui.viewer_prev")
	_next_button.text = Loc.text("ui.viewer_next") + " >"
	_title.text = Loc.text(document.title)
	_show_page()
	show()
	return true


func close() -> void:
	if not visible:
		return
	hide()
	_document = null
	closed.emit()


# `_input` (e non `_unhandled_input`) per intercettare ESC prima del controller del player.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


func _show_page() -> void:
	var page := _document.pages[_page_index]
	_page_title.text = Loc.text(page.title)
	_body.text = Loc.text(page.body)
	_body.scroll_to_line(0)
	_counter.text = Loc.text("ui.viewer_page") % [_page_index + 1, _document.pages.size()]
	_prev_button.disabled = _page_index <= 0
	_next_button.disabled = _page_index >= _document.pages.size() - 1


func _change_page(delta: int) -> void:
	if _document == null:
		return
	_page_index = clampi(_page_index + delta, 0, _document.pages.size() - 1)
	_show_page()


func _build_layout() -> void:
	# Sfondo scuro che blocca i click sulle interfacce sottostanti.
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.65)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	add_child(panel)
	panel.anchor_left = 0.12
	panel.anchor_right = 0.88
	panel.anchor_top = 0.08
	panel.anchor_bottom = 0.92
	panel.offset_left = 0.0
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	root.add_child(_title)

	_page_title = Label.new()
	_page_title.add_theme_font_size_override("font_size", 20)
	root.add_child(_page_title)

	root.add_child(HSeparator.new())

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = true
	_body.fit_content = false
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override("normal_font_size", 18)
	_body.add_theme_font_size_override("bold_font_size", 18)
	root.add_child(_body)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	root.add_child(buttons)

	_prev_button = Button.new()
	_prev_button.pressed.connect(_change_page.bind(-1))
	buttons.add_child(_prev_button)

	_counter = Label.new()
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(_counter)

	_next_button = Button.new()
	_next_button.pressed.connect(_change_page.bind(1))
	buttons.add_child(_next_button)

	_close_button = Button.new()
	_close_button.pressed.connect(close)
	buttons.add_child(_close_button)
