extends Node

## Héroe de pruebas: player_new ya no trae valores (Spike 30b).
const ReferenceHero = preload("res://test/tools/reference_hero.gd")

## Prueba del ViewModel de la ventana de habilidades — Spikes 27c y 27d (sin UI).
##
## Ruta: res://test/test_skill_grid_viewmodel.gd · escena res://test/test_skill_grid_viewmodel.tscn
## Comprueba, para jugador y Mira: agrupación por áreas (orden del JSON), regla de «Armas y
## magia», último grupo, visibilidad, valores = Characters, refresco en sitio y, en 27d: datos del
## detalle (general, técnica, bloqueada, 0 %), Entrenar al jugador y a Mira (el umbral usa el valor
## de quien entrena), ids cambiados y ids de destello (solo al mejorar la entidad mostrada).
## Salida ✓/✗; sale con código 1 si hay fallos. Reinicia la sesión (SessionReset): no usar
## con una partida en curso.

const PLAYER: String = "player"
const MIRA: String = "companion_mira"

var _passed: int = 0
var _failed: int = 0
var _vm: SkillTreeViewModel = null
var _reasons: Array[String] = []
var _last_changed_ids: Array[String] = []
var _last_flash_ids: Array[String] = []
var _flash_at_open: Array[String] = []


func _ready() -> void:
	print("\n=== Ventana de habilidades: ViewModel (27c + 27d) ===")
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
	_test_detail()
	_test_train_challenge_uses_trained_entity()
	_test_train_from_window()
	_test_flash_rules()
	_test_train_at_zero()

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
	ReferenceHero.apply_values(PLAYER)
	Skills.register_entity_skills(PLAYER, ReferenceHero.skills())
	SkillMaterializer.materialize(PLAYER)
	if not Party.join_party(MIRA, MIRA):
		return false
	return Characters.has_entity(MIRA) and Skills.has_entity(MIRA)


func _on_changed(reason: String) -> void:
	_reasons.append(reason)
	if reason == "grid_values":
		_last_changed_ids = _vm.grid_changed_ids.duplicate()
	if reason == "grid_values" or reason == "grid":
		_last_flash_ids = _vm.grid_flash_ids.duplicate()
	if reason == "opened":
		_flash_at_open = _vm.grid_flash_ids.duplicate()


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
		# «Armas y magia» (28b: también materializada) se comprueba aparte.
		if bool(area.get("materialize", false)) and str(area.get("id", "")) != SkillTreeViewModel.WEAPONS_AREA_ID:
			expected_areas.append(str(area.get("id", "")))
			expected_general.append_array(SkillMaterializer.get_area_skill_ids(area))

	var area_ids: Array[String] = []
	var general_ids: Array[String] = []
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.kind == SkillTreeViewModel.BLOCK_AREA:
			area_ids.append(block.block_id)
			general_ids.append_array(_ids(block))
	_assert(area_ids == expected_areas, "Las áreas salen en el orden del JSON %s" % str(area_ids))
	_assert(general_ids == expected_general and general_ids.size() == 29,
		"Las 29 generales salen, cada una en su área y en su orden (%d)" % general_ids.size())

	var wrong_values: Array[String] = []
	for skill_id: String in general_ids:
		var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(skill_id)
		if cell == null or cell.value != Characters.get_skill_value(PLAYER, skill_id):
			wrong_values.append(skill_id)
	_assert(wrong_values.is_empty(), "El valor de cada celda es Characters.get_skill_value() %s" % str(wrong_values))

	var weapons: SkillTreeViewModel.GridBlock = _block(SkillTreeViewModel.WEAPONS_AREA_ID)
	_assert(weapons != null and weapons.kind == SkillTreeViewModel.BLOCK_WEAPONS, "Existe el bloque «Armas y magia»")
	_assert(_sorted(_ids(weapons)) == _sorted(["skill.weapon.one_handed", "skill.weapon.two_handed",
		"skill.weapon.projectile", "skill.attack.heavy",
		"skill.attack.power_strike", "skill.combat.dodge",
		"skill.attack.feint", "skill.attack.aimed_shot", "skill.attack.crippling_shot",
		"skill.attack.precise_thrust", "skill.attack.rapid_shot"]),
		"Armas y magia del jugador = tres armas, pesado, golpe potente, Esquiva y las técnicas de 29 %s" % str(_ids(weapons)))

	var heavy: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.attack.heavy")
	var dodge: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.combat.dodge")
	_assert(heavy != null and heavy.locked, "El ataque pesado del jugador está bloqueado (requires_unlock)")
	_assert(dodge != null and dodge.technique and not heavy.technique, "La Esquiva es técnica; el ataque pesado no")
	var power: SkillTreeViewModel.GridCell = _vm.grid_cell("skill.attack.power_strike")
	_assert(power != null and power.value == Characters.get_skill_value(PLAYER, "skill.attack.power_strike"),
		"Un valor de combate también es el de Characters")
	_assert(_vm.grid_cell("skill.attack.light") == null, "Ataque ligero no se muestra (tira el arma)")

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
	# Spike 28e: ya no queda ninguna habilidad del catálogo fuera de las áreas; se crea una.
	var extra := SkillDefinition.new()
	extra.id = "skill.test.adventure"
	extra.name_key = "SKILL_TEST_ADVENTURE"
	extra.subcategory = "EXPLORATION"
	Skills._skill_definitions[extra.id] = extra
	var tanning: String = extra.id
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
	_assert(_last_flash_ids == [jump], "grid_flash_ids trae la habilidad cuyo valor subió %s" % str(_last_flash_ids))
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
	_assert(general_count == 29 and wrong_values.is_empty(), "Mira: 29 generales y valores = Characters %s" % str(wrong_values))

	var weapons: SkillTreeViewModel.GridBlock = _block(SkillTreeViewModel.WEAPONS_AREA_ID)
	_assert(_sorted(_ids(weapons)) == _sorted(["skill.weapon.one_handed", "skill.weapon.two_handed",
		"skill.weapon.projectile", "skill.combat.dodge"]),
		"Armas y magia de Mira = tres armas y Esquiva %s" % str(_ids(weapons)))
	_assert(_block("other") == null, "Mira no tiene último grupo (sus habilidades de compañero no se muestran)")


func _test_detail() -> void:
	print("\n-- Detalle (27d) --")
	_vm.request_select_entity(PLAYER)
	_assert(_vm.selected_detail() == null, "Sin selección no hay detalle")

	var jump: String = "skill.general.jump"
	_vm.request_select_grid_skill(jump)
	var detail: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_assert(detail != null and detail.skill_id == jump and detail.value == Characters.get_skill_value(PLAYER, jump),
		"El detalle de una general trae el valor de Characters")
	if detail != null:
		var odds: Dictionary = SkillRoller.get_grade_probabilities(detail.value)
		_assert(detail.has_odds and not detail.technique and detail.show_train,
			"Una general desbloqueada tiene probabilidades y botón Entrenar")
		_assert(detail.odds_success == roundi(float(odds[SkillRoller.RollResult.SUCCESS]) * 100.0)
				and detail.odds_special == roundi(float(odds[SkillRoller.RollResult.SPECIAL]) * 100.0)
				and detail.odds_critical == roundi(float(odds[SkillRoller.RollResult.CRITICAL]) * 100.0),
			"Éxito/Especial/Crítico son los de SkillRoller.get_grade_probabilities() (exclusivos)")
		var count_success: int = maxi(0, detail.range_success.y - detail.range_success.x + 1)
		var count_special: int = maxi(0, detail.range_special.y - detail.range_special.x + 1)
		var count_critical: int = maxi(0, detail.range_critical.y - detail.range_critical.x + 1)
		_assert(count_success == detail.odds_success and count_special == detail.odds_special and count_critical == detail.odds_critical,
			"Los rangos de tirada tienen tantas tiradas como %% de cada grado (%d/%d/%d)" % [count_success, count_special, count_critical])
		_assert(SkillTreeViewModel._grade_ranges(28)[SkillRoller.RollResult.CRITICAL] == Vector2i(1, 1)
				and SkillTreeViewModel._grade_ranges(28)[SkillRoller.RollResult.SPECIAL] == Vector2i(2, 5)
				and SkillTreeViewModel._grade_ranges(28)[SkillRoller.RollResult.SUCCESS] == Vector2i(6, 28),
			"Con 28 %: crítico 1, especial 2-5, éxito 6-28")
		_assert(SkillTreeViewModel._grade_ranges(10)[SkillRoller.RollResult.CRITICAL].y < SkillTreeViewModel._grade_ranges(10)[SkillRoller.RollResult.CRITICAL].x,
			"Con 10 % no hay tiradas de crítico (umbral 0)")
		var total: int = detail.odds_success + detail.odds_special + detail.odds_critical
		_assert(total == roundi(SkillRoller.get_success_chance(detail.value) * 100.0),
			"Los tres grados suman el porcentaje total de acierto (%d)" % total)
		var definition: SkillDefinition = Skills.get_skill_definition(jump)
		var attributes_ok: bool = true
		for attribute_id: String in detail.attribute_ids:
			if not definition.attribute_weights.has(attribute_id):
				attributes_ok = false
		_assert(attributes_ok, "Los atributos del detalle salen de la definición de la habilidad %s" % str(detail.attribute_ids))
		_assert(detail.can_train and detail.reason_key == "", "Una general desbloqueada se puede entrenar y no trae motivo")

	_vm.request_select_grid_skill("skill.combat.dodge")
	var technique: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_assert(technique != null and technique.technique and not technique.show_train and not technique.has_odds
			and not technique.can_train and technique.reason_key == "",
		"Una técnica (Esquiva): solo etiqueta y descripción, sin probabilidades ni Entrenar")

	_vm.request_select_grid_skill("skill.attack.heavy")
	var locked: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_assert(locked != null and locked.locked and not locked.has_odds and not locked.can_train and locked.show_train
			and locked.reason_key in [SkillTreeViewModel.REASON_TEACHER, SkillTreeViewModel.REASON_PREREQS],
		"Una bloqueada: sin probabilidades, Entrenar desactivado y con motivo %s" % (locked.reason_key if locked != null else "?"))

	_reasons.clear()
	_vm.request_train_selected_skill()
	_assert("error" in _reasons and not "training_done" in _reasons, "Entrenar una bloqueada emite «error», no «training_done»")
	_reasons.clear()
	_vm.request_select_grid_skill("skill.combat.dodge")
	_vm.request_train_selected_skill()
	_assert(_vm.error_message == "SKILL_TREE_ERROR_NO_PROGRESSION", "Entrenar una técnica se rechaza (sin progresión)")

	_vm.request_select_entity(MIRA)
	_assert(_vm.selected_detail() == null, "Al cambiar de personaje no queda detalle")


## El arreglo de core: el umbral anti-grinding usa el valor de QUIEN aprende, no el del jugador.
func _test_train_challenge_uses_trained_entity() -> void:
	print("\n-- Anti-grinding por entidad (core) --")
	var skill: String = "skill.general.jump"
	Characters.set_skill_value(PLAYER, skill, 80)
	Characters.set_skill_value(MIRA, skill, 25)
	var mira_result: Dictionary = SkillProgression.execute_learning_session(LearningSession.create(MIRA, skill, 30, "PRACTICE"))
	_assert(mira_result.get("reason", "") in ["improved", "roll_failed"],
		"Mira (25 %%) entrena con fuente 30 aunque el jugador tenga 80 %% (reason: %s)" % str(mira_result.get("reason", "")))

	Characters.set_skill_value(MIRA, skill, 80)
	var too_low: Dictionary = SkillProgression.execute_learning_session(LearningSession.create(MIRA, skill, 30, "PRACTICE"))
	_assert(too_low.get("reason", "") == "challenge_too_low",
		"Si es Mira quien tiene 80 %%, la fuente 30 sí es demasiado baja para ella (reason: %s)" % str(too_low.get("reason", "")))
	Characters.set_skill_value(MIRA, skill, 25)


func _test_train_from_window() -> void:
	print("\n-- Entrenar desde la ventana --")
	var skill: String = "skill.general.jump"
	Characters.set_skill_value(PLAYER, skill, 80)
	Characters.set_skill_value(MIRA, skill, 25)

	# Los valores se han puesto «por fuera»: se cambia de personaje y se vuelve para refrescar la rejilla.
	_vm.request_select_entity(PLAYER)
	_vm.request_select_entity(MIRA)
	_vm.request_select_grid_skill(skill)
	var detail: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_assert(detail != null and detail.can_train, "Mira puede entrenar una general (Entrenar activo)")

	_reasons.clear()
	_last_changed_ids.clear()
	_last_flash_ids.clear()
	var improved: bool = false
	var attempts: int = 0
	while attempts < 60 and not improved:
		attempts += 1
		_vm.request_train_selected_skill()
		improved = _vm.train_result != null and _vm.train_result.improved
	_assert(not "error" in _reasons, "Entrenar a Mira no da error %s" % str(_reasons))
	_assert(improved and "training_done" in _reasons, "Mira mejora tras %d intento(s) y se emite «training_done»" % attempts)
	_assert(Characters.get_skill_value(MIRA, skill) > 25 and Characters.get_skill_value(PLAYER, skill) == 80,
		"Sube el valor de Mira y el del jugador no se toca")
	_assert(_last_changed_ids == [skill], "grid_changed_ids = la habilidad entrenada %s" % str(_last_changed_ids))
	_assert(_last_flash_ids == [skill], "grid_flash_ids = la habilidad entrenada %s" % str(_last_flash_ids))
	var refreshed: SkillTreeViewModel.GridCell = _vm.grid_cell(skill)
	_assert(refreshed != null and refreshed.value == Characters.get_skill_value(MIRA, skill),
		"La celda se refresca con el valor nuevo")
	_assert(_vm.selected_detail().value == refreshed.value, "El detalle también")

	_vm.request_select_entity(PLAYER)
	_vm.request_select_grid_skill(skill)
	_reasons.clear()
	var player_improved: bool = false
	attempts = 0
	while attempts < 60 and not player_improved:
		attempts += 1
		_vm.request_train_selected_skill()
		player_improved = _vm.train_result != null and _vm.train_result.improved
	_assert(not "error" in _reasons, "Entrenar al jugador tampoco da error %s" % str(_reasons))


func _test_flash_rules() -> void:
	print("\n-- Destello --")
	var skill: String = "skill.general.jump"
	_vm.open(PLAYER)
	_assert(_flash_at_open.is_empty() and _vm.grid_flash_ids.is_empty(), "Abrir no destella")

	_vm.request_select_entity(MIRA)
	_assert(_vm.grid_flash_ids.is_empty(), "Cambiar de personaje no destella")
	_vm.request_select_entity(PLAYER)
	_assert(_vm.grid_flash_ids.is_empty(), "Volver al jugador no destella (aunque los valores difieran)")

	# El valor baja (p. ej. un efecto externo): se actualiza la celda pero no hay destello.
	_reasons.clear()
	_last_flash_ids = ["x"]
	var current: int = Characters.get_skill_value(PLAYER, skill)
	Characters.set_skill_value(PLAYER, skill, maxi(current - 5, 1))
	EventBus.skill_improved.emit(PLAYER, skill, current, maxi(current - 5, 1))
	_assert("grid_values" in _reasons and _last_flash_ids.is_empty(), "Un valor que baja no destella %s" % str(_last_flash_ids))

	# Mejora de otra entidad: no se refresca nada de lo mostrado.
	_reasons.clear()
	EventBus.skill_improved.emit(MIRA, skill, 25, 27)
	_assert(_reasons.is_empty(), "La mejora de otra entidad no emite nada %s" % str(_reasons))

	# Reabrir tras cambios hechos fuera: tampoco destella.
	_vm.request_close()
	Characters.set_skill_value(PLAYER, skill, 90)
	_vm.open(PLAYER)
	_assert(_flash_at_open.is_empty() and _vm.grid_flash_ids.is_empty(), "Reabrir tras una mejora previa no destella")


func _test_train_at_zero() -> void:
	print("\n-- Entrenar al 0 % --")
	var row: String = "skill.general.row"
	Characters.set_skill_value(PLAYER, row, 0)
	_vm.open(PLAYER)
	_vm.request_select_grid_skill(row)
	var detail: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_assert(detail != null and detail.value == 0 and detail.can_train,
		"Una habilidad al 0 % se puede entrenar")
	if detail != null:
		_assert(detail.has_odds and detail.odds_success == 0 and detail.odds_special == 0 and detail.odds_critical == 0,
			"Al 0 % las probabilidades son 0 sin error")

	_reasons.clear()
	var improved: bool = false
	var attempts: int = 0
	while attempts < 60 and not improved:
		attempts += 1
		_vm.request_train_selected_skill()
		improved = _vm.train_result != null and _vm.train_result.improved
	_assert(not "error" in _reasons and improved and Characters.get_skill_value(PLAYER, row) > 0,
		"Entrenar al 0 %% mejora la habilidad (intentos: %d) %s" % [attempts, str(_reasons)])
