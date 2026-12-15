extends CanvasLayer

## CharacterCreationScreen — View del flujo de creación de personaje.
## Contrato MVVM (ver athelia_ui_architecture.md):
##   - No accede a sistemas core directamente (ni a Skills, Characters, AttributeResolver…):
##     todo dato de atributos, derivados y skills sale de CharacterCreationViewModel.
##   - Traduce input del jugador en llamadas a _vm.request_X().
##   - _on_vm_changed(reason) es el único punto de entrada de renderizado.
##
## Spike 26b: etapa 1 (tirada y asignación) con el layout L1 de tres columnas.
## Spike 26c: etapa 2 (nombre, panel centrado) y resumen en tres columnas (nombre y
## atributos · habilidades, equipo y oro · derivados base), todo desde get_summary_data().
## Spike 30c: entre el nombre y el resumen, la etapa de elecciones de la cultura (origen, etapas
## de la vida, profesión y armas, técnicas) con CCChoiceStage: pasos · opciones · hoja de
## habilidades. Etapas de la cabecera: 1 Atributos · 2 Nombre · 3 Historia · 4 Resumen.
## Estado propio de la View (solo interacción): dado seleccionado, orden de los dados
## de la tirada en curso y atributo en foco de la columna derecha.

# ============================================
# CONSTANTES
# ============================================

const ATTRIBUTE_LABEL_KEYS: Dictionary = {
	"strength": "CC_ATTR_STRENGTH",
	"dexterity": "CC_ATTR_DEXTERITY",
	"constitution": "CC_ATTR_CONSTITUTION",
	"intelligence": "CC_ATTR_INTELLIGENCE",
	"wisdom": "CC_ATTR_WISDOM",
	"charisma": "CC_ATTR_CHARISMA",
}

## Orden de las tarjetas (3×2): fila física (FUE DES CAR) y fila resiliente (CON INT SAB).
const CARD_ORDER: Array[String] = [
	"strength", "dexterity", "charisma", "constitution", "intelligence", "wisdom",
]

const GROUP_PHYSICAL: String = "physical"
const GROUP_RESILIENT: String = "resilient"
const DICE_PER_GROUP: int = 3
const DEFAULT_INFO_ATTRIBUTE: String = "strength"

## Segundos que un error temporal sustituye a la pista.
const HINT_ERROR_DURATION: float = 3.0

# Layout: referencia de diseño 1680×1050, mínimo 1152×648 (spec §7). Cada par es
# (valor a 1152×648, valor a 1680×1050); entre ambos se interpola, sin estiramiento.
const MIN_SCREEN: Vector2 = Vector2(1152.0, 648.0)
const REF_SCREEN: Vector2 = Vector2(1680.0, 1050.0)
const LEFT_WIDTH: Vector2 = Vector2(230.0, 400.0)
const RIGHT_WIDTH: Vector2 = Vector2(300.0, 440.0)
const COLUMN_GAP: Vector2 = Vector2(12.0, 24.0)
const SCREEN_MARGIN: Vector2 = Vector2(16.0, 24.0)
const DIE_SIDE: Vector2 = Vector2(52.0, 76.0)
const CARD_MIN_HEIGHT: Vector2 = Vector2(64.0, 118.0)
## Por debajo de este factor de escala (0 = mínimo, 1 = referencia) la pantalla es «compacta»:
## tarjetas sin descripción, textos de instrucciones reducidos, sin «Repetir» en la barra.
const COMPACT_BELOW: float = 0.5
## Etapa 2: ancho del panel de nombre = fracción de la pantalla con tope.
const NAME_PANEL_FRACTION: float = 0.4
const NAME_PANEL_MIN_WIDTH: float = 420.0
const NAME_PANEL_MAX_WIDTH: float = 640.0
const MODAL_MIN_WIDTH: float = 380.0
const MODAL_MAX_WIDTH: float = 460.0

# ============================================
# @onready — nodos del .tscn
# ============================================

@onready var backdrop: ColorRect = %Backdrop
@onready var screen_margin: MarginContainer = %ScreenMargin
@onready var layout_box: VBoxContainer = %Layout
@onready var btn_back_to_menu: Button = %BtnBackToMenu
@onready var title_label: Label = %TitleLabel
@onready var stage1_label: Label = %Stage1Label
@onready var stage2_label: Label = %Stage2Label
@onready var stage3_label: Label = %Stage3Label
@onready var stage_sep1: Label = %StageSep1
@onready var stage_sep2: Label = %StageSep2

@onready var stage1_body: HBoxContainer = %Stage1Body
@onready var left_panel: PanelContainer = %LeftPanel
@onready var left_title: Label = %LeftTitle
@onready var step1_title: Label = %Step1Title
@onready var step1_text: Label = %Step1Text
@onready var step1_glyphs: VBoxContainer = %Step1Glyphs
@onready var step2_title: Label = %Step2Title
@onready var step2_text: Label = %Step2Text
@onready var step3_title: Label = %Step3Title
@onready var step3_text: Label = %Step3Text
@onready var btn_reroll_left: Button = %BtnRerollLeft

@onready var center_column: VBoxContainer = %CenterColumn
@onready var roll_number_label: Label = %RollNumberLabel
@onready var legend_box: HBoxContainer = %LegendBox
@onready var group_panels: Dictionary = {
	GROUP_PHYSICAL: %PhysicalPanel, GROUP_RESILIENT: %ResilientPanel,
}
@onready var group_titles: Dictionary = {
	GROUP_PHYSICAL: %PhysicalTitle, GROUP_RESILIENT: %ResilientTitle,
}
@onready var group_names: Dictionary = {
	GROUP_PHYSICAL: %PhysicalNames, GROUP_RESILIENT: %ResilientNames,
}
@onready var dice_boxes: Dictionary = {
	GROUP_PHYSICAL: %PhysicalDiceBox, GROUP_RESILIENT: %ResilientDiceBox,
}
@onready var hint_label: Label = %HintLabel
@onready var cards_grid: GridContainer = %CardsGrid
@onready var progress_label: Label = %ProgressLabel
@onready var pending_label: Label = %PendingLabel
@onready var btn_reroll_bottom: Button = %BtnRerollBottom
@onready var btn_continue_assign: Button = %BtnContinueAssign

@onready var right_column: VBoxContainer = %RightColumn
@onready var info_badge: Label = %InfoBadge
@onready var info_name: Label = %InfoName
@onready var info_desc: Label = %InfoDesc
@onready var involved_header: Label = %InvolvedHeader
@onready var involved_tags: HFlowContainer = %InvolvedTags
@onready var accelerates_header: Label = %AcceleratesHeader
@onready var accelerates_tags: HFlowContainer = %AcceleratesTags
@onready var no_effect_label: Label = %NoEffectLabel
@onready var derived_title: Label = %DerivedTitle
@onready var derived_subtitle: Label = %DerivedSubtitle
@onready var derived_rows: VBoxContainer = %DerivedRows

@onready var stage2_body: CenterContainer = %Stage2Body
@onready var name_panel: PanelContainer = %NamePanel
@onready var name_intro_label: Label = %NameIntroLabel
@onready var name_quote_label: Label = %NameQuoteLabel
@onready var name_title_label: Label = %NameTitleLabel
@onready var name_hint_label: Label = %NameHintLabel
@onready var name_line_edit: LineEdit = %NameLineEdit
@onready var stage_feedback_label: Label = %StageFeedbackLabel
@onready var btn_back_to_assign: Button = %BtnBackToAssign
@onready var btn_continue_name: Button = %BtnContinueName

@onready var stage_box: HBoxContainer = stage1_label.get_parent()
@onready var stage3_body: VBoxContainer = %Stage3Body
@onready var stage3_columns: HBoxContainer = %Stage3Columns
@onready var summary_title_label: Label = %SummaryTitleLabel
@onready var summary_name_label: Label = %SummaryNameLabel
@onready var summary_attr_title: Label = %SummaryAttrTitle
@onready var summary_attr_rows: VBoxContainer = %SummaryAttrRows
@onready var summary_skills_title: Label = %SummarySkillsTitle
@onready var summary_skill_tags: HFlowContainer = %SummarySkillTags
@onready var summary_gear_title: Label = %SummaryGearTitle
@onready var summary_gear_rows: VBoxContainer = %SummaryGearRows
@onready var summary_gold_title: Label = %SummaryGoldTitle
@onready var summary_gold_value: Label = %SummaryGoldValue
@onready var summary_derived_title: Label = %SummaryDerivedTitle
@onready var summary_derived_subtitle: Label = %SummaryDerivedSubtitle
@onready var summary_derived_rows: VBoxContainer = %SummaryDerivedRows
@onready var btn_back_to_naming: Button = %BtnBackToNaming
@onready var btn_confirm: Button = %BtnConfirm

@onready var reroll_modal: Control = %RerollModal
@onready var modal_veil: ColorRect = %ModalVeil
@onready var modal_panel: PanelContainer = %ModalPanel
@onready var modal_title: Label = %ModalTitle
@onready var modal_text: Label = %ModalText
@onready var btn_modal_cancel: Button = %BtnModalCancel
@onready var btn_modal_confirm: Button = %BtnModalConfirm

# ============================================
# Estado interno de la View (puramente de interacción, no de negocio)
# ============================================

var _vm: CharacterCreationViewModel = null

## Etapa de elecciones (Spike 30c), creada en código entre el nombre y el resumen.
var _choice_stage: CCChoiceStage = null
var _history_label: Label = null
var _history_separator: Label = null
var _summary_history_title: Label = null
var _summary_history_rows: VBoxContainer = null
var _summary_values_title: Label = null
var _summary_value_rows: VBoxContainer = null

## Componentes locales, creados una sola vez en _ready() y actualizados por setters.
var _dice_nodes: Dictionary = {}    # grupo → Array de CCDie
var _cards: Dictionary = {}         # attribute_id → CCAttributeCard
var _stage_labels: Array[Label] = []
var _stage_separators: Array[Label] = []
var _legend_swatches: Array[ColorRect] = []
var _legend_labels: Array[Label] = []
var _glyph_labels: Array[Label] = []

## Valores de cada dado en el orden de la tirada en curso (se fija en "rolled"/"rerolled").
## El ViewModel solo guarda los que siguen sin asignar; la View conserva el orden visual.
var _dice_values: Dictionary = {GROUP_PHYSICAL: [], GROUP_RESILIENT: []}

## Dado seleccionado antes de asignarlo. Grupo vacío = ninguno.
var _selected_group: String = ""
var _selected_index: int = -1

## Atributo cuya información se ve en la columna derecha.
var _info_attribute: String = DEFAULT_INFO_ATTRIBUTE

## Texto de error temporal sobre las tarjetas (vacío = pista normal).
var _hint_error: String = ""
var _feedback_timer: SceneTreeTimer = null

var _compact: bool = false
var _modal_return_focus: Control = null
var _warned_names: Dictionary = {}


# ============================================
# CICLO DE VIDA
# ============================================

func _ready() -> void:
	visible = false

	_vm = CharacterCreationViewModel.new()
	_vm.name = "ViewModel"
	add_child(_vm)
	_vm.changed.connect(_on_vm_changed)

	_build_choice_stage()
	_build_summary_extras()
	_stage_labels.assign([stage1_label, stage2_label, _history_label, stage3_label])
	_stage_separators.assign([stage_sep1, stage_sep2, _history_separator])

	_build_stage1_controls()
	_apply_static_style()
	_apply_texts()
	_connect_buttons()

	get_viewport().size_changed.connect(_apply_layout)
	_apply_layout()


## Contrato público (SceneOrchestrator llama a open() sin argumentos).
## Spike 26 (D8): la tirada inicial la pide la View justo después de open().
func open() -> void:
	visible = true
	_vm.open()
	_vm.request_roll_attributes()


func _notification(what: int) -> void:
	# Cambio de idioma en caliente: se retraducen los textos estáticos y los dinámicos.
	if what == NOTIFICATION_TRANSLATION_CHANGED and _vm != null:
		_apply_texts()
		if stage1_body.visible:
			_render_stage1()
		elif _choice_stage.visible:
			_render_choosing(false)
		elif stage3_body.visible:
			_render_summary()


func _input(event: InputEvent) -> void:
	if not reroll_modal.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_close_reroll_modal()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		# El foco no sale del modal: Tab alterna entre sus dos botones.
		var next_button: Button = btn_modal_confirm if btn_modal_cancel.has_focus() else btn_modal_cancel
		next_button.grab_focus()
		get_viewport().set_input_as_handled()


# ============================================
# CONSTRUCCIÓN (una sola vez)
# ============================================

func _build_stage1_controls() -> void:
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		var box: HBoxContainer = dice_boxes[group]
		var nodes: Array[CCDie] = []
		for i in range(DICE_PER_GROUP):
			var die: CCDie = CCDie.new()
			die.group_color = _group_color(group)
			box.add_child(die)
			die.pressed.connect(_on_die_pressed.bind(group, i))
			nodes.append(die)
		_dice_nodes[group] = nodes

	for attr_id: String in CARD_ORDER:
		var card: CCAttributeCard = CCAttributeCard.new()
		cards_grid.add_child(card)
		card.pressed.connect(_on_card_pressed.bind(attr_id))
		card.info_requested.connect(_on_info_requested)
		_cards[attr_id] = card

	for i in range(3):
		var swatch: ColorRect = ColorRect.new()
		swatch.custom_minimum_size = Vector2(UITokens.SPACE_MD, UITokens.SPACE_MD)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		legend_box.add_child(swatch)
		_legend_swatches.append(swatch)
		var legend_label: Label = Label.new()
		legend_label.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
		legend_label.add_theme_color_override("font_color", UITokens.TEXT_MUTED)
		legend_box.add_child(legend_label)
		_legend_labels.append(legend_label)
	legend_box.add_theme_constant_override("separation", UITokens.SPACE_SM)

	_build_instruction_glyphs()


## Pictogramas provisionales de la sección «1 Tira»: dos filas de dados con su correspondencia.
func _build_instruction_glyphs() -> void:
	var rows: Array = [
		{"pips": [3, 4, 1], "color": _group_color(GROUP_PHYSICAL)},
		{"pips": [2, 3], "color": _group_color(GROUP_RESILIENT)},
	]
	for row_data: Dictionary in rows:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", UITokens.SPACE_XS)
		step1_glyphs.add_child(row)
		var pips: Array = row_data["pips"]
		for pip_count: int in pips:
			var glyph: CCPipGlyph = CCPipGlyph.new()
			glyph.setup(pip_count, row_data["color"])
			row.add_child(glyph)
		var label: Label = Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_SM)
		label.add_theme_color_override("font_color", UITokens.TEXT_PRIMARY)
		row.add_child(label)
		_glyph_labels.append(label)


## Etapa de elecciones y etiqueta «3 · Historia» de la cabecera (Spike 30c).
func _build_choice_stage() -> void:
	_choice_stage = CCChoiceStage.new()
	_choice_stage.visible = false
	layout_box.add_child(_choice_stage)
	layout_box.move_child(_choice_stage, stage3_body.get_index())
	_choice_stage.step_requested.connect(func(step_id: String) -> void: _vm.request_select_step(step_id))
	_choice_stage.option_pressed.connect(_on_choice_option_pressed)
	_choice_stage.option_previewed.connect(func(step_id: String, option_id: String) -> void:
			_vm.request_preview_option(step_id, option_id))
	_choice_stage.weapon_pressed.connect(func(choice_id: String, option_id: String) -> void:
			_vm.request_select_weapon_choice(choice_id, option_id))
	_choice_stage.technique_pressed.connect(func(skill_id: String) -> void: _vm.request_toggle_technique(skill_id))
	_choice_stage.back_pressed.connect(func() -> void: _vm.request_previous_step())
	_choice_stage.next_pressed.connect(func() -> void: _vm.request_next_step())

	_history_label = Label.new()
	_history_separator = Label.new()
	stage_box.add_child(_history_label)
	stage_box.add_child(_history_separator)
	# Orden de la cabecera: 1 · sep · 2 · sep · 3 (historia) · sep · 4 (resumen).
	stage_box.move_child(_history_label, stage3_label.get_index())
	stage_box.move_child(_history_separator, stage3_label.get_index())


## Historia y valores reales de las habilidades en la columna de equipo del resumen (Spike 30c).
func _build_summary_extras() -> void:
	var kit_box: VBoxContainer = summary_skills_title.get_parent()
	_summary_history_title = Label.new()
	_summary_history_rows = VBoxContainer.new()
	_summary_values_title = Label.new()
	_summary_value_rows = VBoxContainer.new()
	kit_box.add_child(_summary_history_title)
	kit_box.add_child(_summary_history_rows)
	kit_box.add_child(_summary_values_title)
	kit_box.add_child(_summary_value_rows)
	kit_box.move_child(_summary_history_title, 0)
	kit_box.move_child(_summary_history_rows, 1)
	kit_box.move_child(_summary_values_title, summary_skill_tags.get_index() + 1)
	kit_box.move_child(_summary_value_rows, summary_skill_tags.get_index() + 2)


func _connect_buttons() -> void:
	btn_back_to_menu.pressed.connect(func() -> void: _vm.request_back_to_menu())
	btn_continue_assign.pressed.connect(func() -> void: _vm.request_continue_to_naming())
	btn_reroll_left.pressed.connect(_on_reroll_pressed.bind(btn_reroll_left))
	btn_reroll_bottom.pressed.connect(_on_reroll_pressed.bind(btn_reroll_bottom))
	btn_modal_cancel.pressed.connect(_close_reroll_modal)
	btn_modal_confirm.pressed.connect(_on_reroll_confirmed)

	btn_back_to_assign.pressed.connect(func() -> void: _vm.request_back_to_assigning())
	btn_continue_name.pressed.connect(func() -> void: _vm.request_continue_to_choices())
	name_line_edit.text_changed.connect(func(new_text: String) -> void: _vm.set_character_name(new_text))
	btn_back_to_naming.pressed.connect(func() -> void: _vm.request_back_to_choosing())
	btn_confirm.pressed.connect(func() -> void: _vm.request_confirm_character())


# ============================================
# ESTILO Y TEXTOS ESTÁTICOS
# ============================================

func _apply_static_style() -> void:
	backdrop.color = UITokens.BG_BASE
	modal_veil.color = UITokens.COLOR_MODAL_VEIL

	_style_label(title_label, UITokens.FONT_SIZE_TITLE, UITokens.TEXT_PRIMARY)
	for label: Label in _stage_labels:
		_style_label(label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	for label: Label in _stage_separators:
		_style_label(label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
		label.text = "—"

	_style_label(left_title, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	for label: Label in [step1_title, step2_title, step3_title]:
		_style_label(label, UITokens.FONT_SIZE_MD, UITokens.COLOR_ACCENT)
	for label: Label in [step1_text, step2_text, step3_text]:
		_style_label(label, UITokens.FONT_SIZE_SM, UITokens.TEXT_SECONDARY)
	step1_glyphs.add_theme_constant_override("separation", UITokens.SPACE_SM)

	_style_label(roll_number_label, UITokens.FONT_SIZE_XL, UITokens.TEXT_PRIMARY)
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		var accent: Color = _group_color(group)
		_style_label(group_titles[group], UITokens.FONT_SIZE_LG, accent)
		_style_label(group_names[group], UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
		# El borde de acento del grupo (spec §7): se sustituye el estilo de UIPanel tras su _ready().
		var panel: PanelContainer = group_panels[group]
		panel.add_theme_stylebox_override("panel", UITokens.make_stylebox(
			UITokens.BG_PANEL, accent, UITokens.BORDER_WIDTH_FOCUS, UITokens.BORDER_RADIUS_MD, UITokens.SPACE_SM))
		(dice_boxes[group] as HBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_SM)

	_style_label(hint_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_SECONDARY)
	hint_label.custom_minimum_size.y = UITokens.FONT_SIZE_MD + UITokens.SPACE_SM
	_style_label(progress_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	_style_label(pending_label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	cards_grid.add_theme_constant_override("h_separation", UITokens.SPACE_SM)
	cards_grid.add_theme_constant_override("v_separation", UITokens.SPACE_SM)

	_style_label(info_badge, UITokens.FONT_SIZE_LG, UITokens.COLOR_ACCENT)
	_style_label(info_name, UITokens.FONT_SIZE_XL, UITokens.TEXT_PRIMARY)
	_style_label(info_desc, UITokens.FONT_SIZE_MD, UITokens.TEXT_SECONDARY)
	for label: Label in [involved_header, accelerates_header]:
		_style_label(label, UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
	_style_label(no_effect_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	(info_badge.get_parent() as HBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_SM)
	(info_desc.get_parent() as VBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_SM)
	involved_tags.add_theme_constant_override("h_separation", UITokens.SPACE_XS)
	involved_tags.add_theme_constant_override("v_separation", UITokens.SPACE_XS)
	accelerates_tags.add_theme_constant_override("h_separation", UITokens.SPACE_XS)
	accelerates_tags.add_theme_constant_override("v_separation", UITokens.SPACE_XS)
	_style_label(derived_title, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	_style_label(derived_subtitle, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	derived_rows.add_theme_constant_override("separation", UITokens.SPACE_XS)
	right_column.add_theme_constant_override("separation", UITokens.SPACE_MD)

	_style_label(stage_feedback_label, UITokens.FONT_SIZE_MD, UITokens.COLOR_DANGER_SOFT)
	# Altura reservada: el error aparece y desaparece sin mover los botones.
	stage_feedback_label.custom_minimum_size.y = UITokens.FONT_SIZE_MD * 2 + UITokens.SPACE_SM
	_apply_stage23_style()
	_style_label(modal_title, UITokens.FONT_SIZE_XL, UITokens.TEXT_PRIMARY)
	_style_label(modal_text, UITokens.FONT_SIZE_MD, UITokens.TEXT_SECONDARY)
	(modal_title.get_parent() as VBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)
	(btn_modal_cancel.get_parent() as HBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)

	var legend_colors: Array[Color] = [UITokens.BORDER_ACCENT, UITokens.COLOR_PRIMARY, UITokens.BORDER_DEFAULT]
	for i in range(_legend_swatches.size()):
		_legend_swatches[i].color = legend_colors[i]


## Estilo de las etapas 2 y 3 (mismos tokens y componentes que la etapa 1).
func _apply_stage23_style() -> void:
	_style_label(name_title_label, UITokens.FONT_SIZE_TITLE, UITokens.COLOR_ACCENT)
	_style_label(name_intro_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	_style_label(name_hint_label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	_style_label(name_quote_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	name_line_edit.add_theme_font_size_override("font_size", UITokens.FONT_SIZE_XL)
	(name_title_label.get_parent() as VBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)
	(btn_continue_name.get_parent() as HBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)

	_style_label(_history_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	_style_label(_history_separator, UITokens.FONT_SIZE_MD, UITokens.TEXT_MUTED)
	_history_separator.text = "—"
	for label: Label in [_summary_history_title, _summary_values_title]:
		_style_label(label, UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
	for box: VBoxContainer in [_summary_history_rows, _summary_value_rows]:
		box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	(_summary_history_title.get_parent() as VBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)
	_style_label(summary_title_label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	# Sin autowrap ni recorte con puntos suspensivos: la combinación dejaba el nombre invisible.
	summary_name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	summary_name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_style_label(summary_name_label, UITokens.FONT_SIZE_TITLE, UITokens.COLOR_ACCENT)
	for label: Label in [summary_attr_title, summary_skills_title, summary_gear_title]:
		_style_label(label, UITokens.FONT_SIZE_SM, UITokens.COLOR_ACCENT)
	_style_label(summary_gold_title, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	_style_label(summary_gold_value, UITokens.FONT_SIZE_LG, UITokens.COLOR_ACCENT)
	_style_label(summary_derived_title, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	_style_label(summary_derived_subtitle, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	for box: Container in [summary_attr_rows, summary_gear_rows, summary_derived_rows]:
		box.add_theme_constant_override("separation", UITokens.SPACE_XS)
	summary_skill_tags.add_theme_constant_override("h_separation", UITokens.SPACE_XS)
	summary_skill_tags.add_theme_constant_override("v_separation", UITokens.SPACE_XS)
	for panel_box: Node in [summary_attr_title.get_parent(), summary_skills_title.get_parent(), summary_derived_rows.get_parent()]:
		(panel_box as VBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)
	(btn_confirm.get_parent() as HBoxContainer).add_theme_constant_override("separation", UITokens.SPACE_MD)


## Textos que no dependen del estado del ViewModel. Se repite al cambiar el idioma.
func _apply_texts() -> void:
	btn_back_to_menu.text = tr("CC_BTN_BACK_TO_MENU")
	title_label.text = tr("CC_TITLE")
	_stage_labels[0].text = tr("CC_STAGE_1")
	_stage_labels[1].text = tr("CC_STAGE_2")
	_stage_labels[2].text = tr("CC_STAGE_HISTORY")
	_stage_labels[3].text = tr("CC_STAGE_3")

	left_title.text = tr("CC_INSTR_TITLE")
	step1_title.text = tr("CC_STEP1_TITLE")
	step2_title.text = tr("CC_STEP2_TITLE")
	step3_title.text = tr("CC_STEP3_TITLE")
	_apply_compact_texts()

	_glyph_labels[0].text = "%s · %s" % [tr("CC_GROUP_PHYSICAL"), _group_names_text(GROUP_PHYSICAL, " · ")]
	_glyph_labels[1].text = "%s · %s" % [tr("CC_GROUP_RESILIENT"), _group_names_text(GROUP_RESILIENT, " · ")]

	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		(group_titles[group] as Label).text = tr("CC_GROUP_PHYSICAL" if group == GROUP_PHYSICAL else "CC_GROUP_RESILIENT")
		(group_names[group] as Label).text = _group_names_text(group, " · ")

	_legend_labels[0].text = tr("CC_LEGEND_AVAILABLE")
	_legend_labels[1].text = tr("CC_LEGEND_SELECTED")
	_legend_labels[2].text = tr("CC_LEGEND_ASSIGNED")

	for attr_id: String in CARD_ORDER:
		var card: CCAttributeCard = _cards[attr_id]
		var suffix: String = attr_id.to_upper()
		card.setup(attr_id, tr("CC_ATTR_%s" % suffix), tr("CC_ATTR_%s_SHORT" % suffix),
			tr("CC_ATTR_%s_DESC" % suffix), _group_color(_group_of(attr_id)))

	btn_reroll_bottom.text = tr("CC_BTN_REROLL")
	btn_continue_assign.text = tr("CC_BTN_CONTINUE")

	involved_header.text = tr("CC_INFO_INVOLVED").to_upper()
	accelerates_header.text = tr("CC_INFO_ACCELERATES").to_upper()
	no_effect_label.text = tr("CC_INFO_NO_EFFECT")
	derived_title.text = tr("CC_DERIVED_TITLE")
	derived_subtitle.text = tr("CC_DERIVED_SUBTITLE")

	modal_title.text = tr("CC_REROLL_MODAL_TITLE")
	modal_text.text = tr("CC_REROLL_MODAL_TEXT")
	btn_modal_cancel.text = tr("CC_REROLL_MODAL_CANCEL")
	btn_modal_confirm.text = tr("CC_REROLL_MODAL_CONFIRM")

	name_title_label.text = tr("CC_NAME_TITLE")
	name_intro_label.text = tr("CC_NAME_INTRO")
	name_hint_label.text = tr("CC_NAME_HINT")
	name_quote_label.text = tr("CC_NAME_QUOTE")
	name_line_edit.placeholder_text = tr("CC_NAME_PLACEHOLDER")
	btn_back_to_assign.text = tr("CC_BTN_BACK_TO_ASSIGN")
	btn_continue_name.text = tr("CC_BTN_CONTINUE")

	summary_title_label.text = tr("CC_SUMMARY_TITLE")
	summary_attr_title.text = tr("CC_SUMMARY_ATTRIBUTES_TITLE").to_upper()
	summary_skills_title.text = tr("CC_SUMMARY_SKILLS_TITLE").to_upper()
	summary_gear_title.text = tr("CC_SUMMARY_EQUIPMENT_TITLE").to_upper()
	summary_gold_title.text = tr("CC_SUMMARY_GOLD")
	_summary_history_title.text = tr("CC_SUMMARY_HISTORY_TITLE").to_upper()
	_summary_values_title.text = tr("CC_SUMMARY_SKILL_VALUES_TITLE").to_upper()
	summary_derived_title.text = tr("CC_DERIVED_TITLE")
	summary_derived_subtitle.text = tr("CC_DERIVED_SUBTITLE")
	btn_back_to_naming.text = tr("CC_BTN_BACK")
	btn_confirm.text = tr("CC_BTN_CONFIRM")


## Instrucciones: texto completo a 1680×1050 y compactado a 1152×648.
func _apply_compact_texts() -> void:
	if _compact:
		step1_text.text = "%s: %s\n%s: %s" % [
			tr("CC_GROUP_PHYSICAL"), _group_names_text(GROUP_PHYSICAL, ", "),
			tr("CC_GROUP_RESILIENT"), _group_names_text(GROUP_RESILIENT, ", ")]
		step2_text.text = tr("CC_STEP2_COMPACT")
		step3_text.text = tr("CC_STEP3_COMPACT")
	else:
		step1_text.text = tr("CC_STEP1_TEXT")
		step2_text.text = "\n".join([tr("CC_STEP2_LINE1"), tr("CC_STEP2_LINE2"), tr("CC_STEP2_LINE3")])
		step3_text.text = tr("CC_STEP3_TEXT")


# ============================================
# LAYOUT — anclas, contenedores y fracciones (sin offsets fijos)
# ============================================

## Interpola cada medida entre el mínimo (1152×648) y la referencia (1680×1050).
## El escalado usa la menor de las dos proporciones, para que una ventana ancha pero
## baja también quede compacta.
func _apply_layout() -> void:
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var scale_x: float = clampf((screen.x - MIN_SCREEN.x) / (REF_SCREEN.x - MIN_SCREEN.x), 0.0, 1.0)
	var scale_y: float = clampf((screen.y - MIN_SCREEN.y) / (REF_SCREEN.y - MIN_SCREEN.y), 0.0, 1.0)
	var factor: float = minf(scale_x, scale_y)
	var compact_now: bool = factor < COMPACT_BELOW

	var margin: int = roundi(lerpf(SCREEN_MARGIN.x, SCREEN_MARGIN.y, factor))
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		screen_margin.add_theme_constant_override(side, margin)

	var gap: int = roundi(lerpf(COLUMN_GAP.x, COLUMN_GAP.y, factor))
	layout_box.add_theme_constant_override("separation", gap)
	stage1_body.add_theme_constant_override("separation", gap)
	var inner_gap: int = UITokens.SPACE_MD if not compact_now else UITokens.SPACE_SM
	center_column.add_theme_constant_override("separation", inner_gap)

	left_panel.custom_minimum_size.x = roundf(lerpf(LEFT_WIDTH.x, LEFT_WIDTH.y, factor))
	right_column.custom_minimum_size.x = roundf(lerpf(RIGHT_WIDTH.x, RIGHT_WIDTH.y, factor))

	var die_side: int = roundi(lerpf(DIE_SIDE.x, DIE_SIDE.y, factor))
	var die_font: int = UITokens.FONT_SIZE_TITLE if compact_now else UITokens.FONT_SIZE_HEADLINE
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		for die: CCDie in _dice_nodes[group]:
			die.set_die_size(die_side, die_font)

	var card_height: int = roundi(lerpf(CARD_MIN_HEIGHT.x, CARD_MIN_HEIGHT.y, factor))
	for attr_id: String in CARD_ORDER:
		(_cards[attr_id] as CCAttributeCard).set_card_layout(card_height, not compact_now)

	_choice_stage.apply_layout(roundf(lerpf(LEFT_WIDTH.x, LEFT_WIDTH.y, factor)),
			roundf(lerpf(RIGHT_WIDTH.x, RIGHT_WIDTH.y, factor)), gap)

	# Etapa 2: panel de nombre por fracción de la pantalla, con tope.
	name_panel.custom_minimum_size.x = clampf(screen.x * NAME_PANEL_FRACTION, NAME_PANEL_MIN_WIDTH, NAME_PANEL_MAX_WIDTH)
	# Etapa 3: tres columnas que se reparten el ancho por proporción (1 · 1,1 · 1), sin anchos fijos.
	stage3_body.add_theme_constant_override("separation", gap)
	stage3_columns.add_theme_constant_override("separation", gap)

	# Anchos del modal por fracción de la pantalla, con tope.
	modal_panel.custom_minimum_size.x = clampf(screen.x * 0.3, MODAL_MIN_WIDTH, MODAL_MAX_WIDTH)

	if compact_now != _compact:
		_compact = compact_now
		_apply_compact_texts()
	step1_glyphs.visible = not _compact
	btn_reroll_bottom.visible = not _compact


# ============================================
# CALLBACK ÚNICO DEL VIEWMODEL
# ============================================

func _on_vm_changed(reason: String) -> void:
	match reason:
		"opened":                       _render_opened()
		"rolled", "rerolled":           _render_rolled(reason)
		"assigned":                     _render_assigned()
		"assigning":                    _render_assigning()
		"error_incomplete_assignment":  _show_hint_error(tr("CC_ERROR_INCOMPLETE"))
		"naming":                       _render_naming()
		"error_empty_name":             _show_stage_feedback(tr("CC_ERROR_EMPTY_NAME"))
		"error_name_too_long":          _show_stage_feedback(tr("CC_ERROR_NAME_TOO_LONG"))
		"error_invalid_name":            _show_stage_feedback(tr("CC_ERROR_INVALID_NAME"))
		"choosing":                     _render_choosing(true)
		"choice_step":                  _render_choosing(true)
		"choice":                       _render_choosing(false)
		"choice_preview":               _choice_stage.render_sheet(_vm.get_skill_sheet(), _vm.get_choice_view()["preview"])
		"error_step_incomplete":        _choice_stage.show_feedback(tr("CC_ERROR_STEP_INCOMPLETE"))
		"error_weapons_pending":        _choice_stage.show_feedback(tr("CC_ERROR_WEAPONS_PENDING"))
		"error_techniques_full":        _choice_stage.show_feedback(tr("CC_ERROR_TECHNIQUES_FULL"))
		"summary":                      _render_summary()
		"transitioning":                _set_all_buttons_enabled(false)
		_: push_warning("[CharacterCreationScreen] Razón desconocida: %s" % reason)


# ============================================
# RENDERS
# ============================================

func _show_stage(stage: int) -> void:
	stage1_body.visible = stage == 1
	stage2_body.visible = stage == 2
	_choice_stage.visible = stage == 3
	stage3_body.visible = stage == 4
	for i in range(_stage_labels.size()):
		var color: Color = UITokens.COLOR_ACCENT if i == stage - 1 else UITokens.TEXT_MUTED
		_stage_labels[i].add_theme_color_override("font_color", color)


func _render_opened() -> void:
	_close_reroll_modal_silently()
	_show_stage(1)
	_dice_values = {GROUP_PHYSICAL: [], GROUP_RESILIENT: []}
	_clear_selection()
	_info_attribute = DEFAULT_INFO_ATTRIBUTE
	_hint_error = ""
	stage_feedback_label.text = ""
	_set_all_buttons_enabled(true)
	_render_stage1()


## Primera tirada o repetición: se fija el orden visual de los dados.
func _render_rolled(reason: String) -> void:
	_close_reroll_modal_silently()
	_show_stage(1)
	_dice_values = {
		GROUP_PHYSICAL: _vm.physical_pool.duplicate(),
		GROUP_RESILIENT: _vm.resilient_pool.duplicate(),
	}
	_clear_selection()
	_hint_error = ""
	_render_stage1()
	if reason == "rolled":
		# Rule 9 de la guía de pantallas: un control toma el foco al abrir (diferido).
		var first_die: CCDie = (_dice_nodes[GROUP_PHYSICAL] as Array)[0]
		first_die.call_deferred("grab_focus")


func _render_assigned() -> void:
	_clear_selection()
	_hint_error = ""
	_render_stage1()


## Vuelta de NAMING a ASSIGNING (request_back_to_assigning): conserva dados y asignaciones.
func _render_assigning() -> void:
	_show_stage(1)
	_clear_selection()
	_hint_error = ""
	stage_feedback_label.text = ""
	_set_all_buttons_enabled(true)
	_render_stage1()
	_focus_first_available_die()


func _render_stage1() -> void:
	_render_dice()
	_render_cards()
	_render_status()
	_render_info()
	_render_derived()


func _render_dice() -> void:
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		var values: Array = _dice_values[group]
		var remaining: Array = _pool_of(group).duplicate()
		var claimed: Array[String] = []
		var nodes: Array = _dice_nodes[group]
		for i in range(nodes.size()):
			var die: CCDie = nodes[i]
			if i >= values.size():
				die.visible = false
				continue
			die.visible = true
			var value: int = values[i]
			die.setup(value, _group_color(group))
			var idx: int = remaining.find(value)
			if idx >= 0:
				# Sigue disponible en el pool del ViewModel.
				remaining.remove_at(idx)
				var selected: bool = group == _selected_group and i == _selected_index
				die.set_die_state(CCDie.DieState.SELECTED if selected else CCDie.DieState.AVAILABLE)
			else:
				var attr_id: String = _assigned_attribute_for(group, value, claimed)
				claimed.append(attr_id)
				die.set_die_state(CCDie.DieState.ASSIGNED, "→ %s" % _attr_short(attr_id))


func _render_cards() -> void:
	var interactive: bool = _vm.state == CharacterCreationViewModel.CreationState.ASSIGNING
	var selected_value: int = _selected_value()
	for attr_id: String in CARD_ORDER:
		var card: CCAttributeCard = _cards[attr_id]
		var group: String = _group_of(attr_id)
		if _vm.assigned_attributes.has(attr_id):
			var value: int = _vm.assigned_attributes[attr_id]
			card.set_card_state(CCAttributeCard.CardState.ASSIGNED, value, tr("CC_CARD_RELEASE"))
		elif _selected_group == "":
			card.set_card_state(CCAttributeCard.CardState.UNASSIGNED, 0, tr("CC_CARD_UNASSIGNED"))
		elif group == _selected_group:
			card.set_card_state(CCAttributeCard.CardState.TARGET, 0, tr("CC_CARD_PUT") % selected_value)
		else:
			card.set_card_state(CCAttributeCard.CardState.DIMMED, 0, tr("CC_CARD_UNASSIGNED"))
		card.disabled = not interactive


func _render_status() -> void:
	roll_number_label.text = tr("CC_ROLL_NUMBER") % _vm.roll_number

	var assigned_count: int = _vm.assigned_attributes.size()
	progress_label.text = tr("CC_PROGRESS") % assigned_count
	var pending_names: PackedStringArray = []
	for attr_id: String in CARD_ORDER:
		if not _vm.assigned_attributes.has(attr_id):
			pending_names.append(tr(ATTRIBUTE_LABEL_KEYS[attr_id]))
	pending_label.text = (tr("CC_PENDING_LIST") % ", ".join(pending_names)) if not pending_names.is_empty() else ""

	var can_continue: bool = _vm.is_fully_assigned() and _vm.state == CharacterCreationViewModel.CreationState.ASSIGNING
	btn_continue_assign.disabled = not can_continue
	# UIButton PRIMARY deshabilitado es ilegible: SECONDARY mientras no se pueda continuar.
	(btn_continue_assign as UIButton).set_variant(UIButton.Variant.PRIMARY if can_continue else UIButton.Variant.SECONDARY)

	var can_reroll: bool = _vm.can_reroll()
	btn_reroll_left.text = tr("CC_BTN_REROLL_ONE" if can_reroll else "CC_BTN_REROLL_NONE")
	btn_reroll_left.disabled = not can_reroll
	btn_reroll_bottom.disabled = not can_reroll

	_render_hint()


func _render_hint() -> void:
	if _hint_error != "":
		hint_label.text = _hint_error
		hint_label.add_theme_color_override("font_color", UITokens.COLOR_DANGER_SOFT)
		return
	hint_label.add_theme_color_override("font_color", UITokens.TEXT_SECONDARY)
	if _selected_group != "":
		var targets: PackedStringArray = []
		for attr_id: String in CARD_ORDER:
			if _group_of(attr_id) == _selected_group and not _vm.assigned_attributes.has(attr_id):
				targets.append(tr(ATTRIBUTE_LABEL_KEYS[attr_id]))
		hint_label.text = tr("CC_HINT_PICK_TARGET") % [_selected_value(), ", ".join(targets)]
	elif _vm.is_fully_assigned():
		hint_label.text = tr("CC_HINT_ALL_ASSIGNED")
	else:
		hint_label.text = tr("CC_HINT_PICK_DIE")


## Columna derecha, parte superior: información del atributo en foco (desde el ViewModel).
func _render_info() -> void:
	var suffix: String = _info_attribute.to_upper()
	var group_color: Color = _group_color(_group_of(_info_attribute))
	info_badge.text = tr("CC_ATTR_%s_SHORT" % suffix)
	info_badge.add_theme_color_override("font_color", group_color)
	info_name.text = tr("CC_ATTR_%s" % suffix)
	info_desc.text = tr("CC_ATTR_%s_DESC" % suffix)

	var info: Dictionary = _vm.get_attribute_info(_info_attribute)
	var derived_ids: Array = info.get("derived_ids", [])
	var initial_ids: Array = info.get("initial_ids", [])
	var initial_name_keys: Dictionary = info.get("initial_name_keys", {})

	_clear_container(involved_tags)
	_clear_container(accelerates_tags)
	for derived_id: String in derived_ids:
		involved_tags.add_child(_make_tag(_derived_name(derived_id), group_color))
	for initial_id: String in initial_ids:
		accelerates_tags.add_child(_make_tag(_skill_name(initial_id, initial_name_keys), group_color))

	involved_header.visible = not derived_ids.is_empty()
	involved_tags.visible = not derived_ids.is_empty()
	accelerates_header.visible = not initial_ids.is_empty()
	accelerates_tags.visible = not initial_ids.is_empty()
	# D5: sin efecto mecánico se dice solo, a partir de los datos.
	no_effect_label.visible = derived_ids.is_empty() and initial_ids.is_empty()


## Columna derecha, parte inferior: derivados base (sin equipo) desde get_derived_preview().
func _render_derived() -> void:
	_fill_derived_rows(derived_rows, _vm.get_derived_preview())


## Filas «nombre · valor|Pendiente» de los derivados base. Las usan la columna derecha de la
## etapa 1 y la del resumen (etapa 3): un solo código, siempre desde una lista de preview.
func _fill_derived_rows(container: VBoxContainer, preview: Array) -> void:
	_clear_container(container)
	_append_derived_rows(container, preview)


## Resumen: derivados agrupados (get_derived_groups). Cada grupo con id lleva un subtítulo
## CC_DERIVED_GROUP_<ID>; el grupo sin id (derivados no citados en el JSON) va sin subtítulo.
func _fill_derived_groups(container: VBoxContainer, groups: Array) -> void:
	_clear_container(container)
	for group: Dictionary in groups:
		var group_id: String = group.get("id", "")
		if group_id != "":
			var caption: Label = Label.new()
			var key: String = "CC_DERIVED_GROUP_%s" % group_id.to_upper()
			var caption_text: String = tr(key)
			if caption_text == key:
				_warn_once(key, "[CharacterCreationScreen] Falta la clave %s en character_creation.csv" % key)
				caption_text = group_id
			caption.text = caption_text.to_upper()
			_style_label(caption, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
			container.add_child(caption)
		_append_derived_rows(container, group.get("derived", []))


func _append_derived_rows(container: VBoxContainer, preview: Array) -> void:
	for entry: Dictionary in preview:
		var derived_id: String = entry.get("id", "")
		var pending: bool = entry.get("pending", false)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", UITokens.SPACE_SM)
		container.add_child(row)

		var name_label: Label = Label.new()
		name_label.text = _derived_name(derived_id)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_style_label(name_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
		row.add_child(name_label)

		var value_label: Label = Label.new()
		value_label.size_flags_horizontal = Control.SIZE_SHRINK_END
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if pending:
			var missing: Array = entry.get("missing", [])
			var missing_names: PackedStringArray = []
			for attr_id: String in missing:
				missing_names.append(_attr_short(attr_id))
			value_label.text = "%s · %s" % [tr("CC_PENDING"), ", ".join(missing_names)]
			_style_label(value_label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
		else:
			var value: float = entry.get("value", 0.0)
			value_label.text = _format_number(value)
			_style_label(value_label, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
		row.add_child(value_label)


func _render_naming() -> void:
	_show_stage(2)
	stage_feedback_label.text = ""
	name_line_edit.text = _vm.character_name
	name_line_edit.grab_focus()


## Etapa 3 (Spike 30c): elecciones de la cultura. Todo sale de get_choice_view().
func _render_choosing(grab_focus: bool) -> void:
	_show_stage(3)
	_choice_stage.set_enabled(true)
	_choice_stage.render(_vm.get_choice_view(), grab_focus)


func _on_choice_option_pressed(step_id: String, option_id: String) -> void:
	match step_id:
		CharacterCreationViewModel.STEP_ORIGIN:
			_vm.request_select_origin(option_id)
		CharacterCreationViewModel.STEP_PROFESSION:
			_vm.request_select_profession(option_id)
		_:
			_vm.request_select_experience(step_id, option_id)


## Etapa 4: todo sale de get_summary_data(); la View solo traduce y pinta.
func _render_summary() -> void:
	_show_stage(4)
	stage_feedback_label.text = ""
	var data: Dictionary = _vm.get_summary_data()

	summary_name_label.text = str(data.get("name", ""))

	_clear_container(summary_attr_rows)
	var attributes: Dictionary = data.get("attributes", {})
	for attr_id: String in CARD_ORDER:
		var value: int = attributes.get(attr_id, 0)
		summary_attr_rows.add_child(_make_summary_row(
			_attr_short(attr_id), tr(ATTRIBUTE_LABEL_KEYS[attr_id]), str(value), _group_color(_group_of(attr_id))))

	_clear_container(_summary_history_rows)
	for entry: Dictionary in data.get("history", []):
		_summary_history_rows.add_child(_make_history_row(tr(str(entry["label_key"])), tr(str(entry["value_key"]))))
	_clear_container(_summary_value_rows)
	for row: Dictionary in data.get("skill_rows", []):
		_summary_value_rows.add_child(_make_value_row(
				_skill_name(str(row["skill_id"]), {str(row["skill_id"]): row["name_key"]}),
				tr("CC_PERCENT") % int(row["value"])))

	_clear_container(summary_skill_tags)
	var skill_ids: Array = data.get("skill_ids", [])
	var skill_name_keys: Dictionary = data.get("skill_name_keys", {})
	for skill_id: String in skill_ids:
		summary_skill_tags.add_child(_make_tag(_skill_name(skill_id, skill_name_keys), UITokens.BORDER_ACCENT))

	_clear_container(summary_gear_rows)
	var gear_ids: Array = data.get("gear_item_ids", [])
	var gear_name_keys: Dictionary = data.get("gear_name_keys", {})
	for item_id: String in gear_ids:
		summary_gear_rows.add_child(_make_gear_row(_item_name(item_id, gear_name_keys)))

	var gold: float = data.get("gold", 0.0)
	summary_gold_value.text = _format_number(gold)

	_fill_derived_groups(summary_derived_rows, data.get("derived_groups", []))

	btn_confirm.call_deferred("grab_focus")


func _set_all_buttons_enabled(enabled: bool) -> void:
	_choice_stage.set_enabled(enabled)
	btn_back_to_menu.disabled = not enabled
	btn_back_to_assign.disabled = not enabled
	btn_continue_name.disabled = not enabled
	btn_back_to_naming.disabled = not enabled
	btn_confirm.disabled = not enabled
	if enabled:
		return
	# Transición en curso: nada más se puede pulsar en la etapa 1.
	btn_continue_assign.disabled = true
	btn_reroll_left.disabled = true
	btn_reroll_bottom.disabled = true
	(btn_continue_assign as UIButton).set_variant(UIButton.Variant.SECONDARY)
	for attr_id: String in CARD_ORDER:
		(_cards[attr_id] as CCAttributeCard).disabled = true
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		for die: CCDie in _dice_nodes[group]:
			die.disabled = true


# ============================================
# INPUT — DADOS, TARJETAS Y REPETIR TIRADA
# ============================================

func _on_die_pressed(group: String, index: int) -> void:
	if _vm.state != CharacterCreationViewModel.CreationState.ASSIGNING:
		return
	var nodes: Array = _dice_nodes[group]
	var die: CCDie = nodes[index]
	if die.die_state == CCDie.DieState.ASSIGNED:
		return
	_hint_error = ""
	if group == _selected_group and index == _selected_index:
		_clear_selection()
	else:
		_selected_group = group
		_selected_index = index
	_render_dice()
	_render_cards()
	_render_hint()


func _on_card_pressed(attr_id: String) -> void:
	if _vm.state != CharacterCreationViewModel.CreationState.ASSIGNING:
		return
	_info_attribute = attr_id
	if _vm.assigned_attributes.has(attr_id):
		_vm.request_unassign_attribute(attr_id)
		return
	if _selected_group == "":
		_show_hint_error(tr("CC_ERROR_NO_CHIP_SELECTED"))
		return
	if _group_of(attr_id) != _selected_group:
		_show_hint_error(tr("CC_ERROR_WRONG_POOL"))
		return
	_vm.request_assign_value(_selected_value(), attr_id)


func _on_info_requested(attr_id: String) -> void:
	if _info_attribute == attr_id:
		return
	_info_attribute = attr_id
	_render_info()


func _on_reroll_pressed(source: Control) -> void:
	if not _vm.can_reroll():
		return
	_modal_return_focus = source
	reroll_modal.visible = true
	btn_modal_cancel.grab_focus()


func _on_reroll_confirmed() -> void:
	_close_reroll_modal_silently()
	_vm.request_reroll()


func _close_reroll_modal() -> void:
	_close_reroll_modal_silently()
	if _modal_return_focus != null and is_instance_valid(_modal_return_focus) \
			and _modal_return_focus.is_visible_in_tree():
		_modal_return_focus.call_deferred("grab_focus")


func _close_reroll_modal_silently() -> void:
	reroll_modal.visible = false


func _clear_selection() -> void:
	_selected_group = ""
	_selected_index = -1


# ============================================
# FEEDBACK TEMPORAL — sin await, patrón SceneTreeTimer
# ============================================

## Error sobre las tarjetas (etapa 1): sustituye la pista unos segundos.
func _show_hint_error(message: String) -> void:
	_hint_error = message
	_render_hint()
	_restart_feedback_timer(_hide_hint_error)


func _hide_hint_error() -> void:
	_hint_error = ""
	if stage1_body.visible:
		_render_hint()


## Error de las etapas 2 y 3 (nombre).
func _show_stage_feedback(message: String) -> void:
	stage_feedback_label.text = message
	_restart_feedback_timer(_hide_stage_feedback)


func _hide_stage_feedback() -> void:
	stage_feedback_label.text = ""


func _restart_feedback_timer(callback: Callable) -> void:
	if _feedback_timer and is_instance_valid(_feedback_timer):
		for connection: Dictionary in _feedback_timer.timeout.get_connections():
			_feedback_timer.timeout.disconnect(connection["callable"])
	_feedback_timer = get_tree().create_timer(HINT_ERROR_DURATION)
	_feedback_timer.timeout.connect(callback)


# ============================================
# AYUDANTES DE PRESENTACIÓN (sin reglas de juego)
# ============================================

func _group_of(attr_id: String) -> String:
	return GROUP_PHYSICAL if attr_id in CharacterCreationViewModel.PHYSICAL_ATTRIBUTES else GROUP_RESILIENT


func _group_color(group: String) -> Color:
	return UITokens.COLOR_ACCENT if group == GROUP_PHYSICAL else UITokens.COLOR_INFO


func _pool_of(group: String) -> Array:
	return _vm.physical_pool if group == GROUP_PHYSICAL else _vm.resilient_pool


func _group_names_text(group: String, separator: String) -> String:
	var names: PackedStringArray = []
	for attr_id: String in CARD_ORDER:
		if _group_of(attr_id) == group:
			names.append(tr(ATTRIBUTE_LABEL_KEYS[attr_id]))
	return separator.join(names)


func _attr_short(attr_id: String) -> String:
	return tr("CC_ATTR_%s_SHORT" % attr_id.to_upper())


func _selected_value() -> int:
	if _selected_group == "":
		return -1
	var values: Array = _dice_values[_selected_group]
	if _selected_index < 0 or _selected_index >= values.size():
		return -1
	return values[_selected_index]


## Atributo del grupo al que se asignó `value` y que aún no se ha atribuido a otro dado.
func _assigned_attribute_for(group: String, value: int, claimed: Array[String]) -> String:
	for attr_id: String in CARD_ORDER:
		if _group_of(attr_id) != group or claimed.has(attr_id):
			continue
		if _vm.assigned_attributes.has(attr_id) and int(_vm.assigned_attributes[attr_id]) == value:
			return attr_id
	return ""


## Nombre del derivado: CC_DERIVED_<ID>; si falta, el id y un aviso (una vez).
func _derived_name(derived_id: String) -> String:
	var key: String = "CC_DERIVED_%s" % derived_id.to_upper()
	var text: String = tr(key)
	if text == key:
		_warn_once(key, "[CharacterCreationScreen] Falta la clave %s en character_creation.csv" % key)
		return derived_id
	return text


## Nombre de la skill: tr(name_key) con la clave que da el ViewModel (SkillDefinition.name_key).
## Si falta o no está en el CSV: el id y un aviso (una vez).
func _skill_name(skill_id: String, name_keys: Dictionary) -> String:
	var key: String = str(name_keys.get(skill_id, ""))
	if key != "":
		var text: String = tr(key)
		if text != key:
			return text
	_warn_once(skill_id, "[CharacterCreationScreen] Sin nombre traducido para la skill %s (name_key: '%s')" % [skill_id, key])
	return skill_id


## Nombre del objeto: tr(name_key) con la clave que da el ViewModel (ItemDefinition.name_key).
## Si falta o no está en el CSV: el id y un aviso (una vez).
func _item_name(item_id: String, name_keys: Dictionary) -> String:
	var key: String = str(name_keys.get(item_id, ""))
	if key != "":
		var text: String = tr(key)
		if text != key:
			return text
	_warn_once(item_id, "[CharacterCreationScreen] Sin nombre traducido para el objeto %s (name_key: '%s')" % [item_id, key])
	return item_id


func _warn_once(key: String, message: String) -> void:
	if _warned_names.has(key):
		return
	_warned_names[key] = true
	push_warning(message)


## Entero sin decimales; si no, un decimal con el separador del idioma (CC_DECIMAL_SEPARATOR).
func _format_number(value: float) -> String:
	var rounded: float = snappedf(value, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(int(roundf(rounded)))
	var text: String = "%.1f" % rounded
	return text.replace(".", tr("CC_DECIMAL_SEPARATOR"))


func _make_tag(text: String, accent: Color) -> PanelContainer:
	var tag: PanelContainer = PanelContainer.new()
	tag.add_theme_stylebox_override("panel", UITokens.make_stylebox(
		UITokens.BG_SURFACE, accent, UITokens.BORDER_WIDTH, UITokens.BORDER_RADIUS_SM, UITokens.SPACE_XS))
	var label: Label = Label.new()
	label.text = text
	_style_label(label, UITokens.FONT_SIZE_SM, UITokens.TEXT_PRIMARY)
	tag.add_child(label)
	return tag


## Fila del resumen: [siglas en el color del grupo] [nombre] [valor].
func _make_summary_row(badge_text: String, name_text: String, value_text: String, accent: Color) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_SM)
	var badge: Label = Label.new()
	badge.text = badge_text
	badge.custom_minimum_size.x = UITokens.FONT_SIZE_MD * 3
	_style_label(badge, UITokens.FONT_SIZE_SM, accent)
	row.add_child(badge)
	var name_label: Label = Label.new()
	name_label.text = name_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_label(name_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	row.add_child(name_label)
	var value_label: Label = Label.new()
	value_label.text = value_text
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_label(value_label, UITokens.FONT_SIZE_LG, UITokens.TEXT_PRIMARY)
	row.add_child(value_label)
	return row


## Fila de historia del resumen: la etapa en gris pequeño y, debajo, lo elegido.
func _make_history_row(label_text: String, value_text: String) -> VBoxContainer:
	var row: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	label.text = label_text
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_label(label, UITokens.FONT_SIZE_SM, UITokens.TEXT_MUTED)
	row.add_child(label)
	var value: Label = Label.new()
	value.text = value_text
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(value, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	row.add_child(value)
	return row


## Fila de habilidad del resumen: nombre y valor (sin columna de siglas).
func _make_value_row(name_text: String, value_text: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_SM)
	var name_label: Label = Label.new()
	name_label.text = name_text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_label(name_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	row.add_child(name_label)
	var value_label: Label = Label.new()
	value_label.text = value_text
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_label(value_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_GOLD)
	row.add_child(value_label)
	return row


## Fila de equipo: marca «·» y nombre del objeto.
func _make_gear_row(item_name: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", UITokens.SPACE_SM)
	var bullet: Label = Label.new()
	bullet.text = "·"
	_style_label(bullet, UITokens.FONT_SIZE_MD, UITokens.COLOR_ACCENT)
	row.add_child(bullet)
	var name_label: Label = Label.new()
	name_label.text = item_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_label(name_label, UITokens.FONT_SIZE_MD, UITokens.TEXT_PRIMARY)
	row.add_child(name_label)
	return row


## Foco al volver a la etapa 1 (regla 9 de la guía): el primer dado disponible, diferido.
func _focus_first_available_die() -> void:
	for group: String in [GROUP_PHYSICAL, GROUP_RESILIENT]:
		for die: CCDie in _dice_nodes[group]:
			if die.visible and not die.disabled:
				die.call_deferred("grab_focus")
				return


func _style_label(label: Label, font_size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)


func _clear_container(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
