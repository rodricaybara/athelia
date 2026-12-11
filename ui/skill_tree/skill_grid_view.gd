class_name SkillGridView
extends HBoxContainer

## SkillGridView — rejilla de bloques de habilidades (componente local de ui/skill_tree/,
## Spike 27c, layout C).
##
## Ruta: res://ui/skill_tree/skill_grid_view.gd
##
## Layout C: a la izquierda las áreas en filas de 3 bloques (3×2 con las seis actuales; la
## primera fila algo más alta); a la derecha una columna con «Armas y magia» y, debajo,
## «Otras habilidades» (solo si hay). Cada bloque lleva su ScrollContainer como red de
## seguridad (número variable de iconos) y sus celdas fluyen en un HFlowContainer.
## 27d: bajo los bloques laterales cabe un pie (set_side_footer) donde la View coloca la
## tarjeta de detalle; build() no lo destruye y lo mantiene siempre al final.
##
## Contrato:
##   - Pasivo: no accede a autoloads ni al ViewModel. La View le da diccionarios con TEXTOS
##     YA TRADUCIDOS:
##       bloque: { "id", "kind" ("AREA"|"WEAPONS"|"OTHER"), "title", "cells": Array[Dictionary] }
##       celda:  { "id", "initials", "pct", "locked", "tooltip", "icon" (Texture2D o null) }
##   - Emite intenciones: skill_pressed(skill_id) (clic, Enter o Espacio),
##     skill_focused(skill_id) (el foco entra en una celda) y focus_cleared (el foco
##     sale de la rejilla).
##   - Teclado: las flechas usan la navegación geométrica de Godot entre controles
##     enfocables (entre iconos y entre bloques); los ScrollContainer siguen al foco.
##   - Se reconstruye entera con build() (abrir, cambiar de entidad o de conjunto de
##     celdas, cambio de idioma); update_cell() actualiza una celda en sitio.
##   - flash_cells() hace destellar las celdas indicadas (27d); no cambia ningún dato.


signal skill_pressed(skill_id: String)
signal skill_focused(skill_id: String)
signal focus_cleared

const KIND_AREA: String = "AREA"
const KIND_OTHER: String = "OTHER"

const AREA_COLUMNS: int = 3
## Reparto de alto de las filas de áreas (la primera lleva más iconos).
const AREA_ROW_RATIOS: Array[float] = [1.45, 1.0]
## Reparto de ancho: bloque de áreas frente a la columna lateral (= 3 columnas : 1,05).
const AREAS_STRETCH: float = 3.0
const SIDE_STRETCH: float = 1.05
## «Otras habilidades» ocupa menos alto que «Armas y magia» en la columna lateral.
const OTHER_BLOCK_STRETCH: float = 0.45
## El pie lateral (detalle) ocupa más alto que «Armas y magia» (27d).
const SIDE_FOOTER_STRETCH: float = 2.0

var _icon_px: int = 40
var _pct_font: int = UITokens.FONT_SIZE_SM
var _initials_font: int = UITokens.FONT_SIZE_MD

var _areas_box: VBoxContainer = null
var _side_box: VBoxContainer = null
var _side_footer: Control = null
var _cells: Dictionary = {}          ## { skill_id: SkillIconCell }
var _order: Array[String] = []       ## ids en orden visual de construcción
var _selected_id: String = ""


func _init() -> void:
	add_theme_constant_override("separation", UITokens.SPACE_MD)

	_areas_box = VBoxContainer.new()
	_areas_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_areas_box.size_flags_stretch_ratio = AREAS_STRETCH
	_areas_box.add_theme_constant_override("separation", UITokens.SPACE_MD)
	add_child(_areas_box)

	_side_box = VBoxContainer.new()
	_side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_box.size_flags_stretch_ratio = SIDE_STRETCH
	_side_box.add_theme_constant_override("separation", UITokens.SPACE_MD)
	add_child(_side_box)


# ============================================================
# API
# ============================================================

## Reconstruye todos los bloques. Los nodos viejos se retiran del árbol antes de liberarse.
func build(blocks: Array[Dictionary]) -> void:
	_clear()

	var areas: Array[Dictionary] = []
	var side: Array[Dictionary] = []
	for block: Dictionary in blocks:
		if str(block.get("kind", KIND_AREA)) == KIND_AREA:
			areas.append(block)
		else:
			side.append(block)

	var rows: int = ceili(float(areas.size()) / float(AREA_COLUMNS))
	for row_index in rows:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.size_flags_stretch_ratio = AREA_ROW_RATIOS[mini(row_index, AREA_ROW_RATIOS.size() - 1)]
		row.add_theme_constant_override("separation", UITokens.SPACE_MD)
		_areas_box.add_child(row)
		for column in AREA_COLUMNS:
			var index: int = row_index * AREA_COLUMNS + column
			if index >= areas.size():
				# Hueco: mantiene el ancho de las columnas de la última fila.
				var filler := Control.new()
				filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(filler)
				continue
			row.add_child(_make_block(areas[index], 1.0))

	for block: Dictionary in side:
		var ratio: float = OTHER_BLOCK_STRETCH if str(block.get("kind", "")) == KIND_OTHER else 1.0
		_side_box.add_child(_make_block(block, ratio))
	if _side_footer != null:
		_side_box.move_child(_side_footer, -1)

	_select_in_cells()


## Coloca `footer` al final de la columna lateral (una sola vez; el componente no lo libera).
func set_side_footer(footer: Control) -> void:
	_side_footer = footer
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer.size_flags_stretch_ratio = SIDE_FOOTER_STRETCH
	_side_box.add_child(footer)


## Hace destellar las celdas indicadas (una mejora de su valor). Ignora ids que no estén.
func flash_cells(skill_ids: Array[String]) -> void:
	for skill_id in skill_ids:
		var cell: SkillIconCell = _cells.get(skill_id) as SkillIconCell
		if cell != null:
			cell.flash()


## Actualiza una celda en sitio (valor, bloqueo, tooltip). La selección y el foco se conservan.
func update_cell(cell_data: Dictionary) -> void:
	var cell: SkillIconCell = _cells.get(str(cell_data.get("id", ""))) as SkillIconCell
	if cell != null:
		_setup_cell(cell, cell_data)


func set_selected(skill_id: String) -> void:
	_selected_id = skill_id
	_select_in_cells()


## Tamaño del recuadro del icono (px) y tamaños de fuente (tokens). Se reaplica a las celdas existentes.
func set_metrics(icon_px: int, pct_font: int, initials_font: int) -> void:
	_icon_px = icon_px
	_pct_font = pct_font
	_initials_font = initials_font
	for cell_value: Variant in _cells.values():
		(cell_value as SkillIconCell).set_metrics(_icon_px, _pct_font, _initials_font)


## Foco inicial (diferido: el nodo puede acabar de hacerse visible): la celda seleccionada o la primera.
func focus_first() -> void:
	call_deferred("_focus_first_now")


func focus_cell(skill_id: String) -> void:
	var cell: SkillIconCell = _cells.get(skill_id) as SkillIconCell
	if cell != null and cell.is_visible_in_tree():
		cell.grab_focus()


## Id de la celda enfocada ("" si el foco no está en la rejilla).
func get_focused_id() -> String:
	for skill_id: String in _cells.keys():
		if (_cells[skill_id] as SkillIconCell).has_focus():
			return skill_id
	return ""


# ============================================================
# CONSTRUCCIÓN
# ============================================================

func _clear() -> void:
	for container: Container in [_areas_box, _side_box]:
		for child in container.get_children():
			if child == _side_footer:
				continue
			container.remove_child(child)
			child.queue_free()
	_cells.clear()
	_order.clear()


func _make_block(block: Dictionary, ratio: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = ratio
	panel.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_PANEL_ALT, UITokens.COLOR_BORDER, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_CARD, UITokens.SPACE_SM))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	panel.add_child(box)

	var title := Label.new()
	title.text = str(block.get("title", "")).to_upper()
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	title.add_theme_color_override("font_color", UITokens.COLOR_ACCENT)
	box.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	box.add_child(scroll)

	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", UITokens.SPACE_XS)
	flow.add_theme_constant_override("v_separation", UITokens.SPACE_XS)
	scroll.add_child(flow)

	for cell_value: Variant in block.get("cells", []) as Array:
		var cell_data: Dictionary = cell_value as Dictionary
		var cell := SkillIconCell.new()
		cell.set_metrics(_icon_px, _pct_font, _initials_font)
		_setup_cell(cell, cell_data)
		cell.pressed.connect(_on_cell_pressed)
		cell.focus_entered.connect(_on_cell_focus_entered.bind(cell))
		cell.focus_exited.connect(_on_cell_focus_exited)
		flow.add_child(cell)
		_cells[cell.skill_id] = cell
		_order.append(cell.skill_id)
	return panel


func _setup_cell(cell: SkillIconCell, cell_data: Dictionary) -> void:
	cell.setup(
		str(cell_data.get("id", "")),
		str(cell_data.get("initials", "")),
		str(cell_data.get("pct", "")),
		bool(cell_data.get("locked", false)),
		str(cell_data.get("tooltip", "")),
		cell_data.get("icon", null) as Texture2D)


func _select_in_cells() -> void:
	for skill_id: String in _cells.keys():
		(_cells[skill_id] as SkillIconCell).set_selected(skill_id == _selected_id)


# ============================================================
# FOCO E INTENCIONES
# ============================================================

func _focus_first_now() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if _selected_id != "" and _cells.has(_selected_id):
		focus_cell(_selected_id)
	elif not _order.is_empty():
		focus_cell(_order[0])


func _on_cell_pressed(cell: SkillIconCell) -> void:
	skill_pressed.emit(cell.skill_id)


func _on_cell_focus_entered(cell: SkillIconCell) -> void:
	skill_focused.emit(cell.skill_id)


func _on_cell_focus_exited() -> void:
	# El foco puede estar pasando a otra celda: se decide un frame después.
	call_deferred("_check_focus_cleared")


func _check_focus_cleared() -> void:
	if not is_inside_tree():
		return
	var focus_node: Control = get_viewport().gui_get_focus_owner()
	if not (focus_node is SkillIconCell):
		focus_cleared.emit()
