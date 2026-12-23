extends Node

## Héroe de pruebas: player_new ya no trae valores (Spike 30b).
const ReferenceHero = preload("res://test/tools/reference_hero.gd")

## Spike 29 — técnicas nuevas. Una sección por «Acepta» de cada fase.
## Ejecutar: godot --headless --path . res://test/test_spike29_tecnicas.tscn
##
## 29a: Finta, Tiro certero y Tiro incapacitante (solo datos); fuera «Ataque a distancia»;
## las técnicas exigen su arma empuñada (el puño es solo para el ataque básico).
## 29b: Estocada precisa (ignora armadura y modifica el porcentaje, ambos por datos).
## 29c: Tiro rápido (varias tiradas, un solo resultado; disparos definidos en datos).

const PLAYER: String = "player"
const LIGHT: String = "skill.attack.light"
const FEINT: String = "skill.attack.feint"
const AIMED: String = "skill.attack.aimed_shot"
const CRIPPLING: String = "skill.attack.crippling_shot"
const THRUST: String = "skill.attack.precise_thrust"
const RAPID: String = "skill.attack.rapid_shot"
const BLEED: String = "skill.attack.bleeding_strike"
const RECKLESS: String = "skill.attack.reckless_strike"
const ROCK: String = "skill.attack.throw_rock"
const ONE_HANDED: String = "skill.weapon.one_handed"
const PROJECTILE: String = "skill.weapon.projectile"
const ENEMY: String = "s29_warrior"
const ENEMY_ATTACK: String = "skill.enemy.basic_attack"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _plan: Array = []          # técnica del jugador en cada ronda
var _damages: Array = []       # PV que pierde el enemigo en cada acción del jugador
var _weakened: Array = []      # ¿el enemigo atacaba debilitado? (uno por ataque)
var _rolled: Array = []        # valor contra el que tiró el jugador (uno por acción)


func _ready() -> void:
	print("\n=== Spike 29: técnicas nuevas ===")
	# M-2C A2 — esta escena prueba el daño de las técnicas, no el alcance: el alcance exigido se apaga solo aquí.
	var saved_roles: Array[String] = Combat.range_enforced_roles.duplicate()
	var no_roles: Array[String] = []
	Combat.range_enforced_roles = no_roles
	await get_tree().process_frame
	Characters.register_entity(PLAYER, "player_new")
	Resources.register_entity(PLAYER)
	Equipment.register_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	ReferenceHero.apply_skills(PLAYER)

	_test_29a_data()
	_test_29a_ranged_attack_removed()
	_test_29a_learning()
	_test_29a_weapon_required()
	_test_29a_hud_and_loadout()
	await _test_29a_rejected_before_cost()
	await _test_29a_feint_reaches_next_attack()
	await _test_29a_crippling_shot_weakens_two_attacks()
	_test_29b_data()
	_test_29b_percentage()
	_test_29b_armor()
	await _test_29b_real_combat()
	_test_29b_descriptions()
	_test_29c_data()
	_test_29c_estimate()
	await _test_29c_two_hits()
	await _test_29c_first_shot_kills()
	await _test_29c_mixed_and_fumble()
	_test_29c_combat_log()
	# La última: aplica la aventura y mete a Mira en el grupo.
	_test_29a_test_hero_gets_bow()

	await get_tree().create_timer(1.5).timeout
	Combat.range_enforced_roles = saved_roles
	print("\n=== Spike 29: %d OK, %d fallos ===" % [_passed, _failed])
	for description: String in _failures:
		print("  FAIL  %s" % description)
	get_tree().quit(0 if _failed == 0 else 1)


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  PASS  %s" % description)
	else:
		_failed += 1
		_failures.append(description)
		print("  FAIL  %s" % description)


func _equip(item_id: String) -> void:
	Equipment.unequip_slot(PLAYER, "weapon")
	if item_id == "":
		return
	if not Inventory.has_item(PLAYER, item_id):
		Inventory.add_item(PLAYER, item_id, 1)
	Equipment.equip_item(PLAYER, item_id)


func _effect(skill_id: String, type: String) -> Dictionary:
	for effect: Dictionary in Skills.get_skill_definition(skill_id).effects:
		if effect.get("type", "") == type:
			return effect
	return {}


# ============================================
# 29a
# ============================================

func _test_29a_data() -> void:
	print("\n-- 29a: datos, textos e iconos --")
	# [técnica, arma, daño, estamina, recarga, estado, valor, duración]
	var table: Array = [
		[FEINT, ONE_HANDED, 0.36, 10.0, 2.0, "vulnerable", 50.0, 2],
		[AIMED, PROJECTILE, 1.8, 20.0, 2.0, "", 0.0, 0],
		[CRIPPLING, PROJECTILE, 0.96, 15.0, 3.0, "weakened", 50.0, 3],
	]
	var generic_icon: Texture2D = CombatIcons.for_skill("skill.no_existe")
	for row: Array in table:
		var def: SkillDefinition = Skills.get_skill_definition(row[0])
		_assert(def != null and def.weapon_skill_id == row[1]
				and def.prerequisite_requirements == {row[1]: 30}
				and "attack" in def.tags, "%s: técnica de %s a 30" % [row[0], row[1]])
		var damage: Dictionary = _effect(row[0], "DAMAGE")
		_assert(is_equal_approx(float(damage.get("value", 0.0)), row[2])
				and is_equal_approx(def.get_cost("stamina"), row[3])
				and is_equal_approx(def.base_cooldown, row[4]),
			"%s: ×%.2f, %d de estamina, recarga %d" % [row[0], row[2], row[3], row[4]])
		var buff: Dictionary = _effect(row[0], "BUFF")
		_assert(String(buff.get("buff_type", "")) == row[5]
				and is_equal_approx(float(buff.get("value", 0.0)), row[6])
				and int(buff.get("duration", 0)) == row[7],
			"%s: estado «%s»" % [row[0], row[5]])
		_assert(tr(def.name_key) != def.name_key and tr(def.description_key) != def.description_key,
			"%s: tiene texto" % row[0])
		_assert(CombatIcons.for_skill(row[0]) != generic_icon, "%s: tiene icono propio" % row[0])


func _test_29a_ranged_attack_removed() -> void:
	print("\n-- 29a: fuera «Ataque a distancia» --")
	var old_id: String = "skill.attack.ranged"
	_assert(not ResourceLoader.exists("res://data/skills/combat/melee/attack_ranged.tres"),
		"Sin definición en el catálogo")
	_assert(not old_id in Characters.get_definition("player_base").skills, "Fuera de player_base")
	_assert(not old_id in FileAccess.get_file_as_string("res://data/ui/combat_icons.json"),
		"Fuera de combat_icons.json")
	_assert(tr("SKILL_ATTACK_RANGED_NAME") == "SKILL_ATTACK_RANGED_NAME", "Sin textos")


func _test_29a_learning() -> void:
	print("\n-- 29a: se aprenden con el arma a 30 y empiezan en arma − 10 --")
	for skill_id: String in [FEINT, AIMED, CRIPPLING]:
		_assert(Skills.has_skill(PLAYER, skill_id)
			and Characters.get_skill_value(PLAYER, skill_id) == 70, "%s: 70 (arma 80)" % skill_id)
	var probe: String = "s29_probe"
	Characters.register_entity(probe, "player_new")
	Characters.set_skill_value(probe, ONE_HANDED, 20)
	SkillMaterializer.register_kit(probe, [LIGHT, FEINT])
	_assert(not Skills.has_skill(probe, FEINT), "Con 1 mano al 20 no se aprende Finta")


func _test_29a_weapon_required() -> void:
	print("\n-- 29a: cada técnica, con su arma empuñada --")
	# [arma, técnicas de 1 mano, técnicas de Proyectil]
	for case: Array in [["", false, false], ["iron_sword", true, false], ["shortbow", false, true]]:
		_equip(case[0])
		var name: String = case[0] if case[0] != "" else "sin arma"
		for skill_id: String in [FEINT, BLEED, RECKLESS]:
			_assert((Combat.get_weapon_block_reason(PLAYER, skill_id) == "") == case[1],
				"%s: %s %s" % [name, skill_id, "permitida" if case[1] else "bloqueada"])
		for skill_id: String in [AIMED, CRIPPLING]:
			_assert((Combat.get_weapon_block_reason(PLAYER, skill_id) == "") == case[2],
				"%s: %s %s" % [name, skill_id, "permitida" if case[2] else "bloqueada"])
		_assert(Combat.get_weapon_block_reason(PLAYER, LIGHT) == ""
				and Combat.get_weapon_block_reason(PLAYER, ROCK) == "",
			"%s: Ataque ligero y Lanzar piedra siempre" % name)


func _test_29a_hud_and_loadout() -> void:
	print("\n-- 29a: HUD y Loadout explican el motivo --")
	var state: CharacterState = Characters.get_character_state(PLAYER)
	state.loadout.clear_slot("attack_1")
	state.loadout.clear_slot("attack_2")
	state.loadout.clear_slot("attack_3")
	state.loadout.assign_skill("attack_2", FEINT)
	state.loadout.assign_skill("attack_3", AIMED)
	for case: Array in [["", true, true], ["iron_sword", false, true], ["shortbow", true, false]]:
		_equip(case[0])
		var name: String = case[0] if case[0] != "" else "sin arma"
		var vm := LoadoutViewModel.new()
		add_child(vm)
		vm.open(PLAYER)
		_assert(vm.slots["attack_2"].weapon_missing == case[1]
				and vm.slots["attack_3"].weapon_missing == case[2], "Loadout %s" % name)
		vm.free()
		var hud := CombatHudViewModel.new()
		add_child(hud)
		hud._refresh_slots()
		var reasons: Dictionary = {}
		for data: CombatHudViewModel.ActionSlotData in hud.action_slots:
			reasons[data.slot_id] = data.reason_key
		_assert((reasons.get("attack_2") == "COMBAT_REASON_WEAPON") == case[1]
				and (reasons.get("attack_3") == "COMBAT_REASON_WEAPON") == case[2], "HUD %s" % name)
		hud.free()


func _test_29a_rejected_before_cost() -> void:
	print("\n-- 29a: sin arma, Golpe sangrante no se puede usar --")
	_equip("")
	_plan = [BLEED]
	var failures: Array = []
	var listener := func(_actor: String, reason: String, _request_id: int) -> void:
		failures.append(reason)
	EventBus.combat_action_failed.connect(listener)
	Resources.restore_resource(PLAYER, "stamina")
	var before: float = Resources.get_resource_amount(PLAYER, "stamina")
	await _run_combat(1)
	EventBus.combat_action_failed.disconnect(listener)
	_assert(failures == ["WRONG_WEAPON"], "Rechazada con WRONG_WEAPON")
	_assert(_damages.is_empty()
		and is_equal_approx(Resources.get_resource_amount(PLAYER, "stamina"), before),
		"No se cobra ni hace daño")


func _test_29a_feint_reaches_next_attack() -> void:
	print("\n-- 29a: el efecto de Finta llega al siguiente ataque, y solo a ese turno --")
	_equip("iron_sword")
	_plan = [FEINT, LIGHT, LIGHT]
	await _run_combat(3)
	var normal: float = Combat._skill_raw_damage(PLAYER, Skills.get_skill_definition(LIGHT),
		SkillRoller.RollResult.SUCCESS)
	_assert(_damages.size() == 3, "Tres acciones resueltas")
	if _damages.size() == 3:
		_assert(is_equal_approx(_damages[1], normal * 1.5),
			"Ronda 2: el Ataque ligero hace +50 %% (%.1f)" % _damages[1])
		_assert(is_equal_approx(_damages[2], normal), "Ronda 3: vuelve a la normalidad")


func _test_29a_crippling_shot_weakens_two_attacks() -> void:
	print("\n-- 29a: Tiro incapacitante debilita dos ataques enemigos --")
	_equip("shortbow")
	_plan = [CRIPPLING, LIGHT, LIGHT]
	await _run_combat(3)
	_assert(_weakened == [true, true, false], "Ataques debilitados: %s" % str(_weakened))


func _test_29a_test_hero_gets_bow() -> void:
	print("\n-- 30b: la aventura ya no da equipo al protagonista --")
	var data: Dictionary = AdventureStarter.read_adventure("telmori")
	_assert(not (data.get("starting_gear", {}) as Dictionary).has(PLAYER)
		and not (data.get("starting_items", {}) as Dictionary).has(PLAYER), "Sin equipo ni objetos para el jugador")
	_assert(not (data.get("starting_gear", {}).get("companion_mira", []) as Array).is_empty(), "Mira conserva su equipo")


# ============================================
# 29b
# ============================================

func _test_29b_data() -> void:
	print("\n-- 29b: datos de Estocada precisa --")
	var def: SkillDefinition = Skills.get_skill_definition(THRUST)
	_assert(def != null and def.weapon_skill_id == ONE_HANDED
		and def.prerequisite_requirements == {ONE_HANDED: 30}, "Técnica de 1 mano a 30")
	var damage: Dictionary = _effect(THRUST, "DAMAGE")
	_assert(is_equal_approx(float(damage.value), 1.8) and is_equal_approx(def.get_cost("stamina"), 15.0)
		and is_equal_approx(def.base_cooldown, 2.0), "×1,80, 15 de estamina, recarga 2")
	_assert(is_equal_approx(float(damage.ignore_armor), 3.0)
		and is_equal_approx(def.roll_value_modifier, 0.75), "Ignora 3 y tira al 75 %, por datos")
	_assert(def.duplicate_definition().roll_value_modifier == def.roll_value_modifier
		and def.duplicate_definition().weapon_skill_id == ONE_HANDED, "La copia conserva los campos")
	_assert(tr(def.name_key) != def.name_key and tr(def.description_key) != def.description_key
		and CombatIcons.for_skill(THRUST) != CombatIcons.for_skill("skill.no_existe"), "Texto e icono")


func _test_29b_percentage() -> void:
	print("\n-- 29b: el porcentaje mostrado es el que se tira --")
	var def: SkillDefinition = Skills.get_skill_definition(THRUST)
	_equip("iron_sword")
	_assert(Characters.get_skill_value(PLAYER, THRUST) == 70, "La habilidad vale 70")
	_assert(def.get_roll_value(20) == 15 and def.get_roll_value(70) == 53, "20 → 15 y 70 → 53")
	_assert(Combat.get_grade_probabilities(PLAYER, THRUST) == SkillRoller.get_grade_probabilities(53),
		"Probabilidades de combate (tirada e IA) sobre 53")
	_assert(is_equal_approx(Combat.estimate_damage(PLAYER, PLAYER, THRUST).success_chance,
		SkillRoller.get_success_chance(53)), "Estimación de la IA sobre 53")
	_assert(Combat.get_grade_probabilities(PLAYER, FEINT)
			== SkillRoller.get_grade_probabilities(Characters.get_skill_value(PLAYER, FEINT)),
		"Las demás no cambian")
	Combat.apply_buff(PLAYER, {"buff_type": "precision_up", "value": 10.0, "expires_on": "use"})
	_assert(Combat.get_grade_probabilities(PLAYER, THRUST) == SkillRoller.get_grade_probabilities(63),
		"precision_up se suma después: 63")
	Combat.consume_buff(PLAYER, "precision_up")

	var vm := SkillTreeViewModel.new()
	add_child(vm)
	vm.open(PLAYER)
	var detail: SkillTreeViewModel.SkillDetail = vm.detail_for(THRUST)
	var odds: Dictionary = SkillRoller.get_grade_probabilities(53)
	_assert(detail != null and detail.value == 70 and detail.modified_roll_value == 53,
		"Ventana: vale 70, tira al 53")
	if detail != null:
		_assert(detail.odds_success == roundi(odds[SkillRoller.RollResult.SUCCESS] * 100.0)
			and detail.odds_special == roundi(odds[SkillRoller.RollResult.SPECIAL] * 100.0)
			and detail.odds_critical == roundi(odds[SkillRoller.RollResult.CRITICAL] * 100.0),
			"Ventana: probabilidades sobre 53")
		_assert(vm.detail_for(FEINT).modified_roll_value == -1, "Ventana: Finta sin aviso")
	vm.free()
	_assert(tr("SKILL_TREE_DETAIL_ODDS_MODIFIED") % 53 != "SKILL_TREE_DETAIL_ODDS_MODIFIED",
		"Texto del aviso: %s" % (tr("SKILL_TREE_DETAIL_ODDS_MODIFIED") % 53))


## Enemigo de pruebas con 3 de armadura (ninguno del juego tiene).
func _armored_enemy() -> String:
	var id: String = "s29_armored"
	if not Characters.has_entity(id):
		Characters.register_entity(id, "telmori_warrior_base")
		Resources.register_entity(id)
		var armor := ModifierDefinition.new()
		armor.target = "attribute.armor_rating"
		armor.value = 3.0
		armor.condition = "equipped"
		Characters.add_equipped_modifier(id, armor)
	Resources.restore_resource(id, "health")
	return id


func _test_29b_armor() -> void:
	print("\n-- 29b: contra armadura 3 no se resta --")
	_equip("iron_sword")
	var armored: String = _armored_enemy()
	_assert(is_equal_approx(AttributeResolver.resolve(armored, "armor_rating", {}), 3.0),
		"El enemigo de pruebas tiene armadura 3")
	for case: Array in [[THRUST, 0.0], [LIGHT, 3.0]]:
		var def: SkillDefinition = Skills.get_skill_definition(case[0])
		var raw: float = Combat._skill_raw_damage(PLAYER, def, SkillRoller.RollResult.SUCCESS)
		var max_raw: float = Combat._skill_raw_damage(PLAYER, def, SkillRoller.RollResult.CRITICAL)
		var estimate: Dictionary = Combat.estimate_damage(PLAYER, armored, case[0])
		_assert(is_equal_approx(estimate.max_hit, max_raw - case[1]),
			"%s: la estimación resta %d (%.1f de %.1f)" % [case[0], case[1], estimate.max_hit, max_raw])
		Resources.restore_resource(armored, "health")
		var hit: Dictionary = Combat._apply_damage(armored, raw, false, PLAYER,
			Combat._skill_armor_ignore(def))
		_assert(is_equal_approx(hit.damage, raw - case[1]),
			"%s: el golpe resta %d (%.1f de %.1f)" % [case[0], case[1], hit.damage, raw])


func _test_29b_real_combat() -> void:
	print("\n-- 29b: combate real --")
	_equip("iron_sword")
	_plan = [THRUST]
	await _run_combat(1)
	_assert(_rolled == [53], "Se tira contra 53: %s" % str(_rolled))
	var def: SkillDefinition = Skills.get_skill_definition(THRUST)
	var raw: float = Combat._skill_raw_damage(PLAYER, def, SkillRoller.RollResult.SUCCESS)
	_assert(_damages.size() == 1 and is_equal_approx(_damages[0], raw),
		"Daño %s (esperado %.1f)" % [str(_damages), raw])


# Las descripciones con porcentaje deben seguir a los datos si se rebalancea.
func _test_29b_descriptions() -> void:
	print("\n-- 29b: la descripción dice el porcentaje de los datos --")
	var previous: String = TranslationServer.get_locale()
	for skill_id: String in [THRUST, RAPID]:
		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		var percent: int = roundi(def.roll_value_modifier * 100.0)
		for case: Array in [["es", "%d %%" % percent], ["en", "%d%%" % percent]]:
			TranslationServer.set_locale(case[0])
			_assert(case[1] in tr(def.description_key), "%s (%s): dice %s" % [skill_id, case[0], case[1]])
	TranslationServer.set_locale(previous)


# ============================================
# 29c
# ============================================

func _test_29c_data() -> void:
	print("\n-- 29c: datos --")
	_equip("shortbow")
	var def: SkillDefinition = Skills.get_skill_definition(RAPID)
	var damage: Dictionary = _effect(RAPID, "DAMAGE")
	_assert(def != null and def.weapon_skill_id == PROJECTILE
		and def.prerequisite_requirements == {PROJECTILE: 30}, "Técnica de proyectil a 30")
	_assert(Combat._skill_hit_count(def) == 2 and int(damage.get("hits", 0)) == 2, "2 disparos, en datos")
	_assert(is_equal_approx(float(damage.value), 1.2) and is_equal_approx(def.get_cost("stamina"), 20.0)
		and is_equal_approx(def.base_cooldown, 2.0) and is_equal_approx(def.roll_value_modifier, 0.75),
		"×1,2, 20 de estamina, recarga 2, tira al 75 %")
	_assert(Combat._skill_hit_count(Skills.get_skill_definition(AIMED)) == 1, "Las demás tiran una vez")
	_assert(tr(def.name_key) != def.name_key, "Tiene texto")
	_assert(CombatIcons.for_skill(RAPID) != CombatIcons.for_skill("skill.no_existe"), "Tiene icono propio")
	_assert(Characters.get_skill_value(PLAYER, RAPID) > 0, "El héroe de pruebas la tiene")
	_equip("iron_sword")
	_assert(Combat.get_weapon_block_reason(PLAYER, RAPID) != "", "Con espada queda bloqueada")


func _test_29c_estimate() -> void:
	print("\n-- 29c: estimación y armadura por disparo --")
	_equip("shortbow")
	var def: SkillDefinition = Skills.get_skill_definition(RAPID)
	var armored: String = _armored_enemy()
	var value: int = def.get_roll_value(Characters.get_skill_value(PLAYER, RAPID))
	var p: float = SkillRoller.get_success_chance(value)
	var estimate: Dictionary = Combat.estimate_damage(PLAYER, armored, RAPID)
	_assert(is_equal_approx(estimate.success_chance, 1.0 - pow(1.0 - p, 2)),
		"Acierto = alguno de los dos: %.3f" % estimate.success_chance)
	var max_raw: float = Combat._skill_raw_damage(PLAYER, def, SkillRoller.RollResult.CRITICAL)
	_assert(is_equal_approx(estimate.max_hit, 2.0 * (max_raw - 3.0)),
		"Máximo: dos golpes, restando armadura en cada uno (%.1f)" % estimate.max_hit)
	var expected: float = 0.0
	var odds: Dictionary = SkillRoller.get_grade_probabilities(value)
	for grade: int in Combat.HIT_GRADES:
		expected += odds[grade] * maxf(1.0, Combat._skill_raw_damage(PLAYER, def, grade) - 3.0)
	_assert(is_equal_approx(estimate.expected_damage, 2.0 * expected),
		"Daño esperado de dos disparos: %.2f" % estimate.expected_damage)


## Una acción de Tiro rápido resuelta por Combat (sin turnos), con la tirada fijada.
## `value` 0 = fallan siempre (salvo suerte: se busca semilla); guaranteed = aciertan.
func _shoot(guaranteed: bool, enemy_hp: float) -> Dictionary:
	var out: Dictionary = {"executed": [], "completed": 0, "stamina": 0.0, "hp_lost": 0.0, "deaths": 0}
	var on_executed := func(_a: String, _s: String, _t: String, result: Dictionary) -> void:
		out.executed.append(result)
	var on_completed := func(_result: Dictionary) -> void:
		out.completed += 1
	var on_died := func(entity_id: String) -> void:
		if entity_id == ENEMY:
			out.deaths += 1
	EventBus.combat_action_executed.connect(on_executed)
	EventBus.combat_action_completed.connect(on_completed)
	EventBus.character_died.connect(on_died)
	Resources.restore_resource(ENEMY, "health")
	Resources.set_resource(ENEMY, "health", enemy_hp if enemy_hp > 0.0
		else Resources.get_resource_amount(ENEMY, "health"))
	Resources.restore_resource(PLAYER, "stamina")
	Skills.get_skill_instance(PLAYER, RAPID).current_cooldown = 0.0
	var hp: float = Resources.get_resource_amount(ENEMY, "health")
	var stamina: float = Resources.get_resource_amount(PLAYER, "stamina")
	if guaranteed:
		Combat.apply_buff(PLAYER, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	# Sin turnos: se llama a Combat como lo hace GameLoop al resolver la acción.
	Combat._on_execute_combat_action({
		"actor": PLAYER, "skill_id": RAPID, "target": ENEMY,
		"request_id": Combat.next_request_id(),
	})
	for i in 5:
		await get_tree().process_frame
	out.stamina = stamina - Resources.get_resource_amount(PLAYER, "stamina")
	out.hp_lost = hp - Resources.get_resource_amount(ENEMY, "health")
	out["cooldown"] = Skills.get_skill_instance(PLAYER, RAPID).current_cooldown
	EventBus.combat_action_executed.disconnect(on_executed)
	EventBus.combat_action_completed.disconnect(on_completed)
	EventBus.character_died.disconnect(on_died)
	return out


func _test_29c_two_hits() -> void:
	print("\n-- 29c: dos tiradas, daño sumado, un turno --")
	_equip("shortbow")
	var def: SkillDefinition = Skills.get_skill_definition(RAPID)
	var raw: float = Combat._skill_raw_damage(PLAYER, def, SkillRoller.RollResult.SUCCESS)
	# Antes del combate: al acabar, la habilidad puede mejorar.
	var value: int = def.get_roll_value(Characters.get_skill_value(PLAYER, RAPID))
	_plan = [RAPID]
	await _run_combat(1)
	_assert(_rolled == [value], "Una sola acción resuelta, contra %d: %s" % [value, str(_rolled)])
	_assert(_damages.size() == 1, "El turno pasa una vez al enemigo (%d)" % _damages.size())
	_assert(_damages.size() == 1 and is_equal_approx(_damages[0], 2.0 * raw),
		"Daño %s (esperado %.1f)" % [str(_damages), 2.0 * raw])


func _test_29c_first_shot_kills() -> void:
	print("\n-- 29c: el primer disparo mata --")
	_equip("shortbow")
	var out: Dictionary = await _shoot(true, 1.0)
	_assert(out.executed.size() == 1 and out.completed == 1, "Un solo resultado de acción")
	_assert(out.executed.size() == 1 and out.executed[0].shots.size() == 1, "No se tira el segundo")
	_assert(out.deaths == 1, "El objetivo muere una vez")
	_assert(is_equal_approx(out.stamina, 20.0), "Coste cobrado una vez (%.0f)" % out.stamina)


func _test_29c_mixed_and_fumble() -> void:
	print("\n-- 29c: mezcla de acierto y fallo, pifia --")
	_equip("shortbow")
	var def: SkillDefinition = Skills.get_skill_definition(RAPID)
	var value: int = def.get_roll_value(Characters.get_skill_value(PLAYER, RAPID))
	for wanted: String in ["mezcla", "pifia sin acierto"]:
		var found: int = -1
		for candidate in 20000:
			seed(candidate)
			var first = SkillRoller.roll_skill(value)
			var second = SkillRoller.roll_skill(value)
			var fumble: bool = (first.result == SkillRoller.RollResult.FUMBLE
				or second.result == SkillRoller.RollResult.FUMBLE)
			if wanted == "mezcla" and first.success != second.success:
				found = candidate
			elif wanted == "pifia sin acierto" and fumble and not first.success and not second.success:
				found = candidate
			if found >= 0:
				break
		_assert(found >= 0, "Hay semilla para «%s»" % wanted)
		seed(found)
		var out: Dictionary = await _shoot(false, 0.0)
		_assert(out.executed.size() == 1 and out.completed == 1, "%s: un solo resultado" % wanted)
		if out.executed.size() != 1:
			continue
		var result: Dictionary = out.executed[0]
		_assert(result.shots.size() == 2, "%s: dos tiradas" % wanted)
		_assert(is_equal_approx(out.stamina, 20.0) and out.cooldown > 0.0, "%s: coste y recarga una vez" % wanted)
		if wanted == "mezcla":
			var good: Dictionary = result.shots[0] if result.shots[0].success else result.shots[1]
			_assert(result.success and result.hits.size() == 1 and not result.get("fumble", false),
				"mezcla: cuenta como acierto con un golpe")
			_assert(is_equal_approx(out.hp_lost, float(good.hits[0].damage)) and out.hp_lost > 0.0,
				"mezcla: solo daña el acertado (%.1f)" % out.hp_lost)
		else:
			_assert(not result.success and result.fumble and out.hp_lost == 0.0,
				"pifia: sin acierto, marcada como pifia y sin daño")
	randomize()


func _test_29c_combat_log() -> void:
	print("\n-- 29c: registro de combate --")
	var vm := CombatArenaViewModel.new()
	add_child(vm)
	var hit := {"success": true, "damage": 16.8, "roll_result": {"result": SkillRoller.RollResult.SUCCESS},
		"hits": [{"target": ENEMY, "damage": 16.8, "evaded": false}]}
	var miss := {"success": false, "damage": 0, "roll_result": {"result": SkillRoller.RollResult.FAILURE}}
	vm._on_combat_action_executed(PLAYER, RAPID, ENEMY,
		{"roll_result": hit.roll_result, "shots": [hit, miss]})
	_assert(vm.log_entries.size() == 2, "Una línea por disparo (%d)" % vm.log_entries.size())
	if vm.log_entries.size() == 2:
		_assert(vm.log_entries[0].grade == SkillRoller.RollResult.SUCCESS
			and vm.log_entries[1].grade == SkillRoller.RollResult.FAILURE, "Cada una con su resultado")
	vm.free()


# ============================================
# Combate real (GameLoop), sin escena
# ============================================

## Juega `rounds` rondas: el jugador usa _plan[ronda] y el enemigo su ataque básico.
func _run_combat(rounds: int) -> void:
	_damages = []
	_weakened = []
	_rolled = []
	var on_executed := func(actor: String, _skill: String, _target: String, result: Dictionary) -> void:
		if actor == PLAYER and result.has("roll_result"):
			_rolled.append(int(result.roll_result.skill_value))
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	var on_ended := Callable(SceneOrchestrator, "_on_combat_ended")
	if EventBus.game_state_changed.is_connected(on_state):
		EventBus.game_state_changed.disconnect(on_state)
	if EventBus.combat_ended.is_connected(on_ended):
		EventBus.combat_ended.disconnect(on_ended)

	if not Characters.has_entity(ENEMY):
		Characters.register_entity(ENEMY, "telmori_warrior_base")
		Resources.register_entity(ENEMY)
		Skills.register_entity_skills(ENEMY, Characters.get_definition("telmori_warrior_base").skills)
	Resources.restore_resource(ENEMY, "health")
	Resources.restore_resource(PLAYER, "health")

	var turn: Array[int] = [0]
	var on_phase := func(phase: int) -> void:
		if phase == GameLoopSystem.TurnPhase.PLAYER_ACTION_SELECT:
			if turn[0] >= _plan.size():
				return
			var skill_id: String = _plan[turn[0]]
			turn[0] += 1
			_act.call_deferred(PLAYER, skill_id, ENEMY)
		elif phase == GameLoopSystem.TurnPhase.ENEMY_ACTION_RESOLVE:
			# `result.damage` es el daño antes de mitigar; se mide lo que pierde en PV.
			var state: ResourceState = Resources.get_resource_state(ENEMY, "health")
			_damages.append(state.max_effective - state.current)
			_act.call_deferred(ENEMY, ENEMY_ATTACK, PLAYER)
	var on_start := func(action: Dictionary) -> void:
		if action.get("actor", "") == ENEMY:
			_weakened.append(Combat.has_buff(ENEMY, "weakened"))
	EventBus.turn_phase_changed.connect(on_phase)
	EventBus.combat_action_executed.connect(on_executed)
	EventBus.combat_action_started.connect(on_start)

	var scale: float = GameLoop.presentation_time_scale
	GameLoop.presentation_time_scale = 0.0
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	var enemies: Array[String] = [ENEMY]
	GameLoop.start_combat(enemies)
	var frames: int = 0
	while frames < 600 and GameLoop.round_number <= rounds:
		await get_tree().process_frame
		frames += 1
	EventBus.turn_phase_changed.disconnect(on_phase)
	EventBus.combat_action_executed.disconnect(on_executed)
	EventBus.combat_action_started.disconnect(on_start)
	if GameLoop.is_in_combat():
		GameLoop.end_combat("victory")
	for i in 10:
		await get_tree().process_frame
	GameLoop.presentation_time_scale = scale
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU


func _act(actor: String, skill_id: String, target: String) -> void:
	if actor == PLAYER:
		Resources.restore_resource(PLAYER, "stamina")
		if skill_id == BLEED:
			Resources.set_resource(PLAYER, "stamina", 51.0)
		# Siempre acierta, para comparar daños.
		Combat.apply_buff(PLAYER, {"buff_type": "guaranteed_hit", "expires_on": "use"})
	Resources.restore_resource(target, "health")
	EventBus.combat_action_requested.emit({
		"actor": actor, "skill_id": skill_id, "target": target,
		"request_id": Combat.next_request_id(),
	})
