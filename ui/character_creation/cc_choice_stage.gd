class_name CCChoiceStage
extends HBoxContainer

## CCChoiceStage — pantalla de elecciones de la cultura (componente local, Spike 30c).
## Tres columnas: pasos · opciones del paso en curso · hoja de habilidades.
##
## Contrato MVVM: es parte de la View. No accede a sistemas core ni al ViewModel; pinta el
## Dictionary de CharacterCreationViewModel.get_choice_view() (que le pasa la pantalla) y
## devuelve las intenciones del jugador por señales.

signal step_requested(step_id: String)
signal option_pressed(step_id: String, option_id: String)
signal option_previewed(step_id: String, option_id: String)
signal weapon_pressed(choice_id: String, option_id: String)
signal technique_pressed(skill_id: String)
signal back_pressed
signal next_pressed

const PANEL_SCENE: PackedScene = preload("res://ui/design_system/components/ui_panel/ui_panel.tscn")
const BUTTON_SCENE: PackedScene = preload("res://ui/design_system/components/ui_button/ui_button.tscn")

var _left_panel: UIPanel = null
var _right_panel: UIPanel = null
var _steps_title: Label = null
var _steps_box: VBoxContainer = null
var _prompt: Label = null
var _note: Label = null
var _options_scroll: ScrollContainer = null
var _options_box: VBoxContainer = null
var _feedback: Label = null
var _btn_back: UIButton = null
var _btn_next: UIButton = null
var _sheet_title: Label = null
var _sheet_subtitle: Label = null
var _sheet_rows: VBoxContainer = null

var _step_id: String = ""
var _last_profession_key: String = ""
var _warned: Dictionary = {}
var _feedback_timer: SceneTreeTimer = null


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()


# ============================================================
# CONSTRUCCIÓN (una sola vez)
# ============================================================

func _build() -> void:
	_left_panel = _make_panel(UITokens.SPACE_MD)
	add_child(_left_panel)
	var left_box: VBoxContainer = VBoxContainer.new()
	left_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_left_panel.add_child(left_box)
	_steps_title = _make_label(UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	left_box.add_child(_steps_title)
	var steps_scroll: ScrollContainer = ScrollContainer.new()
	steps_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	steps_scroll.follow_focus = true
	steps_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_box.add_child(steps_scroll)
	_steps_box = VBoxContainer.new()
	_steps_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_steps_box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	steps_scroll.add_child(_steps_box)

	var center: VBoxContainer = VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", UITokens.SPACE_SM)
	add_child(center)
	var main_panel: UIPanel = _make_panel(UITokens.SPACE_MD)
	main_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(main_panel)
	_options_scroll = ScrollContainer.new()
	_options_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_options_scroll.follow_focus = true
	main_panel.add_child(_options_scroll)
	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_options_scroll.add_child(main_box)
	_prompt = _make_label(UITokens.FONT_SIZE_XL, UITokens.TEXT_PRIMARY)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_box.add_child(_prompt)
	_note = _make_label(UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main_box.add_child(_note)
	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	main_box.add_child(_options_box)

	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", UITokens.SPACE_MD)
	center.add_child(bar)
	_feedback = _make_label(UITokens.FONT_SIZE_MD, UITokens.COLOR_DANGER_SOFT)
	_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_feedback)
	_btn_back = BUTTON_SCENE.instantiate()
	_btn_back.variant = UIButton.Variant.SECONDARY
	_btn_back.pressed.connect(func() -> void: back_pressed.emit())
	bar.add_child(_btn_back)
	_btn_next = BUTTON_SCENE.instantiate()
	_btn_next.pressed.connect(func() -> void: next_pressed.emit())
	bar.add_child(_btn_next)

	_right_panel = _make_panel(UITokens.SPACE_MD)
	add_child(_right_panel)
	var right_box: VBoxContainer = VBoxContainer.new()
	right_box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	_right_panel.add_child(right_box)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", UITokens.SPACE_SM)
	right_box.add_child(head)
	_sheet_title = _make_label(UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	_sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_sheet_title)
	_sheet_subtitle = _make_label(UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	head.add_child(_sheet_subtitle)
	var sheet_scroll: ScrollContainer = ScrollContainer.new()
	sheet_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_box.add_child(sheet_scroll)
	_sheet_rows = VBoxContainer.new()
	_sheet_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_rows.add_theme_constant_override("separation", UITokens.SPACE_XS)
	sheet_scroll.add_child(_sheet_rows)


func _make_panel(padding: int) -> UIPanel:
	var panel: UIPanel = PANEL_SCENE.instantiate()
	panel.padding = padding
	return panel


func _make_label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


# ============================================================
# API PÚBLICA
# ============================================================

## Anchos de las columnas laterales y separación (la pantalla los interpola por resolución).
func apply_layout(left_width: float, right_width: float, gap: int) -> void:
	_left_panel.custom_minimum_size.x = left_width
	_right_panel.custom_minimum_size.x = right_width
	add_theme_constant_override("separation", gap)


func set_enabled(enabled: bool) -> void:
	_btn_back.disabled = not enabled
	_btn_next.disabled = not enabled
	for card: CCOptionCard in _all_cards():
		card.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
		card.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	for button: Node in _steps_box.get_children():
		(button as Button).disabled = not enabled


## Pinta todo el paso. `grab_focus` = true al entrar o cambiar de paso (regla 9: un control toma
## el foco); si no, se conserva el foco de la opción que lo tenía.
func render(view: Dictionary, grab_focus: bool) -> void:
	var focus_key: String = _focused_key()
	var scroll_before: int = _options_scroll.scroll_vertical if str(view.get("step_id", "")) == _step_id else 0
	_step_id = str(view.get("step_id", ""))
	_steps_title.text = tr("CC_STEPS_TITLE")
	_render_steps(view.get("steps", []))
	_render_prompt(view)
	_render_options(view)
	_btn_back.text = tr("CC_BTN_BACK")
	_btn_next.text = tr("CC_BTN_TO_SUMMARY" if bool(view.get("is_last", false)) else "CC_BTN_NEXT")
	var can_next: bool = bool(view.get("can_next", false))
	_btn_next.set_variant(UIButton.Variant.PRIMARY if can_next else UIButton.Variant.SECONDARY)
	render_sheet(view.get("sheet", []), view.get("preview", {}))
	if grab_focus:
		call_deferred("_focus_first")
	elif focus_key != "":
		call_deferred("_focus_key", focus_key)
	# Al elegir otra profesión, la lista sube hasta su tarjeta para que se vean sus armas.
	var picked_profession: String = ""
	if _step_id == "profession":
		for option: Dictionary in view.get("options", []):
			if bool(option.get("selected", false)):
				picked_profession = "profession:%s" % str(option.get("id", ""))
	var scroll_target: String = picked_profession if picked_profession != _last_profession_key else ""
	_last_profession_key = picked_profession
	call_deferred("_restore_scroll", scroll_before, scroll_target)


## Solo la hoja de habilidades (cambia con cada opción enfocada, sin rehacer las tarjetas).
func render_sheet(rows: Array, preview: Dictionary) -> void:
	_sheet_title.text = tr("CC_SHEET_TITLE")
	_sheet_subtitle.text = tr("CC_SHEET_PREVIEW" if not preview.is_empty() else "CC_SHEET_SUBTITLE")
	_clear(_sheet_rows)
	for row: Dictionary in rows:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", UITokens.SPACE_SM)
		_sheet_rows.add_child(line)
		var name_label: Label = _make_label(UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
		name_label.text = _text_for(str(row.get("name_key", "")), str(row.get("skill_id", "")))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(name_label)
		var delta: int = int(row.get("delta", 0))
		var delta_label: Label = _make_label(UITokens.FONT_SIZE_SM, UITokens.ACCENT_GREEN)
		delta_label.text = "+%d" % delta if delta > 0 else ""
		delta_label.custom_minimum_size.x = UITokens.FONT_SIZE_SM * 3
		delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(delta_label)
		var value_label: Label = _make_label(UITokens.FONT_SIZE_LG, UITokens.TEXT_GOLD if delta > 0 else UITokens.TEXT_PRIMARY)
		value_label.text = tr("CC_PERCENT") % int(row.get("value", 0))
		value_label.custom_minimum_size.x = UITokens.FONT_SIZE_LG * 3
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		line.add_child(value_label)


## Error temporal junto a los botones (sin await: patrón SceneTreeTimer).
func show_feedback(message: String, seconds: float = 3.0) -> void:
	_feedback.text = message
	if _feedback_timer != null and is_instance_valid(_feedback_timer):
		for connection: Dictionary in _feedback_timer.timeout.get_connections():
			_feedback_timer.timeout.disconnect(connection["callable"])
	_feedback_timer = get_tree().create_timer(seconds)
	_feedback_timer.timeout.connect(func() -> void: _feedback.text = "")


func clear_feedback() -> void:
	_feedback.text = ""


# ============================================================
# RENDERS INTERNOS
# ============================================================

func _render_steps(steps: Array) -> void:
	_clear(_steps_box)
	for step: Dictionary in steps:
		var button: UIButton = BUTTON_SCENE.instantiate()
		var current: bool = bool(step.get("current", false))
		button.variant = UIButton.Variant.SECONDARY if current else UIButton.Variant.GHOST
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var label: String = _text_for(str(step.get("name_key", "")), str(step.get("id", "")))
		var progress: String = str(step.get("progress", ""))
		if progress != "":
			label += " · %s" % progress
		var picked_key: String = str(step.get("picked_key", ""))
		if picked_key != "":
			label += "\n%s" % tr(picked_key)
		button.text = label
		button.disabled = not bool(step.get("enabled", false))
		var accent: Color = UITokens.COLOR_ACCENT if current else (
				UITokens.TEXT_PRIMARY if bool(step.get("done", false)) else UITokens.TEXT_MUTED)
		button.add_theme_color_override("font_color", accent)
		button.add_theme_color_override("font_disabled_color", UITokens.TEXT_MUTED)
		var step_id: String = str(step.get("id", ""))
		button.pressed.connect(func() -> void: step_requested.emit(step_id))
		_steps_box.add_child(button)


func _render_prompt(view: Dictionary) -> void:
	var step_id: String = _step_id
	var techniques: Dictionary = view.get("techniques", {})
	var key: String = "CC_PROMPT_%s" % step_id.to_upper()
	var text: String = tr(key)
	if text == key:
		text = _text_for(_name_key_of(view, step_id), step_id)
	if not techniques.is_empty():
		text = text % int(techniques.get("count", 0)) if "%d" in text else text
		_note.text = "%s  ·  %s" % [tr("CC_TECH_COUNT") % [int(techniques.get("chosen", 0)), int(techniques.get("count", 0))], tr("CC_TECH_NOTE")]
	elif step_id == "origin" or step_id == "profession":
		_note.text = tr("CC_NOTE_%s" % step_id.to_upper())
	else:
		_note.text = ""
	if bool(view.get("revisiting", false)):
		_note.text = (_note.text + "\n" if _note.text != "" else "") + tr("CC_NOTE_REVISIT")
	_prompt.text = text
	_note.visible = _note.text != ""


func _render_options(view: Dictionary) -> void:
	_clear(_options_box)
	var step_id: String = _step_id
	for option: Dictionary in view.get("options", []):
		var card: CCOptionCard = CCOptionCard.new()
		var option_id: String = str(option.get("id", ""))
		var chips: Array = []
		for chip: Dictionary in option.get("chips", []):
			var skill_name: String = _text_for(str(chip.get("name_key", "")), str(chip.get("skill_id", "")))
			var delta: int = int(chip.get("delta", 0))
			chips.append({"text": "%s +%d" % [skill_name, delta] if delta > 0 else skill_name, "positive": delta > 0})
		if int(option.get("more", 0)) > 0:
			chips.append({"text": tr("CC_CHOICE_MORE") % int(option["more"]), "positive": false})
		var extra: String = tr("CC_CHOICE_WEALTH") % int(option["wealth"]) if option.has("wealth") else ""
		card.setup("%s:%s" % [step_id, option_id], tr(str(option.get("name_key", ""))), chips, extra,
				bool(option.get("selected", false)))
		if option.has("desc_key"):
			card.set_detail(_origin_detail(option))
		card.pressed.connect(func() -> void: option_pressed.emit(step_id, option_id))
		card.previewed.connect(func() -> void: option_previewed.emit(step_id, option_id))
		_options_box.add_child(card)
		# Las armas de la profesión elegida van justo debajo de su tarjeta.
		if step_id == "profession" and bool(option.get("selected", false)):
			_options_box.add_child(_build_weapons_block(view))

	var techniques: Dictionary = view.get("techniques", {})
	for option: Dictionary in techniques.get("options", []):
		var card: CCOptionCard = CCOptionCard.new()
		var skill_id: String = str(option.get("id", ""))
		card.setup("technique:%s" % skill_id, _text_for(str(option.get("name_key", "")), skill_id), [],
				tr("CC_PERCENT") % int(option.get("value", 0)), bool(option.get("selected", false)))
		card.pressed.connect(func() -> void: technique_pressed.emit(skill_id))
		_options_box.add_child(card)


## Descripción del origen y los aprendizajes que abre.
func _origin_detail(option: Dictionary) -> String:
	var names: Array[String] = []
	for key: Variant in option.get("leads_to", []):
		names.append(tr(str(key)))
	var text: String = tr(str(option.get("desc_key", "")))
	if not names.is_empty():
		text += "\n" + tr("CC_ORIGIN_LEADS_TO") % " · ".join(names)
	return text


## «Elige un arma en cada grupo: Arma cuerpo a cuerpo, Arma arrojadiza».
func _pending_text(view: Dictionary) -> String:
	var names: Array[String] = []
	for key: Variant in view.get("weapons_pending", []):
		names.append(tr(str(key)))
	return tr("CC_WEAPONS_PENDING") % ", ".join(names)


## Armas de la profesión elegida, sangradas bajo su tarjeta: las fijas del oficio (solo
## informan) y los grupos entre los que hay que elegir, con un aviso de lo que falta.
func _build_weapons_block(view: Dictionary) -> MarginContainer:
	var choices: Array = view.get("weapon_choices", [])
	var fixed: Array = view.get("weapon_fixed", [])
	var pending: Array = view.get("weapons_pending", [])
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", UITokens.SPACE_XL)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", UITokens.SPACE_SM)
	margin.add_child(box)

	var notice: Label = _make_label(UITokens.FONT_SIZE_MD, UITokens.COLOR_ACCENT if not pending.is_empty() else UITokens.ACCENT_GREEN)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not pending.is_empty():
		notice.text = "▸ " + _pending_text(view)
	elif choices.is_empty():
		notice.text = tr("CC_WEAPONS_NONE") if fixed.is_empty() else ""
	else:
		notice.text = tr("CC_WEAPONS_DONE")
	notice.visible = notice.text != ""
	box.add_child(notice)

	if not fixed.is_empty():
		var fixed_title: Label = _make_label(UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
		fixed_title.text = tr("CC_WEAPONS_FIXED").to_upper()
		box.add_child(fixed_title)
		for weapon: Dictionary in fixed:
			var card: CCOptionCard = CCOptionCard.new()
			var skill_name: String = tr(str(weapon.get("name_key", "")))
			var item_key: String = str(weapon.get("item_name_key", ""))
			var title: String = tr("CC_WEAPON_FIXED_ITEM") % [tr(item_key), skill_name] if item_key != "" else skill_name
			card.setup("fixed:%s" % str(weapon.get("name_key", "")), title,
					[{"text": "+%d" % int(weapon.get("delta", 0)), "positive": true}], "", false)
			card.make_static()
			box.add_child(card)

	for choice: Dictionary in choices:
		var title: Label = _make_label(UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
		title.text = tr(str(choice.get("name_key", ""))).to_upper()
		box.add_child(title)
		var choice_id: String = str(choice.get("id", ""))
		for option: Dictionary in choice.get("options", []):
			var card: CCOptionCard = CCOptionCard.new()
			var option_id: String = str(option.get("id", ""))
			card.setup("weapon:%s:%s" % [choice_id, option_id], _text_for(str(option.get("name_key", "")), option_id),
					[{"text": "+%d" % int(option.get("delta", 0)), "positive": true}], "", bool(option.get("selected", false)))
			card.pressed.connect(func() -> void: weapon_pressed.emit(choice_id, option_id))
			box.add_child(card)
	return margin


# ============================================================
# FOCO
# ============================================================

func _has_weapons_block() -> bool:
	for card: CCOptionCard in _all_cards():
		if card.option_key.begins_with("weapon:") or card.option_key.begins_with("fixed:"):
			return true
	return false


func _all_cards() -> Array[CCOptionCard]:
	var cards: Array[CCOptionCard] = []
	_collect_cards(_options_box, cards)
	return cards


func _collect_cards(node: Node, cards: Array[CCOptionCard]) -> void:
	for child in node.get_children():
		if child is CCOptionCard:
			cards.append(child)
		else:
			_collect_cards(child, cards)


## La lista se rehace entera al elegir; el desplazamiento se conserva (dos fotogramas: el
## ScrollContainer recalcula su alto tras el cambio de contenido).
func _restore_scroll(value: int, target_key: String = "") -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_options_scroll):
		return
	_options_scroll.scroll_vertical = value
	if target_key == "":
		return
	for card: CCOptionCard in _all_cards():
		if card.option_key == target_key:
			_options_scroll.scroll_vertical = int(card.position.y)
			return


func _focused_key() -> String:
	for card: CCOptionCard in _all_cards():
		if card.has_focus():
			return card.option_key
	return ""


func _focus_key(key: String) -> void:
	for card: CCOptionCard in _all_cards():
		if card.option_key == key and card.is_visible_in_tree():
			card.grab_focus()
			return


## Regla 9 de la guía de pantallas: al entrar en un paso, el foco va a la opción elegida
## (o a la primera) y, si no hay opciones, a «Siguiente».
func _focus_first() -> void:
	var cards: Array[CCOptionCard] = _all_cards()
	for card: CCOptionCard in cards:
		if card.is_selected and card.is_visible_in_tree():
			card.grab_focus()
			return
	if not cards.is_empty() and cards[0].is_visible_in_tree():
		cards[0].grab_focus()
	elif _btn_next.is_visible_in_tree():
		_btn_next.grab_focus()


# ============================================================
# AYUDANTES
# ============================================================

func _name_key_of(view: Dictionary, step_id: String) -> String:
	for step: Dictionary in view.get("steps", []):
		if str(step.get("id", "")) == step_id:
			return str(step.get("name_key", ""))
	return ""


## tr(clave); si falta o no está en el CSV: el id y un aviso (una vez).
func _text_for(key: String, fallback_id: String) -> String:
	if key != "":
		var text: String = tr(key)
		if text != key:
			return text
	if not _warned.has(fallback_id):
		_warned[fallback_id] = true
		push_warning("[CCChoiceStage] Sin nombre traducido para %s (clave: '%s')" % [fallback_id, key])
	return fallback_id


func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
