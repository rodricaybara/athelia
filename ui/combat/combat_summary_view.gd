class_name CombatSummaryView
extends Control

## CombatSummaryView — Resumen de fin de combate (Spike 25d, maqueta A)
##
## Panel central sobre el tablero atenuado. Solo pinta CombatSummaryData y avisa con
## continue_pressed. Mientras está visible se queda con los clics y las teclas.

signal continue_pressed
signal collect_pressed(index: int)
signal collect_all_pressed

const PANEL_WIDTH: int = 720
const BUTTON_WIDTH: int = 260
## Alto mínimo de la zona con desplazamiento en ventanas muy bajas.
const SCROLL_HEIGHT_MIN: int = 120
const FADE_TIME: float = 0.2

var _panel: PanelContainer = null
var _title: Label = null
var _subtitle: Label = null
var _scroll: ScrollContainer = null
var _content: VBoxContainer = null
var _button: UIButton = null
var _collect_all_button: UIButton = null
var _loot_box: VBoxContainer = null
var _data: CombatSummaryData = null
## false mientras dura la pausa del último golpe: ningún botón responde.
var _input_enabled: bool = false
var _tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()
	resized.connect(_queue_fit)


func show_summary(data: CombatSummaryData) -> void:
	_title.text = tr("COMBAT_SUMMARY_TITLE_%s" % data.outcome.to_upper())
	_subtitle.text = tr("COMBAT_SUMMARY_ROUNDS") % data.rounds
	_button.text = tr("COMBAT_SUMMARY_CONTINUE")
	_collect_all_button.text = tr("COMBAT_SUMMARY_LOOT_COLLECT_ALL")
	_data = data
	_input_enabled = false
	_fill(data)
	_update_footer()
	_button.disabled = true
	_collect_all_button.disabled = true
	modulate.a = 0.0
	visible = true
	_queue_fit()
	_reveal(data.reveal_delay)


## El botín cambió (se recogió algo): se redibuja solo esa sección y el pie.
func refresh_loot(data: CombatSummaryData) -> void:
	_data = data
	_fill_loot(data)
	_update_footer()
	_grab_default_focus()
	_queue_fit()


func hide_summary() -> void:
	if _tween != null:
		_tween.kill()
	visible = false


func _unhandled_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()


# ============================================
# CONSTRUCCIÓN
# ============================================

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = UITokens.COLOR_SUMMARY_DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = PANEL_WIDTH
	_panel.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.COLOR_SUMMARY_PANEL, UITokens.COLOR_PRIMARY, UITokens.BORDER_WIDTH,
		UITokens.RADIUS_PANEL, UITokens.SPACE_XL))
	center.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_panel.add_child(column)

	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	column.add_child(heading)
	_title = _make_label(heading, UITokens.FONT_SIZE_HEADLINE, UITokens.COLOR_ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle = _make_label(heading, UITokens.FONT_SIZE_MD, UITokens.COLOR_TEXT_MUTED)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", UITokens.SPACE_LG)
	_scroll.add_child(_content)
	_content.minimum_size_changed.connect(_queue_fit)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", UITokens.SPACE_LG)
	column.add_child(footer)
	_collect_all_button = UIButton.new()
	_collect_all_button.variant = UIButton.Variant.SECONDARY
	_collect_all_button.btn_size = UIButton.Size.LG
	_collect_all_button.custom_minimum_size.x = BUTTON_WIDTH
	footer.add_child(_collect_all_button)
	_collect_all_button.pressed.connect(_on_collect_all_pressed)
	_button = UIButton.new()
	_button.btn_size = UIButton.Size.LG
	_button.custom_minimum_size.x = BUTTON_WIDTH
	footer.add_child(_button)
	_button.pressed.connect(_on_button_pressed)


# ============================================
# CONTENIDO
# ============================================

func _fill(data: CombatSummaryData) -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()

	var party: VBoxContainer = _make_section("COMBAT_SUMMARY_PARTY")
	for member in data.party:
		var color: Color = UITokens.COLOR_WARNING if member["warning"] else UITokens.COLOR_TEXT
		_make_row(party, member["name"], member["detail"], color)

	var enemies: VBoxContainer = _make_section("COMBAT_SUMMARY_ENEMIES")
	_make_names_row(enemies, "COMBAT_SUMMARY_DEFEATED", data.defeated)
	_make_names_row(enemies, "COMBAT_SUMMARY_FLED", data.fled)
	_make_names_row(enemies, "COMBAT_SUMMARY_STANDING", data.standing)

	_loot_box = VBoxContainer.new()
	_content.add_child(_loot_box)
	_fill_loot(data)

	if data.improvements.is_empty():
		return
	var skills: VBoxContainer = _make_section("COMBAT_SUMMARY_IMPROVEMENTS")
	for entry in data.improvements:
		_make_row(skills,
			tr("COMBAT_SUMMARY_SKILL") % [entry["name"], entry["skill_name"]],
			tr("COMBAT_SUMMARY_VALUES") % [entry["old_value"], entry["new_value"]],
			UITokens.COLOR_SUCCESS_SOFT)


## Sección «Botín»: una línea por objeto con su botón «Recoger», o su estado si ya no hay nada que hacer.
func _fill_loot(data: CombatSummaryData) -> void:
	for child in _loot_box.get_children():
		_loot_box.remove_child(child)
		child.queue_free()
	if data.loot.is_empty():
		return
	var section: VBoxContainer = _make_section("COMBAT_SUMMARY_LOOT", _loot_box)
	for index in data.loot.size():
		_make_loot_row(section, data.loot[index], index)


func _make_loot_row(section: VBoxContainer, entry: Dictionary, index: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_LG)
	section.add_child(row)
	var left: Label = _make_label(row, UITokens.FONT_SIZE_LG, UITokens.COLOR_TEXT)
	left.text = tr("COMBAT_SUMMARY_LOOT_LINE") % [entry["name"], entry["quantity"]]
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match entry["state"]:
		CombatSummaryData.LOOT_PENDING:
			var collect := UIButton.new()
			collect.variant = UIButton.Variant.SECONDARY
			collect.btn_size = UIButton.Size.SM
			collect.text = tr("COMBAT_SUMMARY_LOOT_COLLECT")
			collect.disabled = not _input_enabled
			row.add_child(collect)
			# Solo con ratón: el teclado se queda en el pie (Recoger todo / Continuar).
			collect.focus_mode = Control.FOCUS_NONE
			collect.pressed.connect(func() -> void: collect_pressed.emit(index))
		CombatSummaryData.LOOT_COLLECTED:
			var done: Label = _make_label(row, UITokens.FONT_SIZE_LG, UITokens.COLOR_SUCCESS_SOFT)
			done.text = tr("COMBAT_SUMMARY_LOOT_COLLECTED")
		_:
			var no_fit: Label = _make_label(row, UITokens.FONT_SIZE_LG, UITokens.COLOR_WARNING)
			no_fit.text = tr("COMBAT_SUMMARY_LOOT_NO_FIT")


func _make_section(title_key: String, parent: Control = null) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", UITokens.SPACE_XS)
	(parent if parent != null else _content).add_child(section)
	var title: Label = _make_label(section, UITokens.FONT_SIZE_MD, UITokens.COLOR_ACCENT)
	title.text = tr(title_key)
	var line := HSeparator.new()
	var style := StyleBoxLine.new()
	style.color = UITokens.BORDER_PANEL
	line.add_theme_stylebox_override("separator", style)
	section.add_child(line)
	return section


func _make_names_row(section: VBoxContainer, caption_key: String, names: Array[String]) -> void:
	if names.is_empty():
		return
	_make_row(section, tr(caption_key),
		tr("COMBAT_SUMMARY_NAMES") % [names.size(), ", ".join(PackedStringArray(names))], UITokens.COLOR_TEXT)


func _make_row(section: VBoxContainer, caption: String, value: String, value_color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_LG)
	section.add_child(row)
	var left: Label = _make_label(row, UITokens.FONT_SIZE_LG, UITokens.COLOR_TEXT)
	left.text = caption
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var right: Label = _make_label(row, UITokens.FONT_SIZE_LG, value_color)
	right.text = value
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _make_label(parent: Node, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


# ============================================
# AJUSTE Y APARICIÓN
# ============================================

func _queue_fit() -> void:
	_fit.call_deferred()


## El panel crece con su contenido hasta llenar la ventana; a partir de ahí, desplazamiento.
func _fit() -> void:
	if not visible:
		return
	var chrome: float = _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var available: float = maxf(size.y - 2.0 * UITokens.SPACE_LG - chrome, SCROLL_HEIGHT_MIN)
	_scroll.custom_minimum_size.y = minf(_content.get_combined_minimum_size().y, available)


func _reveal(delay: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(maxf(delay, 0.01))
	_tween.tween_property(self, "modulate:a", 1.0, FADE_TIME)
	_tween.tween_callback(_enable_button)


func _enable_button() -> void:
	_input_enabled = true
	_button.disabled = false
	_collect_all_button.disabled = false
	_fill_loot(_data)
	_grab_default_focus()
	_queue_fit()


## «Recoger todo» solo si queda algo por recoger; el foco de teclado se queda entre los dos
## botones del pie (Tab y las flechas no salen del resumen).
func _update_footer() -> void:
	var pending: bool = _data != null and _data.has_pending_loot()
	_collect_all_button.visible = pending
	# Con «Recoger todo» a la vista, Intro es suyo: el rótulo de Continuar no lo promete.
	_button.text = tr("COMBAT_SUMMARY_CONTINUE_PLAIN" if pending else "COMBAT_SUMMARY_CONTINUE")
	var self_path := NodePath(".")
	var other: NodePath = _button.get_path_to(_collect_all_button) if pending else self_path
	var back: NodePath = _collect_all_button.get_path_to(_button) if pending else self_path
	for control: Control in [_button, _collect_all_button]:
		control.focus_neighbor_top = self_path
		control.focus_neighbor_bottom = self_path
	_button.focus_neighbor_left = other
	_button.focus_neighbor_right = other
	_button.focus_next = other
	_button.focus_previous = other
	_collect_all_button.focus_neighbor_left = back
	_collect_all_button.focus_neighbor_right = back
	_collect_all_button.focus_next = back
	_collect_all_button.focus_previous = back


## Con botín pendiente, Intro recoge todo; sin él, continúa.
func _grab_default_focus() -> void:
	if not _input_enabled:
		return
	if _collect_all_button.visible:
		_collect_all_button.grab_focus()
	else:
		_button.grab_focus()


func _on_collect_all_pressed() -> void:
	collect_all_pressed.emit()


func _on_button_pressed() -> void:
	_button.disabled = true
	_collect_all_button.disabled = true
	continue_pressed.emit()
