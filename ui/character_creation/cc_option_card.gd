class_name CCOptionCard
extends PanelContainer

## CCOptionCard — tarjeta de una opción de las elecciones (componente local, Spike 30c).
##
## Contrato:
##   - Nunca accede a sistemas core ni a autoloads de juego: recibe textos ya traducidos.
##   - `pressed` se emite con clic, Enter y Espacio.
##   - `previewed` se emite al recibir foco o hover: la View enseña con ello lo que sumaría
##     la opción en la hoja de habilidades.
##   - Estados: normal, enfocada y elegida (borde de acento y fondo de selección).

signal pressed
signal previewed

var option_key: String = ""
var is_selected: bool = false

var _title: Label = null
var _extra: Label = null
var _chips: HFlowContainer = null
var _detail: Label = null
var _is_static: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", UITokens.SPACE_SM)
	box.add_child(head)
	_title = _make_label(UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title)
	_extra = _make_label(UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
	head.add_child(_extra)

	_detail = _make_label(UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.visible = false
	box.add_child(_detail)

	_chips = HFlowContainer.new()
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chips.add_theme_constant_override("h_separation", UITokens.SPACE_XS)
	_chips.add_theme_constant_override("v_separation", UITokens.SPACE_XS)
	box.add_child(_chips)

	focus_entered.connect(_on_focus_changed)
	focus_exited.connect(_on_focus_changed)
	mouse_entered.connect(func() -> void: previewed.emit())
	focus_entered.connect(func() -> void: previewed.emit())


func _ready() -> void:
	_refresh_style()


## Textos ya traducidos. `chips`: [{text, positive}] (positive = suma algo; si no, gris).
## `extra_text` va a la derecha del título (riqueza, valor de la técnica…).
func setup(key: String, title_text: String, chips: Array, extra_text: String, selected: bool) -> void:
	option_key = key
	is_selected = selected
	_title.text = title_text
	_extra.text = extra_text
	_extra.visible = extra_text != ""
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	for chip: Dictionary in chips:
		_chips.add_child(_make_chip(str(chip.get("text", "")), bool(chip.get("positive", false))))
	_chips.visible = not chips.is_empty()
	_refresh_style()


## Texto explicativo bajo el título (ya traducido; "" lo oculta).
func set_detail(text: String) -> void:
	_detail.text = text
	_detail.visible = text != ""


## Tarjeta informativa: no se elige ni recibe foco (p. ej. el arma fija de un oficio).
func make_static() -> void:
	_is_static = true
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	if _is_static:
		return
	var clicked: bool = event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if clicked or event.is_action_pressed("ui_accept"):
		accept_event()
		pressed.emit()


func _on_focus_changed() -> void:
	_refresh_style()


func _refresh_style() -> void:
	if _title == null:
		return
	var bg: Color = UITokens.BG_SURFACE
	var border: Color = UITokens.BORDER_DEFAULT
	var width: int = UITokens.BORDER_WIDTH
	if is_selected:
		bg = UITokens.COLOR_SLOT_SELECTED
		border = UITokens.COLOR_ACCENT
		width = UITokens.BORDER_WIDTH_FOCUS
	if has_focus():
		bg = UITokens.COLOR_SLOT_HOVER if not is_selected else bg
		border = UITokens.BORDER_GOLD if is_selected else UITokens.COLOR_PRIMARY_HOVER
		width = UITokens.BORDER_WIDTH_FOCUS
	add_theme_stylebox_override("panel", UITokens.make_stylebox(
			bg, border, width, UITokens.BORDER_RADIUS_MD, UITokens.SPACE_SM))


func _make_label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_chip(text: String, positive: bool) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border: Color = UITokens.ACCENT_GREEN_B if positive else UITokens.BORDER_DEFAULT
	var fill: Color = UITokens.ACCENT_GREEN_BG if positive else UITokens.BG_PANEL
	chip.add_theme_stylebox_override("panel", UITokens.make_stylebox(
			fill, border, UITokens.BORDER_WIDTH, UITokens.BORDER_RADIUS_SM, UITokens.SPACE_XS))
	var label: Label = _make_label(UITokens.FONT_SIZE_SM, UITokens.ACCENT_GREEN if positive else UITokens.TEXT_SECONDARY)
	label.text = text
	chip.add_child(label)
	return chip
