class_name SkillTreeScreen
extends CanvasLayer

## SkillTreeScreen — View de la ventana de habilidades (Spike 21a; rejilla 27c; detalle 27d)
##
## Responsabilidades:
##   - Pintar cabecera (título, selector de personaje, cerrar), rejilla de áreas y tarjeta
##     de detalle de la habilidad seleccionada
##   - Traducir clics en intenciones del ViewModel
##   - NADA más
##
## Nunca accede a Skills, SkillProgression, Party ni Characters.
## Todo pasa por SkillTreeViewModel, que entrega claves; la View traduce con tr().
##
## Contratos públicos (intactos): open(entity_id) y señal `closed`.
## SkillTreeScreen NUNCA se autolibera: quien la instancia (PlayerMenuScreen,
## SceneOrchestrator) hace queue_free() al recibir `closed`.
##
## Selección: el foco del teclado selecciona (flechas = ver el detalle de cada celda); clic o
## Enter también seleccionan. Así el botón Entrenar siempre actúa sobre lo que se está viendo.
##
## Destello (27d): solo en los motivos "grid" y "grid_values", con los ids que da el ViewModel
## (`grid_flash_ids`). Abrir, cambiar de personaje y cambiar de idioma repintan sin destello.


signal closed


const FRAME_FRACTION: float = 0.9
const FRAME_MAX_SIZE: Vector2 = Vector2(1400, 820)
## Marco ancho (≥ esto) → iconos y fuentes de la rejilla algo mayores.
const FRAME_WIDE_MIN_WIDTH: float = 1200.0
## Rejilla (27c): lado del icono según el ancho del marco.
const GRID_ICON_PX_COMPACT: int = 40
const GRID_ICON_PX_WIDE: int = 48
## Tarjeta de detalle (27d): lado del icono según el ancho del marco.
const DETAIL_ICON_PX_COMPACT: int = 40
const DETAIL_ICON_PX_WIDE: int = 48


@onready var backdrop: ColorRect = %Backdrop
@onready var frame: Control = %Frame
@onready var title_label: Label = %TitleLabel
@onready var entity_box: HBoxContainer = %EntityBox
@onready var prev_button: Button = %PrevButton
@onready var entity_label: Label = %EntityLabel
@onready var next_button: Button = %NextButton
@onready var close_button: Button = %CloseButton
@onready var skill_grid: SkillGridView = %SkillGrid


var _vm: SkillTreeViewModel = null
var _detail_card: SkillDetailCard = null


# ============================================
# CICLO DE VIDA
# ============================================

func _ready() -> void:
	visible = false
	backdrop.color = UITokens.BG_VOID
	_style_static()

	_vm = SkillTreeViewModel.new()
	_vm.name = "ViewModel"
	add_child(_vm)
	_vm.changed.connect(_on_vm_changed)

	_detail_card = SkillDetailCard.new()
	skill_grid.set_side_footer(_detail_card)
	_detail_card.train_pressed.connect(func() -> void: _vm.request_train_selected_skill())

	close_button.pressed.connect(func() -> void: _vm.request_close())
	prev_button.pressed.connect(func() -> void: _vm.request_step_entity(-1))
	next_button.pressed.connect(func() -> void: _vm.request_step_entity(1))
	skill_grid.skill_pressed.connect(func(skill_id: String) -> void: _vm.request_select_grid_skill(skill_id))
	skill_grid.skill_focused.connect(func(skill_id: String) -> void: _vm.request_select_grid_skill(skill_id))

	get_viewport().size_changed.connect(_update_frame_rect)
	_update_frame_rect()

	print("[SkillTreeScreen] Ready")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_vm.request_close()
		get_viewport().set_input_as_handled()


# ============================================
# API PÚBLICA
# ============================================

func open(entity_id: String = "player") -> void:
	_vm.open(entity_id)


# ============================================
# CALLBACK ÚNICO DEL VIEWMODEL
# ============================================

func _on_vm_changed(reason: String) -> void:
	match reason:
		"opened":
			_detail_card.hide_feedback()
			_render_header()
			_update_frame_rect()
			_render_grid()
			visible = true
			skill_grid.focus_first()
		"entity_changed":
			# Los botones < > son nodos fijos: no se destruyen al repintar.
			_detail_card.hide_feedback()
			_render_header()
			_render_grid()
		"grid":
			_render_grid()
			skill_grid.flash_cells(_vm.grid_flash_ids)
		"grid_values":
			_apply_grid_values()
		"selection":
			_detail_card.hide_feedback()
			skill_grid.set_selected(_vm.selected_grid_id)
			_render_detail()
		"training_done":
			_render_detail()
			if _vm.train_result != null:
				_show_train_result(_vm.train_result)
		"error":
			_detail_card.show_feedback(tr(_vm.error_message), UITokens.COLOR_DANGER_SOFT)
		"closed":
			visible = false
			closed.emit()
		_:
			push_warning("[SkillTreeScreen] Razón desconocida: %s" % reason)


# ============================================
# RENDERS
# ============================================

func _render_header() -> void:
	title_label.text = tr("SKILL_TREE_TITLE")
	entity_label.text = tr(_vm.selected_entity_name_key)
	entity_box.visible = _vm.entities.size() > 1


## Reconstruye la rejilla desde los bloques del ViewModel. Conserva el foco si lo tenía.
func _render_grid() -> void:
	var focused_id: String = skill_grid.get_focused_id()
	var blocks: Array[Dictionary] = []
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		var cells: Array[Dictionary] = []
		for cell: SkillTreeViewModel.GridCell in block.cells:
			cells.append(_grid_cell_dict(cell))
		blocks.append({ "id": block.block_id, "kind": block.kind, "title": tr(block.name_key), "cells": cells })
	skill_grid.build(blocks)
	skill_grid.set_selected(_vm.selected_grid_id)
	_render_detail()
	if focused_id != "":
		skill_grid.focus_cell.call_deferred(focused_id)


func _grid_cell_dict(cell: SkillTreeViewModel.GridCell) -> Dictionary:
	var name_text: String = tr(cell.name_key)
	var pct_text: String = "—" if cell.locked else "%d %%" % cell.value
	var tooltip: String = "%s · %s" % [name_text, pct_text]
	if cell.technique:
		tooltip += " · " + tr("SKILL_TREE_TECHNIQUE_TAG")
	return {
		"id": cell.skill_id,
		"initials": _initials(name_text),
		"pct": pct_text,
		"locked": cell.locked,
		"tooltip": tooltip,
		"icon": cell.icon,
	}


## Siglas provisionales (sin arte): dos iniciales si hay varias palabras, dos letras si no.
func _initials(text: String) -> String:
	var words: PackedStringArray = text.replace("(", " ").replace(")", " ").split(" ", false)
	if words.is_empty():
		return "?"
	if words.size() > 1:
		return (words[0].substr(0, 1) + words[1].substr(0, 1)).to_upper()
	return words[0].substr(0, 2).to_upper()


## Cambio de valores en sitio: no se repinta la rejilla ni se pierde selección ni foco.
func _apply_grid_values() -> void:
	for skill_id in _vm.grid_changed_ids:
		var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(skill_id)
		if cell != null:
			skill_grid.update_cell(_grid_cell_dict(cell))
	skill_grid.flash_cells(_vm.grid_flash_ids)
	_render_detail()


# ============================================
# DETALLE
# ============================================

func _render_detail() -> void:
	var detail: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	if detail == null:
		_detail_card.show_empty(tr("SKILL_TREE_SELECT_HINT"))
		return

	var name_text: String = tr(detail.name_key)
	var data: Dictionary = {
		"name": name_text,
		"pct": "—" if detail.locked else "%d %%" % detail.value,
		"initials": _initials(name_text),
		"icon": detail.icon,
		"tag": tr("SKILL_TREE_TECHNIQUE_TAG") if detail.technique else "",
		"description": _translate_or_empty(detail.description_key),
		"show_train": detail.show_train,
		"train_text": tr("SKILL_TREE_BTN_TRAIN"),
		"train_enabled": detail.can_train,
	}

	if not detail.technique and not detail.attribute_ids.is_empty():
		var abbreviations: PackedStringArray = []
		for attribute_id in detail.attribute_ids:
			abbreviations.append(tr("ATTR_ABBR_%s" % attribute_id.to_upper()))
		data["attrs_title"] = tr("SKILL_TREE_DETAIL_ATTRIBUTES")
		data["attrs_text"] = " · ".join(abbreviations)

	if detail.has_odds:
		data["odds_title"] = tr("SKILL_TREE_DETAIL_ODDS")
		if detail.modified_roll_value >= 0:
			data["odds_title"] = tr("SKILL_TREE_DETAIL_ODDS_MODIFIED") % detail.modified_roll_value
		data["odds"] = [
			{ "label": tr("SKILL_TREE_GRADE_SUCCESS"), "value": "%d %%" % detail.odds_success, "range": _roll_range_text(detail.range_success) },
			{ "label": tr("SKILL_TREE_GRADE_SPECIAL"), "value": "%d %%" % detail.odds_special, "range": _roll_range_text(detail.range_special) },
			{ "label": tr("SKILL_TREE_GRADE_CRITICAL"), "value": "%d %%" % detail.odds_critical, "range": _roll_range_text(detail.range_critical) },
		]

	if detail.reason_key != "":
		data["reason_title"] = tr(detail.reason_key)
		data["reason_hint"] = tr(detail.reason_key + "_HINT")

	_detail_card.show_skill(data)


func _translate_or_empty(key: String) -> String:
	if key == "":
		return ""
	var text: String = tr(key)
	return "" if text == key else text


# ============================================
# FEEDBACK
# ============================================

func _show_train_result(result: SkillTreeViewModel.TrainResult) -> void:
	if result.improved:
		_detail_card.show_feedback(
			tr("SKILL_TREE_TRAIN_IMPROVED") % [result.old_value, result.new_value], UITokens.COLOR_SUCCESS)
	else:
		_detail_card.show_feedback(tr("SKILL_TREE_TRAIN_NOT_IMPROVED"), UITokens.TEXT_SECONDARY)


# ============================================
# IDIOMA
# ============================================

## Cambio de idioma en caliente: retraduce cabecera, rejilla y detalle sin cerrar la pantalla.
## No destella: el destello solo viaja con "grid"/"grid_values".
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _vm != null and visible:
		_detail_card.hide_feedback()
		_render_header()
		_render_grid()


# ============================================
# UTILIDADES
# ============================================

func _style_static() -> void:
	_style_label(title_label, UITokens.FONT_SIZE_TITLE, UITokens.TEXT_PRIMARY)
	_style_label(entity_label, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)


func _style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


## Marco centrado: FRAME_FRACTION de la pantalla, con tope FRAME_MAX_SIZE
## (mismo criterio que Inventario, Party y Loadout). En marcos grandes, iconos algo mayores.
func _update_frame_rect() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var target := Vector2(
		minf(screen.x * FRAME_FRACTION, FRAME_MAX_SIZE.x),
		minf(screen.y * FRAME_FRACTION, FRAME_MAX_SIZE.y))
	frame.offset_left = -target.x / 2.0
	frame.offset_right = target.x / 2.0
	frame.offset_top = -target.y / 2.0
	frame.offset_bottom = target.y / 2.0
	var wide_frame: bool = target.x >= FRAME_WIDE_MIN_WIDTH
	skill_grid.set_metrics(
		GRID_ICON_PX_WIDE if wide_frame else GRID_ICON_PX_COMPACT,
		UITokens.FONT_SIZE_MD if wide_frame else UITokens.FONT_SIZE_SM,
		UITokens.FONT_SIZE_LG if wide_frame else UITokens.FONT_SIZE_MD)
	if _detail_card != null:
		_detail_card.set_icon_px(DETAIL_ICON_PX_WIDE if wide_frame else DETAIL_ICON_PX_COMPACT)


## «Tirada 6-28» / «Tirada 1» / «Tirada —» (grado sin tiradas, p. ej. crítico con habilidad < 20).
func _roll_range_text(roll_range: Vector2i) -> String:
	if roll_range.y < roll_range.x:
		return tr("SKILL_TREE_ROLL_RANGE") % "—"
	var text: String = str(roll_range.x) if roll_range.x == roll_range.y else "%d-%d" % [roll_range.x, roll_range.y]
	return tr("SKILL_TREE_ROLL_RANGE") % text
