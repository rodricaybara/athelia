class_name CombatLogView
extends PanelContainer

## CombatLogView — Registro de combate plegable y semitransparente (Spike 25c)

const TOGGLE_ACTION: StringName = &"combat_toggle_log"
const LIST_HEIGHT: int = 120

var _header: Button = null
var _scroll: ScrollContainer = null
var _list: VBoxContainer = null


func _ready() -> void:
	_ensure_action()
	add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_COMBAT_LOG_PANEL, UITokens.BORDER_PANEL, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_PANEL, UITokens.SPACE_SM))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UITokens.SPACE_XS)
	add_child(column)

	_header = Button.new()
	_header.flat = true
	_header.focus_mode = Control.FOCUS_NONE
	_header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_header.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	_header.add_theme_color_override("font_color", UITokens.COLOR_ACCENT)
	_header.pressed.connect(toggle)
	column.add_child(_header)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size.y = LIST_HEIGHT
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 0)
	_scroll.add_child(_list)
	_render_header()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed(TOGGLE_ACTION):
		return
	toggle()
	get_viewport().set_input_as_handled()


func toggle() -> void:
	_scroll.visible = not _scroll.visible
	_render_header()
	if _scroll.visible:
		_scroll_to_end()


func append(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
	label.add_theme_constant_override("outline_size", UITokens.TEXT_OUTLINE_SIZE)
	label.add_theme_color_override("font_outline_color", UITokens.COLOR_TEXT_OUTLINE)
	_list.add_child(label)
	_scroll_to_end()


func clear() -> void:
	for child in _list.get_children():
		child.queue_free()


## Un frame de margen para que el ScrollContainer conozca la altura de la línea nueva.
func _scroll_to_end() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_list.size.y)


func _render_header() -> void:
	var key_name: String = ""
	for event in InputMap.action_get_events(TOGGLE_ACTION):
		var key := event as InputEventKey
		if key != null:
			var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			key_name = OS.get_keycode_string(code)
			break
	_header.text = "%s %s" % ["–" if _scroll.visible else "+", tr("COMBAT_LOG_TITLE") % key_name]


## L por defecto; si el proyecto define la acción en su InputMap, manda esa.
func _ensure_action() -> void:
	if InputMap.has_action(TOGGLE_ACTION):
		return
	InputMap.add_action(TOGGLE_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_L
	InputMap.action_add_event(TOGGLE_ACTION, key)
