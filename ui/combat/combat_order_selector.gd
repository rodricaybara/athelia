class_name CombatOrderSelector
extends VBoxContainer

## CombatOrderSelector — View del selector de orden (IA-3b)
##
## Botón con la orden activa, una línea de estado y la lista de órdenes hacia el lado. Todo lo
## que pinta sale de CombatOrderViewModel; no accede a core. CombatArenaPanel la crea, la coloca
## bajo la ficha del companion y llama a render().
##
## Se construye por código porque su sitio depende de qué ficha haya en la columna aliada.

const SHORTCUT_ACTION: StringName = &"combat_cycle_order"

var _vm: CombatOrderViewModel = null
var _button: UIButton = null
var _status: Label = null
## top_level: no ocupa sitio en la columna ni mueve las fichas al abrirse.
var _list: PanelContainer = null
## order_id → UIButton de la lista.
var _list_buttons: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_constant_override("separation", UITokens.SPACE_XS)
	visible = false

	_button = _make_button(self, UIButton.Variant.SECONDARY)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# El de UIButton no se lee sobre este fondo y aquí el botón pasa mucho tiempo desactivado.
	_button.add_theme_color_override("font_disabled_color", UITokens.COLOR_TEXT_MUTED)
	_button.pressed.connect(_on_button_pressed)

	# Siempre visible, aunque vacía: así las fichas no saltan al aparecer un aviso.
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	_status.add_theme_constant_override("outline_size", UITokens.TEXT_OUTLINE_SIZE)
	_status.add_theme_color_override("font_outline_color", UITokens.COLOR_TEXT_OUTLINE)
	add_child(_status)

	_list = PanelContainer.new()
	_list.top_level = true
	_list.z_index = 1
	_list.visible = false
	_list.add_theme_stylebox_override("panel", _make_list_style())
	add_child(_list)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UITokens.SPACE_XS)
	_list.add_child(column)


func setup(view_model: CombatOrderViewModel) -> void:
	_vm = view_model
	var column: Node = _list.get_child(0)
	for order_id in _vm.order_ids():
		var entry: UIButton = _make_button(column, UIButton.Variant.SECONDARY)
		entry.pressed.connect(_on_entry_pressed.bind(order_id))
		_list_buttons[order_id] = entry
	render()


func render() -> void:
	if _vm == null:
		return
	visible = _vm.has_selector()
	if not _vm.can_change():
		_list.visible = false
	if not _vm.has_selector():
		return

	_button.text = tr("COMBAT_ORDER_LABEL") % tr(_vm.order_name_key(_vm.order_id))
	_button.disabled = not _vm.can_change()
	_button.tooltip_text = _button_tooltip()

	_render_status()

	for order_id in _list_buttons:
		var entry: UIButton = _list_buttons[order_id]
		entry.text = tr(_vm.order_name_key(order_id))
		entry.tooltip_text = tr(_vm.order_description_key(order_id))
		var variant_wanted: UIButton.Variant = UIButton.Variant.PRIMARY if order_id == _vm.order_id else UIButton.Variant.SECONDARY
		if entry.variant != variant_wanted:
			entry.set_variant(variant_wanted)


func _unhandled_input(event: InputEvent) -> void:
	if _vm == null or not _vm.can_change():
		return
	if not InputMap.has_action(SHORTCUT_ACTION) or not event.is_action_pressed(SHORTCUT_ACTION):
		return
	_list.visible = false
	_vm.request_cycle()
	get_viewport().set_input_as_handled()


## Protagonista o companion caídos se dicen siempre; si no, el aviso de «sin efecto».
## El «solo en tu turno» va en el tooltip para no parpadear en cada turno enemigo.
func _render_status() -> void:
	var key: String = _vm.lock_key()
	var color: Color = UITokens.COLOR_TEXT_MUTED
	if key.is_empty() or key == "COMBAT_ORDER_LOCKED":
		key = _vm.notice_key()
		color = UITokens.COLOR_WARNING
	_status.text = "" if key.is_empty() else tr(key)
	_status.add_theme_color_override("font_color", color)


func _button_tooltip() -> String:
	var text: String = tr(_vm.order_description_key(_vm.order_id))
	if not _vm.can_change():
		return "%s\n%s" % [text, tr(_vm.lock_key())]
	var shortcut: String = _shortcut_text()
	if shortcut.is_empty():
		return text
	return "%s\n%s" % [text, tr("COMBAT_ORDER_SHORTCUT") % shortcut]


## Tecla configurada en el InputMap, no escrita a mano.
func _shortcut_text() -> String:
	if not InputMap.has_action(SHORTCUT_ACTION):
		return ""
	for event in InputMap.action_get_events(SHORTCUT_ACTION):
		var key := event as InputEventKey
		if key != null:
			var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return OS.get_keycode_string(code)
	return ""


func _on_button_pressed() -> void:
	if _list.visible:
		_list.visible = false
		return
	_list.visible = true
	_list.reset_size()
	# A la derecha del botón y creciendo hacia arriba, para no meterse en el registro.
	_list.global_position = Vector2(
		_button.global_position.x + _button.size.x + UITokens.SPACE_SM,
		_button.global_position.y + _button.size.y - _list.size.y)


func _on_entry_pressed(order_id: StringName) -> void:
	_list.visible = false
	_vm.request_order(order_id)


## Sin foco: con el foco en un botón, Tab navegaría por la interfaz en vez de cambiar de
## objetivo. UIButton pone FOCUS_ALL en su _ready(), por eso va después de add_child().
func _make_button(parent: Node, variant: UIButton.Variant) -> UIButton:
	var button := UIButton.new()
	button.variant = variant
	button.btn_size = UIButton.Size.SM
	parent.add_child(button)
	button.focus_mode = Control.FOCUS_NONE
	return button


func _make_list_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = UITokens.COLOR_PANEL
	style.border_color = UITokens.BORDER_PANEL
	style.set_border_width_all(UITokens.BORDER_WIDTH)
	style.set_corner_radius_all(UITokens.BORDER_RADIUS_MD)
	style.set_content_margin_all(UITokens.SPACE_XS)
	return style
