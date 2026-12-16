class_name CombatActionBar
extends VBoxContainer

## CombatActionBar — Fila de 9 acciones y línea de ayuda de la acción bajo el ratón (Spike 25c)

signal slot_pressed(slot_id: String)
## M-1C — ratón sobre un botón ("" al salir).
signal slot_hovered(slot_id: String)

const SLOT_ORDER: Array[String] = [
	"attack_1", "attack_2", "attack_3", "attack_4",
	"dodge", "defense", "escape",
	"consumable_1", "consumable_2",
]
const BUTTON_SIDE: int = 72
const BUTTON_SIDE_COMPACT: int = 56
const BUTTON_GAP: int = 6
const BUTTON_GAP_COMPACT: int = 4

var _row: HBoxContainer = null
var _hint: Label = null
var _range_label: Label = null
var _buttons: Dictionary = {}
var _slots: Dictionary = {}
var _hovered: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", UITokens.SPACE_XS)

	# M-1C — solo visible con un alcance en pantalla; la barra crece hacia arriba.
	_range_label = Label.new()
	_range_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_range_label.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	_range_label.add_theme_color_override("font_color", UITokens.COLOR_RANGE_OUT_RING)
	_range_label.add_theme_constant_override("outline_size", UITokens.TEXT_OUTLINE_SIZE)
	_range_label.add_theme_color_override("font_outline_color", UITokens.COLOR_TEXT_OUTLINE)
	_range_label.visible = false
	add_child(_range_label)

	# Siempre presente, aunque vacía, para que la barra no salte.
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	_hint.add_theme_color_override("font_color", UITokens.COLOR_TEXT)
	_hint.add_theme_constant_override("outline_size", UITokens.TEXT_OUTLINE_SIZE)
	_hint.add_theme_color_override("font_outline_color", UITokens.COLOR_TEXT_OUTLINE)
	_hint.clip_text = true
	add_child(_hint)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_COMBAT_PANEL, UITokens.BORDER_PANEL, UITokens.BORDER_WIDTH,
		UITokens.BORDER_RADIUS_LG, UITokens.SPACE_SM))
	add_child(panel)

	_row = HBoxContainer.new()
	panel.add_child(_row)
	for slot_id in SLOT_ORDER:
		var button := CombatActionButton.new()
		_row.add_child(button)
		button.pressed.connect(slot_pressed.emit.bind(slot_id))
		button.mouse_entered.connect(_on_hover.bind(slot_id))
		button.mouse_exited.connect(_on_hover.bind(""))
		_buttons[slot_id] = button
	set_compact(false)


func set_compact(compact: bool) -> void:
	var side: int = BUTTON_SIDE_COMPACT if compact else BUTTON_SIDE
	_row.add_theme_constant_override("separation", BUTTON_GAP_COMPACT if compact else BUTTON_GAP)
	for button in _buttons.values():
		button.custom_minimum_size = Vector2(side, side)


func render(slots: Array) -> void:
	for slot in slots:
		var button: CombatActionButton = _buttons.get(slot.slot_id)
		if button == null:
			continue
		_slots[slot.slot_id] = slot
		button.set_slot(slot)
	_render_hint()


## M-1C — Línea del alcance de referencia ("" la oculta).
func set_range_text(text: String) -> void:
	_range_label.text = text
	_range_label.visible = not text.is_empty()


func _on_hover(slot_id: String) -> void:
	_hovered = slot_id
	_render_hint()
	slot_hovered.emit(slot_id)


## «Nombre · coste» y, si está apagado, por qué.
func _render_hint() -> void:
	var slot: CombatHudViewModel.ActionSlotData = _slots.get(_hovered)
	if slot == null:
		_hint.text = ""
		return
	var text: String = slot.display_name
	if not slot.is_empty and slot.stamina_cost > 0:
		text = tr("COMBAT_ACTION_COST") % [slot.display_name, slot.stamina_cost]
	if not slot.reason_key.is_empty():
		var reason: String = tr(slot.reason_key)
		if not slot.reason_args.is_empty():
			reason = reason % slot.reason_args
		text = reason if text.is_empty() else "%s — %s" % [text, reason]
	_hint.text = text
