extends CanvasLayer
class_name CombatArenaPanel

## CombatArenaPanel — Pantalla de combate (Spike 25c, maqueta A)
##
## Tablero a pantalla completa y paneles flotantes anclados a las esquinas (sin escalar):
## cabecera arriba a la izquierda; órdenes y tarjeta de la ficha señalada arriba a la derecha;
## protagonista abajo a la izquierda; acciones abajo en el centro; registro abajo a la derecha.
## Al terminar (Spike 25d) los paneles se ocultan y sale CombatSummaryView sobre el tablero.
##
## View MVVM: todo sale de CombatArenaViewModel y sus ViewModels hijos; no accede a core.
## Las acciones se piden a PlayerCombatController, el mismo camino que las teclas.
## La arena es sustituible: solo se usa el contrato descrito en CombatBoardView.

const HEADER_WIDTH: int = 240
const SIDE_WIDTH: int = 230
const PLAYER_WIDTH: int = 270
const LOG_WIDTH_MIN: int = 220
const LOG_WIDTH_MAX: int = 360
## Por debajo de este ancho de ventana, botones de acción pequeños.
const COMPACT_BELOW: float = 1400.0
const PLAYER_ID: String = "player"

var _vm: CombatArenaViewModel = null

var _root: Control = null
var _board: CombatBoardView = null
var _header_title: Label = null
var _header_objective: Label = null
var _order_panel: PanelContainer = null
var _order_companion: Label = null
var _order_selector: CombatOrderSelector = null
var _unit_card: CombatUnitCard = null
var _player_card: CombatUnitCard = null
var _action_bar: CombatActionBar = null
var _log: CombatLogView = null
var _hovered_id: String = ""
## Contenedor de todos los paneles flotantes: se oculta de golpe al enseñar el resumen.
var _hud: Control = null
var _summary: CombatSummaryView = null


func _ready() -> void:
	visible = false
	layer = UITokens.LAYER_COMBAT  # por encima del HUD de exploración

	_vm = CombatArenaViewModel.new()
	_vm.name = "ViewModel"
	add_child(_vm)

	_build()

	_vm.changed.connect(_on_vm_changed)
	# action_menu y order son ViewModels hijos con su PROPIA señal changed.
	_vm.action_menu.changed.connect(_on_vm_changed)
	_vm.order.changed.connect(_on_vm_changed)
	_order_selector.setup(_vm.order)

	_board.combatant_clicked.connect(_vm.request_target)
	_board.combatant_hovered.connect(_on_combatant_hovered)
	_action_bar.slot_pressed.connect(_on_slot_action_pressed)
	# M-2B — la misma función que la tecla M
	_player_card.movement_pressed.connect(_vm.toggle_move_mode)
	_action_bar.slot_hovered.connect(_vm.set_range_hover)  # M-1C
	# M-1B — movimiento del protagonista
	_board.cell_clicked.connect(_vm.request_move_to)
	_board.cell_hovered.connect(_vm.set_cursor_cell)
	# M-2A — retenciones de presentación: las suelta el fin de la animación o ocultar el panel
	_board.move_presented.connect(_vm.notify_move_presented)
	visibility_changed.connect(_on_panel_visibility_changed)
	_summary.continue_pressed.connect(_vm.request_continue)
	_summary.collect_pressed.connect(_vm.request_collect)
	_summary.collect_all_pressed.connect(_vm.request_collect_all)
	_root.resized.connect(_on_root_resized)
	_on_root_resized()

	_render_background()
	# SceneOrchestrator instancia el overlay sin llamar a ningún método de apertura.
	open()


func open() -> void:
	visible = true


## M-2A — con el panel oculto no hay nada que esperar.
func _on_panel_visibility_changed() -> void:
	if not visible:
		_vm.release_move_holds()


## SceneOrchestrator: esta ventana sabe enseñar el resumen y esperar a «Continuar».
func can_present_result() -> bool:
	return true


# ============================================
# CONSTRUCCIÓN
# ============================================

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Opaco: la exploración sigue viva debajo y no debe verse ni recibir clics.
	var backdrop := ColorRect.new()
	backdrop.color = UITokens.BG_RAISED
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(backdrop)

	_board = CombatBoardView.new()
	_board.name = "Board"
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_board)

	_hud = Control.new()
	_hud.name = "Hud"
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud)

	_build_header()
	_build_side_column()

	_player_card = CombatUnitCard.new()
	_player_card.custom_minimum_size.x = PLAYER_WIDTH
	_player_card.visible = false
	_anchor(_player_card, Control.PRESET_BOTTOM_LEFT)

	_action_bar = CombatActionBar.new()
	_anchor(_action_bar, Control.PRESET_CENTER_BOTTOM)

	_log = CombatLogView.new()
	_anchor(_log, Control.PRESET_BOTTOM_RIGHT)

	# El último hijo: va por encima de todo y recibe las teclas antes que el resto.
	_summary = CombatSummaryView.new()
	_summary.name = "Summary"
	_root.add_child(_summary)


func _build_header() -> void:
	var panel := _make_panel()
	panel.custom_minimum_size.x = HEADER_WIDTH
	_anchor(panel, Control.PRESET_TOP_LEFT)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_header_title = _make_label(column, UITokens.FONT_SIZE_LG, UITokens.COLOR_TEXT)
	_header_objective = _make_label(column, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)


func _build_side_column() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = SIDE_WIDTH
	column.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_anchor(column, Control.PRESET_TOP_RIGHT)

	_order_panel = _make_panel()
	_order_panel.visible = false
	column.add_child(_order_panel)
	var orders := VBoxContainer.new()
	orders.add_theme_constant_override("separation", UITokens.SPACE_XS)
	_order_panel.add_child(orders)
	var title: Label = _make_label(orders, UITokens.FONT_SIZE_MD, UITokens.COLOR_TEXT)
	_order_companion = _make_label(orders, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	_order_selector = CombatOrderSelector.new()
	_order_selector.name = "OrderSelector"
	orders.add_child(_order_selector)
	title.text = tr("COMBAT_ORDERS_TITLE") % _order_selector.shortcut_text()

	_unit_card = CombatUnitCard.new()
	_unit_card.visible = false
	column.add_child(_unit_card)


## Pega `control` a su esquina con margen; crece hacia dentro según su contenido.
func _anchor(control: Control, preset: Control.LayoutPreset) -> void:
	_hud.add_child(control)
	control.set_anchors_preset(preset)
	var margin: int = UITokens.SPACE_LG
	var right: bool = preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]
	var bottom: bool = preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM]
	var x: int = -margin if right else margin
	var y: int = -margin if bottom else margin
	if preset == Control.PRESET_CENTER_BOTTOM:
		x = 0
		control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	else:
		control.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN if bottom else Control.GROW_DIRECTION_END
	var corner := Vector2(x, y)
	_snap(control, corner)
	# Un Control anclado no encoge solo cuando su contenido encoge.
	control.minimum_size_changed.connect(_snap.bind(control, corner), CONNECT_DEFERRED)


## Rectángulo vacío en la esquina: el tamaño mínimo lo extiende en la dirección de crecimiento.
func _snap(control: Control, corner: Vector2) -> void:
	control.offset_left = corner.x
	control.offset_right = corner.x
	control.offset_top = corner.y
	control.offset_bottom = corner.y


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_COMBAT_PANEL, UITokens.BORDER_PANEL, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_PANEL, UITokens.SPACE_MD))
	return panel


func _make_label(parent: Node, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


## M-1B — Teclado del movimiento. Solo con la ventana visible y sin resumen; M abre/cierra el modo,
## las direcciones mueven el cursor, Intro/Espacio confirman y ui_cancel sale (solo si el modo está abierto).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or _summary.visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("combat_move_mode"):
		_vm.toggle_move_mode()
	elif event.is_action("combat_show_range"):
		_vm.toggle_range()
	elif not _vm.move_mode:
		return
	elif event.is_action("ui_cancel"):
		_vm.cancel_move_mode()
	elif event.is_action("combat_move_confirm"):
		_vm.confirm_cursor()
	elif event.is_action("combat_move_left"):
		_vm.move_cursor(Vector2i.LEFT)
	elif event.is_action("combat_move_right"):
		_vm.move_cursor(Vector2i.RIGHT)
	elif event.is_action("combat_move_up"):
		_vm.move_cursor(Vector2i.UP)
	elif event.is_action("combat_move_down"):
		_vm.move_cursor(Vector2i.DOWN)
	else:
		return
	get_viewport().set_input_as_handled()


func _on_root_resized() -> void:
	var compact: bool = _root.size.x < COMPACT_BELOW
	_action_bar.set_compact(compact)
	var side: int = CombatActionBar.BUTTON_SIDE_COMPACT if compact else CombatActionBar.BUTTON_SIDE
	var gap: int = CombatActionBar.BUTTON_GAP_COMPACT if compact else CombatActionBar.BUTTON_GAP
	var bar_width: float = CombatActionBar.SLOT_ORDER.size() * (side + gap) - gap + 2 * UITokens.SPACE_SM
	# El registro ocupa lo que quede entre la barra de acciones y el borde.
	var free_width: float = (_root.size.x - bar_width) * 0.5 - UITokens.SPACE_LG - UITokens.SPACE_SM
	_log.custom_minimum_size.x = clampf(free_width, LOG_WIDTH_MIN, LOG_WIDTH_MAX)


# ============================================
# CALLBACK ÚNICO DEL VIEWMODEL
# ============================================

func _on_vm_changed(reason: String) -> void:
	match reason:
		"tokens":
			_render_tokens()
		"log_entry":
			_render_new_log_entry()
		"feedback":
			var feedback: Dictionary = _vm.last_feedback
			_board.show_event(feedback["kind"], feedback["entity_id"], feedback["data"])
		"background":
			_render_background()
		"order":
			_render_order()
		"summary":
			_render_summary()
		"summary_loot":
			_summary.refresh_loot(_vm.summary)
		"combat_ended":
			_render_combat_ended()
		"slots", "opened":
			_action_bar.render(_vm.action_menu.action_slots)
		"resources":
			pass  # PV y estamina llegan por "tokens"
		"moved":
			# M-1B — antes que "tokens": sync() no debe teletransportar la ficha que se anima
			var move: Dictionary = _vm.last_move
			_board.animate_move(move["entity_id"], move["path"], move["duration"])
		"move_mode":
			_board.set_move_overlay(_vm.reachable_cells, _vm.cursor_cell, _vm.move_mode)
		"range":
			_render_range()
		_:
			push_warning("[CombatArenaPanel] Razón desconocida: %s" % reason)


## M-1C — casillas, marcas en las fichas y texto del alcance de referencia.
func _render_range() -> void:
	_board.set_range_overlay(_vm.range_area)
	_board.sync(_vm.combat_tokens)
	var text: String = ""
	if _vm.range_value == 1:
		text = tr("COMBAT_RANGE_REFERENCE_ONE")
	elif _vm.range_value > 1:
		text = tr("COMBAT_RANGE_REFERENCE") % _vm.range_value
	if not text.is_empty() and not _vm.range_enforced:
		text = "%s · %s" % [text, tr("COMBAT_RANGE_NOT_ENFORCED")]
	_action_bar.set_range_text(text)


func _render_background() -> void:
	_board.set_background(_vm.background_texture)


func _render_tokens() -> void:
	_board.configure(_vm.board_size)
	_board.sync(_vm.combat_tokens)
	_render_header()
	_render_player_card()
	_render_unit_card()
	_render_order()


func _render_header() -> void:
	var current: CombatTokenData = null
	for data in _vm.combat_tokens:
		if data.is_current_turn:
			current = data
	if current == null:
		_header_title.text = tr("COMBAT_HEADER_ROUND") % _vm.round_number
	elif current.entity_id == PLAYER_ID:
		_header_title.text = tr("COMBAT_HEADER_PLAYER_TURN") % _vm.round_number
	else:
		_header_title.text = tr("COMBAT_HEADER_OTHER_TURN") % [_vm.round_number, _name_of(current)]
	_header_objective.text = tr("COMBAT_OBJECTIVE_DEFEAT") % _vm.enemies_remaining()


func _render_player_card() -> void:
	var data: CombatTokenData = _data_for(PLAYER_ID)
	_player_card.visible = data != null
	if data == null:
		return
	var title: String = _name_of(data)
	if data.is_current_turn:
		title = tr("COMBAT_CARD_YOUR_TURN") % title
	_player_card.render(data, title)


## La ficha bajo el ratón; si no hay, el enemigo señalado como objetivo.
func _render_unit_card() -> void:
	var data: CombatTokenData = _data_for(_hovered_id)
	if data == null:
		for token in _vm.combat_tokens:
			if token.is_targeted and not token.is_party:
				data = token
	var show_card: bool = data != null and not data.has_fled
	_unit_card.visible = show_card
	if show_card:
		_unit_card.render(data, _name_of(data))


func _render_order() -> void:
	_order_selector.render()
	_order_panel.visible = _vm.order.has_selector()
	var companion: CombatTokenData = _data_for(_vm.order.companion_id)
	_order_companion.text = "" if companion == null else _name_of(companion)


func _on_combatant_hovered(entity_id: String) -> void:
	_hovered_id = entity_id
	_render_unit_card()


func _data_for(entity_id: String) -> CombatTokenData:
	for data in _vm.combat_tokens:
		if data.entity_id == entity_id:
			return data
	return null


func _name_of(data: CombatTokenData) -> String:
	return data.full_name if not data.full_name.is_empty() else data.entity_id


# ============================================
# REGISTRO
# ============================================

func _render_new_log_entry() -> void:
	var entry: LogEntryData = _vm.log_entries[-1]
	_log.append(tr(entry.text_key) % entry.format_args, _color_for_grade(entry.grade))


func _color_for_grade(grade: int) -> Color:
	match grade:
		SkillRoller.RollResult.FUMBLE:
			return UITokens.COLOR_LOG_FUMBLE
		SkillRoller.RollResult.FAILURE:
			return UITokens.COLOR_LOG_FAILURE
		SkillRoller.RollResult.SPECIAL:
			return UITokens.COLOR_TURN_INDICATOR
		SkillRoller.RollResult.CRITICAL:
			return UITokens.COLOR_LOG_CRITICAL
		_:
			return UITokens.COLOR_TEXT  # SUCCESS y sin grado (-1)


# ============================================
# ACCIONES Y CIERRE
# ============================================

func _on_slot_action_pressed(slot_id: String) -> void:
	var controller: Node = get_tree().get_first_node_in_group("player_combat_controller")
	if controller == null:
		push_error("[CombatArenaPanel] PlayerCombatController no encontrado — no se puede pedir la acción")
		return
	controller.request_slot(slot_id)


func _render_summary() -> void:
	_hovered_id = ""
	_hud.visible = false
	_summary.show_summary(_vm.summary)


func _render_combat_ended() -> void:
	_summary.hide_summary()
	_board.clear()
	_action_bar.set_range_text("")
	_log.clear()
	_hovered_id = ""
	_player_card.visible = false
	_unit_card.visible = false
	_order_panel.visible = false
	_render_background()  # _vm.background_texture ya es null en este punto
	visible = false
