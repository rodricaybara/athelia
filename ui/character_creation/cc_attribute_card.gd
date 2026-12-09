class_name CCAttributeCard
extends Button

## CCAttributeCard — tarjeta de atributo (componente local de ui/character_creation/, Spike 26b)
##
## Contrato:
##   - Nunca accede a sistemas core ni a autoloads de juego: solo recibe textos ya
##     traducidos y datos por setters.
##   - Estados (spec §7): UNASSIGNED, ASSIGNED (borde del grupo, valor grande),
##     TARGET (fondo COLOR_SLOT_SELECTED, hay un dado del grupo seleccionado) y
##     DIMMED (grupo contrario al dado seleccionado, opacidad reducida).
##   - `pressed` es el del Button (clic, Enter y Espacio).
##   - `info_requested(attribute_id)` se emite al recibir foco o hover: la View
##     actualiza con ello la columna derecha.
##   - Una tarjeta atenuada sigue recibiendo foco y hover (la información se consulta igual).

signal info_requested(attribute_id: String)

enum CardState { UNASSIGNED, ASSIGNED, TARGET, DIMMED }

var attribute_id: String = ""
var group_color: Color = UITokens.COLOR_ACCENT
var card_state: CardState = CardState.UNASSIGNED

var _badge: Label = null
var _name: Label = null
var _value: Label = null
var _desc: Label = null
var _hint: Label = null


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", UITokens.SPACE_SM)
	margin.add_theme_constant_override("margin_right", UITokens.SPACE_SM)
	margin.add_theme_constant_override("margin_top", UITokens.SPACE_SM)
	margin.add_theme_constant_override("margin_bottom", UITokens.SPACE_SM)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	margin.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", UITokens.SPACE_SM)
	box.add_child(head)

	_badge = _make_label(UITokens.FONT_SIZE_SM)
	head.add_child(_badge)
	_name = _make_label(UITokens.FONT_SIZE_LG)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_name)
	_value = _make_label(UITokens.FONT_SIZE_TITLE)
	head.add_child(_value)

	_desc = _make_label(UITokens.FONT_SIZE_SM)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_desc)

	_hint = _make_label(UITokens.FONT_SIZE_SM)
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(_hint)

	focus_entered.connect(_emit_info)
	mouse_entered.connect(_emit_info)


func _ready() -> void:
	_apply_style()


# ============================================================
# API PÚBLICA (datos por setters)
# ============================================================

## Textos ya traducidos. Se puede volver a llamar al cambiar el idioma.
func setup(p_attribute_id: String, name_text: String, short_text: String,
		desc_text: String, p_group_color: Color) -> void:
	attribute_id = p_attribute_id
	group_color = p_group_color
	_name.text = name_text
	_badge.text = short_text
	_desc.text = desc_text
	_apply_style()


## `value` solo se muestra en ASSIGNED; `hint_text` es la línea de ayuda ya traducida.
func set_card_state(new_state: CardState, value: int, hint_text: String) -> void:
	card_state = new_state
	_value.text = str(value) if new_state == CardState.ASSIGNED else ""
	_hint.text = hint_text
	modulate.a = UITokens.DISABLED_ALPHA if new_state == CardState.DIMMED else 1.0
	_apply_style()


## Modo compacto: sin descripción y con el alto mínimo dado.
func set_card_layout(min_height: int, show_description: bool) -> void:
	custom_minimum_size.y = min_height
	_desc.visible = show_description


# ============================================================
# ESTILO
# ============================================================

func _make_label(font_size: int) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	return label


func _apply_style() -> void:
	if _name == null:
		return

	var bg: Color = UITokens.BG_SURFACE
	var hover_bg: Color = UITokens.COLOR_SLOT_HOVER
	var border: Color = UITokens.BORDER_DEFAULT
	var width: int = UITokens.BORDER_WIDTH
	var hint_color: Color = UITokens.TEXT_MUTED

	match card_state:
		CardState.ASSIGNED:
			border = group_color
			width = UITokens.BORDER_WIDTH_FOCUS
			hint_color = UITokens.TEXT_SECONDARY
		CardState.TARGET:
			bg = UITokens.COLOR_SLOT_SELECTED
			hover_bg = UITokens.COLOR_SLOT_SELECTED
			border = group_color
			width = UITokens.BORDER_WIDTH_FOCUS
			hint_color = group_color

	var radius: int = UITokens.BORDER_RADIUS_MD
	add_theme_stylebox_override("normal", UITokens.make_stylebox(bg, border, width, radius, 0))
	add_theme_stylebox_override("hover", UITokens.make_stylebox(hover_bg, border, width, radius, 0))
	add_theme_stylebox_override("pressed", UITokens.make_stylebox(hover_bg, border, width, radius, 0))
	add_theme_stylebox_override("disabled", UITokens.make_stylebox(bg, border, width, radius, 0))
	add_theme_stylebox_override("focus", UITokens.make_stylebox_outline(
		UITokens.COLOR_ACCENT, UITokens.BORDER_WIDTH_FOCUS, radius))

	_badge.add_theme_color_override("font_color", group_color)
	_value.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
	_desc.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
	_hint.add_theme_color_override("font_color", hint_color)


func _emit_info() -> void:
	if attribute_id != "":
		info_requested.emit(attribute_id)
