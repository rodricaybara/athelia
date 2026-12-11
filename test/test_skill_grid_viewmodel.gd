extends Node

## Prueba del ViewModel de la rejilla de habilidades — Spike 27c (sin UI).
##
## Ruta: res://test/test_skill_grid_viewmodel.gd · escena res://test/test_skill_grid_viewmodel.tscn
## Comprueba, para jugador y Mira: agrupación por áreas (orden del JSON), regla de «Armas y
## magia», último grupo, visibilidad, valores = Characters, refresco en sitio y Comparar sin NONE.
## Salida ✓/✗; sale con código 1 si hay fallos. Reinicia la sesión (SessionReset): no usar
## con una partida en curso.

const PLAYER: String = "player"
const MIRA: String = "companion_mira"

var _passed: int = 0
var _failed: int = 0
var _vm: SkillTreeViewModel = null
var _reasons: Array[String] = []
var _last_changed_ids: Array[String] = []


func _ready() -> void:
	print("\n=== Rejilla de habilidades: ViewModel (27c) ===")
	await get_tree().process_frame
	_reset_session()
	if not _register_entities():
		print("  ✗ No se pudieron registrar jugador y Mira")
		get_tree().quit(1)
		return

	_vm = SkillTreeViewModel.new()
	add_child(_vm)
	_vm.changed.connect(_on_changed)

	_test_player_grid()
	_test_last_group()
	_test_refresh_in_place()
	_test_zero_selectable()
	_test_mira()
	_test_view_mode_and_comparison()

	print("\n=== %d correctas, %d fallos ===" % [_passed, _failed])
	_reset_session()
	get_tree().quit(1 if _failed > 0 else 0)


# ============================================
# PREPARACIÓN
# ============================================

func _reset_session() -> void:
	# Que la escena de exploración no se cargue al cambiar el estado de juego.
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	if EventBus.game_state_changed.is_connected(on_state):
		EventBus.game_state_changed.disconnect(on_state)
	SessionReset.apply()


func _register_entities() -> bool:
	Characters.register_entity(PLAYER, "player_new")
	if not Characters.has_entity(PLAYER):
		return false
	var definition: Variant = Characters.get_character_definition(PLAYER)
	Skills.register_entity_skills(PLAYER, definition.skills)
	SkillMaterializer.materialize(PLAYER)
	if not Party.join_party(MIRA, MIRA):
		return false
	return Characters.has_entity(MIRA) and Skills.has_entity(MIRA)


func _on_changed(reason: String) -> void:
	_reasons.append(reason)
	if reason == "grid_values":
		_last_changed_ids = _vm.grid_changed_ids.duplicate()


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  ✓ %s" % description)
	else:
		_failed += 1
		print("  ✗ %s" % description)
		push_error("[TestSkillGridViewModel] %s" % description)


# ============================================
# AYUDAS
# ============================================

func _block(block_id: String) -> SkillTreeViewModel.GridBlock:
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.block_id == block_id:
			return block
	return null


func _ids(block: SkillTreeViewModel.GridBlock) -> Array[String]:
	var ids: Array[String] = []
	if block != null:
		for cell: SkillTreeViewModel.GridCell in block.cells:
			ids.append(cell.skill_id)
	return ids


func _sorted(values: Array[String]) -> Array[String]:
	var copy: Array[String] = values.duplicate()
	copy.sort()
	return copy


# ============================================
# PRUEBAS
# ============================================

func _test_player_grid() -> void:
	print("\n-- Jugador: áreas y «Armas y magia» --")
	_vm.open(PLAYER)

	var expected_areas: Array[String] = []
	var expected_general: Array[String] = []
	for area: Dictionary in SkillMaterializer.load_areas():
		if bool(area.get("materialize", false)):
			expected_areas.append(str(area.get("id", "")))
			expected_general.append_array(SkillMaterializer.get_area_skill_ids(area))

	var area_ids: Array[String] = []
	var general_ids: Array[String] = []
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.kind == SkillTreeViewModel.BLOCK_AREA:
			area_ids.append(block.block_id)
			general_ids.append_array(_ids(block))
	_assert(area_ids == expected_areas, "Las áreas salen en el orden del JSON %s" % str(area_ids))
	_assert(general_ids == expected_general and general_ids.size() == 27,
		"Las 27 generales salen, cada una en su área y en su orden (%d)" % general_ids.size())

	var wrong_values: Array[String] = []
	for skill_id: String in general_ids:
		var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(skill_id)
		if cell == null or cell.value != Characters.get_skill_value(PLAYER, skill_id):
			wrong_values.append(skill_id)
	_assert(wrong_values.is_empty(), "El valor de cada celda es Characters.get_skill_value() %s" % str(wrong_values))

	var weapons: SkillTreeViewModel.GridBlock = _block(SkillTreeViewModel.WEAPONS_AREA_ID)
	_assert(weapons != null and weapons.kind == SkillTreeViewModel.BLOCK_WEAPONS, "Existe el bloque «Armas y magia»")
	_assert(_sorted(_ids(weapons)) == _sorted(["skill.attack.light", "skill.attack.heavy",
		"skill.attack.power_strike", "skill.combat.dodge"]),
		"Armas y magia del jugador = ligero, pesado, golpe potente y Esquiva %s" % str(_ids(weapons)))

	var heavy: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.attack.heavy")
	var dodge: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.combat.dodge")
	var light: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.attack.light")
	_assert(heavy != null and heavy.locked, "El ataque pesado del jugador está bloqueado (requires_unlock)")
	_assert(dodge != null and dodge.technique and not light.technique, "La Esquiva es técnica; el ataque ligero no")
	_assert(light != null and light.value == Characters.get_skill_value(PLAYER, "skill.attack.light"),
		"Un valor de combate también es el de Characters")

	var hidden: Array[String] = []
	for skill_id: String in ["skill.combat.defend", "skill.combat.flee", "skill.companion.defend",
			"skill.companion.recover", "skill.magic.fireball"]:
		if _vm.grid_cell(skill_id) != null:
			hidden.append(skill_id)
	_assert(hidden.is_empty(), "No se muestran acciones básicas, de compañero ni habilidades que la entidad no tiene %s" % str(hidden))
	_assert(_block("other") == null, "Sin habilidades fuera de los bloques no hay último grupo")


func _test_last_group() -> void:
	print("\n-- Último grupo --")
	_reasons.clear()
	var tanning: String = "skill.exploration.tanning"
	Skills.ensure_skill_instance(PLAYER, tanning)
	Characters.set_skill_value(PLAYER, tanning, 15)
	EventBus.skill_unlocked.emit(PLAYER, tanning)
	var other: SkillTreeViewModel.GridBlock = _block("other")
	_assert(other != null and other.kind == SkillTreeViewModel.BLOCK_OTHER and tanning in _ids(other),
		"Una habilidad de aventura aprendida aparece en «Otras habilidades»")
	_assert("grid" in _reasons, "Cambiar el conjunto de celdas emite «grid» (repintado estructural)")


func _test_refresh_in_place() -> void:
	print("\n-- Refresco en sitio --")
	var jump: String = "skill.general.jump"
	_vm.request_select_grid_skill(jump)
	_assert(_vm.selected_grid_id == jump, "Se puede seleccionar una celda de la rejilla")

	_reasons.clear()
	_last_changed_ids.clear()
	Characters.set_skill_value(PLAYER, jump, 33)
	EventBus.skill_improved.emit(PLAYER, jump, 25, 33)
	_assert("grid_values" in _reasons and not "grid" in _reasons,
		"Una mejora solo de valor emite «grid_values», no un repintado completo %s" % str(_reasons))
	_assert(_last_changed_ids == [jump], "grid_changed_ids trae solo la habilidad que cambió %s" % str(_last_changed_ids))
	var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(jump)
	_assert(cell != null and cell.value == 33, "La celda ya tiene el valor nuevo (33)")
	_assert(_vm.selected_grid_id == jump, "La selección se conserva tras el cambio de valor")

	_reasons.clear()
	Characters.set_skill_value(MIRA, jump, 40)
	EventBus.skill_improved.emit(MIRA, jump, 25, 40)
	_assert(not "grid_values" in _reasons and not "grid" in _reasons,
		"La mejora de otra entidad no refresca la rejilla mostrada %s" % str(_reasons))


func _test_zero_selectable() -> void:
	print("\n-- 0 % --")
	var row: String = "skill.general.row"
	Characters.set_skill_value(PLAYER, row, 0)
	EventBus.skill_improved.emit(PLAYER, row, 5, 0)
	var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(row)
	_assert(cell != null and cell.value == 0 and not cell.locked, "Una habilidad al 0 % se muestra como cualquier otra (no bloqueada)")
	_vm.request_select_grid_skill(row)
	_assert(_vm.selected_grid_id == row, "Una habilidad al 0 % se puede seleccionar")


func _test_mira() -> void:
	print("\n-- Mira --")
	_vm.request_select_entity(MIRA)
	_assert(_vm.selected_entity_id == MIRA, "Mira aparece en el selector de personaje")
	_assert(_vm.selected_grid_id == "", "Al cambiar de personaje se limpia la selección")

	var general_count: int = 0
	var wrong_values: Array[String] = []
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.kind != SkillTreeViewModel.BLOCK_AREA:
			continue
		for cell: SkillTreeViewModel.GridCell in block.cells:
			general_count += 1
			if cell.value != Characters.get_skill_value(MIRA, cell.skill_id):
				wrong_values.append(cell.skill_id)
	_assert(general_count == 27 and wrong_values.is_empty(), "Mira: 27 generales y valores = Characters %s" % str(wrong_values))

	var weapons: SkillTreeViewModel.GridBlock = _block(SkillTreeViewModel.WEAPONS_AREA_ID)
	_assert(_sorted(_ids(weapons)) == _sorted(["skill.attack.light", "skill.attack.heavy", "skill.combat.dodge"]),
		"Armas y magia de Mira = ligero, pesado y Esquiva %s" % str(_ids(weapons)))
	var heavy: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.attack.heavy")
	_assert(heavy != null and not heavy.locked, "El pesado de Mira está desbloqueado")
	_assert(_block("other") == null, "Mira no tiene último grupo (sus habilidades de compañero no se muestran)")


func _test_view_mode_and_comparison() -> void:
	print("\n-- Vista y Comparar --")
	_vm.request_select_entity(PLAYER)
	_vm.request_select_grid_skill("skill.attack.light")
	_reasons.clear()
	_vm.request_set_view_mode(SkillTreeViewModel.ViewMode.LIST)
	_assert(_vm.view_mode == SkillTreeViewModel.ViewMode.LIST and "view_mode" in _reasons, "Cambiar a la lista emite «view_mode»")
	_assert(_vm.selected_skill != null and _vm.selected_skill.skill_id == "skill.attack.light",
		"La selección de la rejilla pasa a la lista")
	_assert(_vm.active_subcategory == "MELEE", "La lista abre en la pestaña de la habilidad seleccionada")

	_vm.request_toggle_comparison_mode()
	var none_rows: Array[String] = []
	for row: SkillTreeViewModel.ComparisonRow in _vm.comparison_data:
		if row.subcategory == SkillTreeViewModel.HIDDEN_SUBCATEGORY:
			none_rows.append(row.skill_id)
	_assert(_vm.comparison_mode and none_rows.is_empty(), "Comparar no incluye las habilidades NONE %s" % str(none_rows))

	_vm.request_set_view_mode(SkillTreeViewModel.ViewMode.GRID)
	_assert(_vm.view_mode == SkillTreeViewModel.ViewMode.GRID and not _vm.comparison_mode,
		"Volver a la rejilla apaga Comparar")
	_vm.open(PLAYER)
	_assert(_vm.view_mode == SkillTreeViewModel.ViewMode.GRID and _vm.selected_grid_id == "",
		"open() entra siempre en la rejilla y sin selección")
