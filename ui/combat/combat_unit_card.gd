class_name CombatUnitCard
extends PanelContainer

## CombatUnitCard — Tarjeta de un combatiente (Spike 25c)
##
## La usan la tarjeta del protagonista y la de la ficha señalada. De los enemigos solo se ve
## el estado aparente, nunca las cifras.

## M-2B — Clic en la línea «Movimiento». La tarjeta no decide nada: avisa.
signal movement_pressed

var _movement_enabled: bool = false
var _movement_caption: Label = null
var _title: Label = null
var _health_value: Label = null
var _health_bar: ProgressBar = null
var _stamina_row: Control = null
var _stamina_value: Label = null
var _stamina_bar: ProgressBar = null
var _movement_row: Control = null
var _movement_value: Label = null
var _statuses: VBoxContainer = null
var _status_signature: String = "-"


func _ready() -> void:
	add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_COMBAT_PANEL, UITokens.BORDER_PANEL, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_PANEL, UITokens.SPACE_MD))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UITokens.SPACE_XS)
	add_child(column)

	_title = _make_label(column, UITokens.FONT_SIZE_MD, UITokens.COLOR_TEXT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var health: Dictionary = _make_gauge(column, "COMBAT_BAR_HEALTH")
	_health_value = health["value"]
	_health_bar = health["bar"]
	var stamina: Dictionary = _make_gauge(column, "COMBAT_BAR_STAMINA")
	_stamina_row = stamina["row"]
	_stamina_value = stamina["value"]
	_stamina_bar = stamina["bar"]
	_set_fill(_stamina_bar, UITokens.COLOR_GAUGE_EN_PARTY)

	# M-1B — «Movimiento 2/3»: solo en la ficha del protagonista durante su turno
	_movement_row = HBoxContainer.new()
	_movement_row.mouse_filter = Control.MOUSE_FILTER_STOP
	_movement_row.gui_input.connect(_on_movement_input)
	column.add_child(_movement_row)
	_movement_caption = _make_label(_movement_row, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	_movement_caption.text = tr("COMBAT_BAR_MOVEMENT")
	_movement_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_movement_value = _make_label(_movement_row, UITokens.FONT_SIZE_SM, UITokens.COLOR_TEXT)
	_movement_row.visible = false

	_statuses = VBoxContainer.new()
	_statuses.add_theme_constant_override("separation", UITokens.SPACE_XS)
	column.add_child(_statuses)


func _on_movement_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	_movement_row.accept_event()
	if _movement_enabled:
		movement_pressed.emit()


func render(data: CombatTokenData, title: String) -> void:
	_title.text = title
	_health_bar.max_value = maxi(data.hp_max, 1)
	_health_bar.value = data.hp_current
	_set_fill(_health_bar, UITokens.COLOR_GAUGE_HP_PARTY if data.is_party else UITokens.COLOR_FIGURE_HP_ENEMY)
	if data.is_party:
		_health_value.text = "%d/%d" % [data.hp_current, data.hp_max]
	else:
		var state: String = "defeated" if data.is_defeated else String(data.hp_state)
		_health_value.text = "" if state.is_empty() else tr("COMBAT_STATE_%s" % state.to_upper())
	_stamina_row.visible = data.is_party
	_stamina_bar.visible = data.is_party
	if data.is_party:
		_stamina_bar.max_value = maxi(data.stamina_max, 1)
		_stamina_bar.value = data.stamina_current
		_stamina_value.text = "%d/%d" % [data.stamina_current, data.stamina_max]
	_movement_row.visible = data.movement_max >= 0
	if data.movement_max >= 0:
		_movement_value.text = "%d/%d" % [data.movement_left, data.movement_max]
		_movement_value.add_theme_color_override("font_color",
			UITokens.COLOR_TEXT if data.movement_left > 0 else UITokens.COLOR_TEXT_MUTED)
		_movement_enabled = data.movement_reason_key.is_empty()
		_movement_caption.add_theme_color_override("font_color",
			UITokens.TEXT_SECONDARY if _movement_enabled else UITokens.COLOR_TEXT_MUTED)
		_movement_row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _movement_enabled \
			else Control.CURSOR_ARROW
		_movement_row.tooltip_text = "" if _movement_enabled else tr(data.movement_reason_key)
	_render_statuses(data.statuses)


func _render_statuses(statuses: Array) -> void:
	var signature: String = ""
	for status in statuses:
		signature += "%s:%d;" % [status["id"], int(status.get("turns", 0))]
	if signature == _status_signature:
		return
	_status_signature = signature
	for child in _statuses.get_children():
		child.queue_free()
	for status in statuses:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITokens.SPACE_XS)
		_statuses.add_child(row)
		var icon := TextureRect.new()
		icon.texture = status["icon"]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(UITokens.FONT_SIZE_LG, UITokens.FONT_SIZE_LG)
		icon.modulate = UITokens.status_color(status["tone"])
		row.add_child(icon)
		var label: Label = _make_label(row, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
		var turns: int = int(status.get("turns", 0))
		var status_name: String = tr(status["name_key"])
		label.text = status_name if turns <= 0 else tr("COMBAT_STATUS_TURNS") % [status_name, turns]


func _make_gauge(parent: Node, name_key: String) -> Dictionary:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var caption: Label = _make_label(row, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	caption.text = tr(name_key)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value: Label = _make_label(row, UITokens.FONT_SIZE_SM, UITokens.COLOR_TEXT)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = UITokens.SPACE_SM
	bar.add_theme_stylebox_override("background", UITokens.make_stylebox(
		UITokens.COLOR_BG, Color.TRANSPARENT, 0, UITokens.BORDER_RADIUS_SM, 0))
	parent.add_child(bar)
	return {"row": row, "value": value, "bar": bar}


func _set_fill(bar: ProgressBar, color: Color) -> void:
	bar.add_theme_stylebox_override("fill", UITokens.make_stylebox(
		color, Color.TRANSPARENT, 0, UITokens.BORDER_RADIUS_SM, 0))


func _make_label(parent: Node, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
