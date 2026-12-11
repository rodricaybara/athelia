class_name SkillDetailCard
extends PanelContainer

## SkillDetailCard — tarjeta de detalle de la habilidad seleccionada (componente local de
## ui/skill_tree/, Spike 27d, layout C).
##
## Ruta: res://ui/skill_tree/skill_detail_card.gd
##
## Va en la columna lateral de la rejilla (SkillGridView.set_side_footer). Muestra icono,
## nombre, porcentaje, descripción, atributos, probabilidades por grado, motivo (si no se
## puede entrenar) y el botón Entrenar.
##
## Contrato:
##   - Pasivo: no accede a autoloads ni al ViewModel. La View le da un diccionario con TEXTOS
##     YA TRADUCIDOS y decide qué secciones se ven (una sección con texto vacío se oculta):
##       { "name", "pct", "initials", "icon" (Texture2D o null), "tag",
##         "description", "attrs_title", "attrs_text",
##         "odds_title", "odds": Array[{ "label", "value", "range"? }],
##         "reason_title", "reason_hint",
##         "show_train" (bool), "train_text", "train_enabled" (bool) }
##   - Emite una sola intención: train_pressed.
##   - El cuerpo (descripción, atributos, probabilidades, motivo) lleva su ScrollContainer
##     como red de seguridad; el botón Entrenar queda siempre visible debajo.
##   - El mensaje de resultado (feedback) desaparece solo a los FEEDBACK_DURATION segundos.


signal train_pressed

const UI_BUTTON: PackedScene = preload("res://ui/design_system/components/ui_button/ui_button.tscn")

const FEEDBACK_DURATION: float = 2.5
const DEFAULT_ICON_PX: int = 48
const ICON_PADDING: int = 2

var _icon_box: PanelContainer = null
var _icon_rect: TextureRect = null
var _initials_label: Label = null
var _name_label: Label = null
var _tag_label: Label = null
var _pct_label: Label = null
var _body_scroll: ScrollContainer = null
var _desc_label: Label = null
var _attrs_box: VBoxContainer = null
var _attrs_title: Label = null
var _attrs_value: Label = null
var _odds_box: VBoxContainer = null
var _odds_title: Label = null
var _odds_row: HBoxContainer = null
var _reason_box: VBoxContainer = null
var _reason_title: Label = null
var _reason_hint: Label = null
var _feedback_label: Label = null
var _train_button: UIButton = null
var _feedback_timer: Timer = null


func _init() -> void:
	add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_PANEL_ALT, UITokens.COLOR_BORDER, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_CARD, UITokens.SPACE_SM))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(root)

	# --- Cabecera: icono, nombre (+ etiqueta de técnica) y porcentaje ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", UITokens.SPACE_SM)
	root.add_child(header)

	_icon_box = PanelContainer.new()
	_icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_box.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_SLOT_OCCUPIED, UITokens.COLOR_SLOT_OCCUPIED_BORDER, UITokens.BORDER_WIDTH,
		UITokens.BORDER_RADIUS_SM, ICON_PADDING))
	header.add_child(_icon_box)

	_icon_rect = TextureRect.new()
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.visible = false
	_icon_box.add_child(_icon_rect)

	_initials_label = Label.new()
	_initials_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initials_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_initials_label, UITokens.FONT_SIZE_LG, UITokens.TEXT_SECONDARY)
	_icon_box.add_child(_initials_label)

	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_box.add_theme_constant_override("separation", 0)
	header.add_child(name_box)

	_name_label = Label.new()
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_name_label, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	name_box.add_child(_name_label)

	_tag_label = Label.new()
	_tag_label.visible = false
	_style_label(_tag_label, UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
	name_box.add_child(_tag_label)

	_pct_label = Label.new()
	_pct_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# TEXT_GOLD: su uso documentado es justo el porcentaje del panel lateral.
	_style_label(_pct_label, UITokens.FONT_SIZE_XL, UITokens.TEXT_GOLD)
	header.add_child(_pct_label)

	# --- Cuerpo con scroll de seguridad ---
	_body_scroll = ScrollContainer.new()
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_body_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_body_scroll.add_child(body)

	_desc_label = Label.new()
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(_desc_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	body.add_child(_desc_label)

	_attrs_box = VBoxContainer.new()
	_attrs_box.add_theme_constant_override("separation", 0)
	body.add_child(_attrs_box)
	_attrs_title = Label.new()
	_style_label(_attrs_title, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	_attrs_box.add_child(_attrs_title)
	_attrs_value = Label.new()
	_attrs_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_attrs_value, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	_attrs_box.add_child(_attrs_value)

	_odds_box = VBoxContainer.new()
	_odds_box.add_theme_constant_override("separation", 0)
	body.add_child(_odds_box)
	_odds_title = Label.new()
	_style_label(_odds_title, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	_odds_box.add_child(_odds_title)
	_odds_row = HBoxContainer.new()
	_odds_row.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_odds_box.add_child(_odds_row)

	_reason_box = VBoxContainer.new()
	_reason_box.add_theme_constant_override("separation", 0)
	body.add_child(_reason_box)
	_reason_title = Label.new()
	_reason_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_reason_title, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	_reason_box.add_child(_reason_title)
	_reason_hint = Label.new()
	_reason_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_reason_hint, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	_reason_box.add_child(_reason_hint)

	# --- Pie fijo: resultado y botón ---
	_feedback_label = Label.new()
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.visible = false
	_style_label(_feedback_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_SECONDARY)
	root.add_child(_feedback_label)

	_train_button = UI_BUTTON.instantiate() as UIButton
	_train_button.btn_size = UIButton.Size.MD
	_train_button.pressed.connect(func() -> void: train_pressed.emit())
	root.add_child(_train_button)

	_feedback_timer = Timer.new()
	_feedback_timer.one_shot = true
	_feedback_timer.wait_time = FEEDBACK_DURATION
	_feedback_timer.timeout.connect(hide_feedback)
	add_child(_feedback_timer)

	set_icon_px(DEFAULT_ICON_PX)
	show_empty("")


# ============================================================
# API
# ============================================================

## Lado del recuadro del icono (px).
func set_icon_px(icon_px: int) -> void:
	_icon_box.custom_minimum_size = Vector2(icon_px, icon_px)


## Sin habilidad seleccionada: solo el texto de ayuda.
func show_empty(hint_text: String) -> void:
	_name_label.text = hint_text
	_pct_label.text = ""
	_tag_label.visible = false
	_icon_box.visible = false
	_body_scroll.visible = false
	_train_button.visible = false


## Pinta una habilidad. Las secciones con texto vacío se ocultan.
func show_skill(data: Dictionary) -> void:
	_name_label.text = str(data.get("name", ""))
	_pct_label.text = str(data.get("pct", ""))

	var icon: Texture2D = data.get("icon", null) as Texture2D
	_icon_box.visible = true
	_icon_rect.texture = icon
	_icon_rect.visible = icon != null
	_initials_label.text = str(data.get("initials", ""))
	_initials_label.visible = icon == null

	var tag: String = str(data.get("tag", ""))
	_tag_label.text = tag
	_tag_label.visible = tag != ""

	_body_scroll.visible = true
	var description: String = str(data.get("description", ""))
	_desc_label.text = description
	_desc_label.visible = description != ""

	var attrs_text: String = str(data.get("attrs_text", ""))
	_attrs_title.text = str(data.get("attrs_title", ""))
	_attrs_value.text = attrs_text
	_attrs_box.visible = attrs_text != ""

	_clear_odds()
	var odds: Array = data.get("odds", []) as Array
	_odds_title.text = str(data.get("odds_title", ""))
	for entry_value: Variant in odds:
		_odds_row.add_child(_make_odds_cell(entry_value as Dictionary))
	_odds_box.visible = not odds.is_empty()

	var reason_title: String = str(data.get("reason_title", ""))
	_reason_title.text = reason_title
	_reason_hint.text = str(data.get("reason_hint", ""))
	_reason_box.visible = reason_title != ""

	var show_train: bool = bool(data.get("show_train", false))
	var train_enabled: bool = bool(data.get("train_enabled", false))
	_train_button.visible = show_train
	_train_button.text = str(data.get("train_text", ""))
	_train_button.disabled = not train_enabled
	# Desactivado → SECONDARY: el PRIMARY apagado deja el texto casi ilegible.
	_train_button.set_variant(UIButton.Variant.PRIMARY if train_enabled else UIButton.Variant.SECONDARY)


func show_feedback(text: String, color: Color) -> void:
	_feedback_label.text = text
	_feedback_label.add_theme_color_override("font_color", color)
	_feedback_label.visible = true
	_feedback_timer.start(FEEDBACK_DURATION)


func hide_feedback() -> void:
	_feedback_timer.stop()
	_feedback_label.text = ""
	_feedback_label.visible = false


# ============================================================
# CONSTRUCCIÓN
# ============================================================

func _make_odds_cell(entry: Dictionary) -> VBoxContainer:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)

	var label := Label.new()
	label.text = str(entry.get("label", ""))
	_style_label(label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	cell.add_child(label)

	var value := Label.new()
	value.text = str(entry.get("value", ""))
	_style_label(value, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	cell.add_child(value)

	var roll_range: String = str(entry.get("range", ""))
	if not roll_range.is_empty():
		var range_label := Label.new()
		range_label.text = roll_range
		_style_label(range_label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
		cell.add_child(range_label)
	return cell


func _clear_odds() -> void:
	for child in _odds_row.get_children():
		_odds_row.remove_child(child)
		child.queue_free()


func _style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
