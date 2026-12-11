class_name SkillIconCell
extends PanelContainer

## SkillIconCell — celda de la rejilla de habilidades: icono + porcentaje debajo
## (componente local de ui/skill_tree/, Spike 27c).
##
## Ruta: res://ui/skill_tree/skill_icon_cell.gd
##
## Contrato:
##   - Nunca accede a sistemas core ni autoloads de juego: recibe textos ya traducidos
##     y el icono ya cargado por setters.
##   - `data` es un payload opaco que quien la usa guarda y recupera.
##   - `pressed` se emite al SOLTAR el botón dentro de la celda, o con ui_accept
##     (Enter / Espacio) estando enfocada; nunca al pulsar (mismo criterio que SkillCard).
##   - Estados por stylebox con tokens, sin Color(...) sueltos. Un TextureRect bloqueado
##     se tiñe con un token (self_modulate), única excepción a «sin modulate».
##
## Estados (prioridad de menor a mayor): normal → hover → foco → seleccionada.
##   «Bloqueada» (atenuada) se superpone: apaga icono y texto.
##   El borde mide siempre BORDER_WIDTH_FOCUS (transparente en reposo): la celda no
##   cambia de tamaño al cambiar de estado.
## Icono provisional: siglas (las calcula quien la usa a partir del nombre traducido).
## Destello (27d): flash() enciende y apaga una capa de color de éxito sobre la celda. El tween
## cuelga de la celda (muere con ella) y además se corta en _exit_tree().


signal pressed(cell: SkillIconCell)

## Margen interior de la celda y del recuadro del icono (px, locales al componente).
const CELL_PADDING: int = 3
const ICON_PADDING: int = 2
## Opacidad máxima de la capa del destello.
const FLASH_ALPHA: float = 0.45

## Payload opaco de quien usa la celda (el componente no lo interpreta).
var data: Variant = null
var skill_id: String = ""

var _locked: bool = false
var _selected: bool = false
var _hovered: bool = false
var _focused: bool = false
var _pressed_inside: bool = false

var _icon_box: PanelContainer = null
var _icon_rect: TextureRect = null
var _initials_label: Label = null
var _pct_label: Label = null
var _flash_rect: ColorRect = null
var _flash_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	add_child(box)

	_icon_box = PanelContainer.new()
	_icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_icon_box)

	_icon_rect = TextureRect.new()
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.visible = false
	_icon_box.add_child(_icon_rect)

	_initials_label = Label.new()
	_initials_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_initials_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initials_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_icon_box.add_child(_initials_label)

	_pct_label = Label.new()
	_pct_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pct_label)

	# Capa del destello: encima de todo, transparente en reposo y sin interceptar el ratón.
	_flash_rect = ColorRect.new()
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = UITokens.COLOR_SUCCESS_SOFT
	_flash_rect.modulate.a = 0.0
	add_child(_flash_rect)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)

	set_metrics(40, UITokens.FONT_SIZE_SM, UITokens.FONT_SIZE_MD)
	_apply_style()


# ============================================================
# API (setters)
# ============================================================

## Contenido de la celda. `icon` puede ser null (entonces se ven las siglas).
## `pct_text` ya viene formateado («25 %», «—»).
func setup(new_skill_id: String, initials: String, pct_text: String, locked: bool,
		tooltip: String, icon: Texture2D) -> void:
	skill_id = new_skill_id
	_initials_label.text = initials
	_pct_label.text = pct_text
	_locked = locked
	tooltip_text = tooltip
	_icon_rect.texture = icon
	_icon_rect.visible = icon != null
	_initials_label.visible = icon == null
	_apply_style()


func set_selected(value: bool) -> void:
	_selected = value
	_apply_style()


## Destello breve: sube con ANIM_DURATION_NORMAL y baja con ANIM_DURATION_SLOW. Si ya había
## uno en marcha, lo reinicia.
func flash() -> void:
	if _flash_rect == null or not is_inside_tree():
		return
	_kill_flash()
	_flash_rect.modulate.a = 0.0
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_rect, "modulate:a", FLASH_ALPHA, UITokens.ANIM_DURATION_NORMAL)
	_flash_tween.tween_property(_flash_rect, "modulate:a", 0.0, UITokens.ANIM_DURATION_SLOW)


## Lado del recuadro del icono (px) y tamaños de fuente (tokens) del pie y de las siglas.
func set_metrics(icon_px: int, pct_font: int, initials_font: int) -> void:
	_icon_box.custom_minimum_size = Vector2(icon_px, icon_px)
	_pct_label.add_theme_font_size_override("font_size", pct_font)
	_initials_label.add_theme_font_size_override("font_size", initials_font)


# ============================================================
# ESTILO
# ============================================================

func _apply_style() -> void:
	if _icon_box == null:
		return

	var bg: Color = Color.TRANSPARENT
	var border: Color = Color.TRANSPARENT
	if _selected and _focused:
		bg = UITokens.COLOR_SLOT_SELECTED
		border = UITokens.BORDER_GOLD
	elif _selected:
		bg = UITokens.COLOR_SLOT_SELECTED
		border = UITokens.COLOR_SLOT_SELECTED_BORDER
	elif _focused:
		bg = UITokens.COLOR_SLOT_HOVER
		border = UITokens.BORDER_ACCENT
	elif _hovered:
		bg = UITokens.COLOR_SLOT_HOVER
		border = UITokens.COLOR_SLOT_HOVER_BORDER
	add_theme_stylebox_override("panel", UITokens.make_stylebox(
		bg, border, UITokens.BORDER_WIDTH_FOCUS, UITokens.BORDER_RADIUS_SM, CELL_PADDING))

	var box_bg: Color = UITokens.COLOR_SLOT_EMPTY if _locked else UITokens.COLOR_SLOT_OCCUPIED
	var box_border: Color = UITokens.COLOR_SLOT_EMPTY_BORDER if _locked else UITokens.COLOR_SLOT_OCCUPIED_BORDER
	_icon_box.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		box_bg, box_border, UITokens.BORDER_WIDTH, UITokens.BORDER_RADIUS_SM, ICON_PADDING))

	var text_color: Color = UITokens.COLOR_TEXT_DISABLED if _locked else UITokens.TEXT_PRIMARY
	var initials_color: Color = UITokens.COLOR_TEXT_DISABLED if _locked else UITokens.TEXT_SECONDARY
	_pct_label.add_theme_color_override("font_color", text_color)
	_initials_label.add_theme_color_override("font_color", initials_color)
	_icon_rect.self_modulate = UITokens.COLOR_TEXT_DISABLED if _locked else Color.WHITE


# ============================================================
# INPUT
# ============================================================

func _gui_input(event: InputEvent) -> void:
	var mouse_event := event as InputEventMouseButton
	if mouse_event != null and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		if mouse_event.pressed:
			_pressed_inside = true
			grab_focus()
			accept_event()
			return
		var was_pressed: bool = _pressed_inside
		_pressed_inside = false
		if was_pressed and Rect2(Vector2.ZERO, size).has_point(mouse_event.position):
			pressed.emit(self)
		accept_event()
		return

	if event.is_action_pressed("ui_accept"):
		pressed.emit(self)
		accept_event()


func _on_mouse_entered() -> void:
	_hovered = true
	_apply_style()


func _on_mouse_exited() -> void:
	_hovered = false
	_pressed_inside = false
	_apply_style()


func _on_focus_entered() -> void:
	_focused = true
	_apply_style()


func _on_focus_exited() -> void:
	_focused = false
	_apply_style()


func _exit_tree() -> void:
	_kill_flash()


func _kill_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
