extends Node

## Héroe de pruebas: player_new ya no trae valores (Spike 30b).
const ReferenceHero = preload("res://test/tools/reference_hero.gd")

## Spike 28 — habilidades de arma. Una sección por «Acepta» de cada fase.
## Ejecutar: godot --headless --path . res://test/test_spike28_armas.tscn
##
## 28a (progresión): sin regla de los 3 fallos; Entrenar gratis solo en desarrollo.
## 28b (datos y tirada): el Ataque ligero tira la habilidad del arma equipada.
## 28c (objetos y daño): daño del personaje + daño del arma; dos manos y escudo no conviven.
## 28d (dominio y técnicas): arma a 30 para aprender; solo con su arma; el acierto avisa al arma.

const PLAYER: String = "player"
const SKILL: String = "skill.attack.light"
const GENERAL: String = "skill.general.jump"
const ONE_HANDED: String = "skill.weapon.one_handed"
const TWO_HANDED: String = "skill.weapon.two_handed"
const PROJECTILE: String = "skill.weapon.projectile"
const THROW: String = "skill.general.throw"
const WEAPON_SKILLS: Array[String] = [ONE_HANDED, TWO_HANDED, PROJECTILE]
const ENEMY: String = "s28_warrior"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _attempts: Array[String] = []   # habilidades con tirada de mejora al cerrar el combate


func _ready() -> void:
	print("\n=== Spike 28: habilidades de arma ===")
	await get_tree().process_frame
	Characters.register_entity(PLAYER, "player_new")
	Resources.register_entity(PLAYER)
	ReferenceHero.apply_values(PLAYER)
	Skills.register_entity_skills(PLAYER, ReferenceHero.skills())
	SkillMaterializer.materialize(PLAYER)
	EventBus.skill_improvement_attempted.connect(_on_attempt)

	_test_28a_one_success_four_failures()
	_test_28a_failures_before_success()
	_test_28a_no_success_no_mark()
	_test_28a_free_training_only_in_development()
	_test_28b_weapon_skills()
	_test_28b_roll_follows_weapon()
	_test_28b_enemy_unchanged()
	_test_28b_real_attack_improves_weapon_skill()
	_test_28c_damage_follows_weapon()
	_test_28c_two_handed_and_shield()
	_test_28c_full_inventory()
	_test_28c_item_detail()
	_test_28d_learning_threshold()
	_test_28d_kit()
	_test_28d_book_value()
	_test_28d_weapon_required()
	_test_28d_hud_and_loadout()
	_test_28d_hit_improves_weapon()
	_test_28e_areas_and_texts()
	_test_28e_save_and_load()

	# El editor recorta la salida si llega demasiado texto por segundo: se espera a que
	# se vacíe para que el resumen y los fallos se vean siempre.
	await get_tree().create_timer(1.5).timeout
	print("\n=== Spike 28: %d OK, %d fallos ===" % [_passed, _failed])
	for description: String in _failures:
		print("  FAIL  %s" % description)
	get_tree().quit(0 if _failed == 0 else 1)


func _on_attempt(entity_id: String, skill_id: String, _roll: int, _threshold: int) -> void:
	if entity_id == PLAYER:
		_attempts.append(skill_id)


func _assert(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  PASS  %s" % description)
	else:
		_failed += 1
		_failures.append(description)
		print("  FAIL  %s" % description)


## Un combate con esos resultados para SKILL. Devuelve [marcada antes de cerrar, hubo tirada].
func _fight(outcomes: Array) -> Array:
	_attempts.clear()
	EventBus.combat_started.emit(["enemy_1"])
	for outcome: String in outcomes:
		SkillProgression.notify_skill_outcome(PLAYER, SKILL, outcome)
	var marked: bool = Skills.get_skill_instance(PLAYER, SKILL).can_attempt_improvement()
	EventBus.combat_ended.emit("victory")
	return [marked, SKILL in _attempts]


func _test_28a_one_success_four_failures() -> void:
	print("\n-- 28a: un acierto y cuatro fallos --")
	var result: Array = _fight(["success", "failure", "failure", "failure", "failure"])
	_assert(result[0], "La marca se conserva")
	_assert(result[1], "Al terminar el combate hay tirada de mejora")


func _test_28a_failures_before_success() -> void:
	print("\n-- 28a: cuatro fallos y después un acierto --")
	var result: Array = _fight(["failure", "failure", "failure", "failure", "success"])
	_assert(result[0] and result[1], "El acierto tardío también marca y da tirada")


func _test_28a_no_success_no_mark() -> void:
	print("\n-- 28a: sin aciertos --")
	var result: Array = _fight(["failure", "partial", "failure", "failure", "failure"])
	_assert(not result[0], "No hay marca")
	_assert(not result[1], "No hay tirada de mejora")


func _test_28a_free_training_only_in_development() -> void:
	print("\n-- 28a: Entrenar gratis solo en desarrollo --")
	var vm := SkillTreeViewModel.new()
	add_child(vm)
	var reasons: Array[String] = []
	vm.changed.connect(func(reason: String) -> void: reasons.append(reason))

	_assert(vm.free_training_enabled == OS.has_feature("editor"),
		"El interruptor sale de la característica «editor»")

	for enabled: bool in [true, false]:
		vm.free_training_enabled = enabled
		Characters.set_skill_value(PLAYER, GENERAL, 0)
		vm.open(PLAYER)
		vm.request_select_grid_skill(GENERAL)
		var detail: SkillTreeViewModel.SkillDetail = vm.selected_detail()
		if enabled:
			_assert(detail.show_train and detail.can_train, "En desarrollo hay botón Entrenar activo")
		else:
			_assert(not detail.show_train and not detail.can_train, "Exportado: no hay botón Entrenar")
			_assert(detail.reason_key == "",
				"Exportado: una habilidad entrenable no muestra motivo de bloqueo (%s)" % detail.reason_key)
			reasons.clear()
			for i in range(40):
				vm.request_train_selected_skill()
			_assert(reasons.is_empty() and Characters.get_skill_value(PLAYER, GENERAL) == 0,
				"Exportado: pedir el entrenamiento no hace nada")
	vm.queue_free()


# ============================================
# 28b — datos y tirada
# ============================================

func _test_28b_weapon_skills() -> void:
	print("\n-- 28b: las tres habilidades de arma --")
	var weights: Dictionary = {ONE_HANDED: "dexterity", TWO_HANDED: "strength", PROJECTILE: "dexterity"}
	var generic_icon: Texture2D = CombatIcons.for_skill("skill.no_existe")
	for skill_id: String in WEAPON_SKILLS:
		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		_assert(def != null and def.base_success_rate == 10 and def.mode != "COMBAT"
			and def.attribute_weights.keys() == [weights[skill_id]],
			"%s: base 10, no COMBAT, pesa %s" % [skill_id, weights[skill_id]])
		_assert(skill_id in SkillMaterializer.get_general_skill_ids()
			and Skills.has_skill(PLAYER, skill_id), "%s: materializada en el jugador" % skill_id)
		_assert(tr(def.name_key) != def.name_key and tr(def.description_key) != def.description_key,
			"%s: tiene texto" % skill_id)
		_assert(CombatIcons.for_skill(skill_id) != generic_icon, "%s: tiene icono propio" % skill_id)
	_assert(Characters.get_skill_value(PLAYER, ONE_HANDED) == 80
		and Characters.get_skill_value(PLAYER, TWO_HANDED) == 60
		and Characters.get_skill_value(PLAYER, PROJECTILE) == 80, "héroe de referencia: 80 / 60 / 80")
	var mira: CharacterDefinition = Characters.get_definition("companion_mira")
	_assert(mira.starting_skill_values.get(ONE_HANDED) == mira.starting_skill_values.get(SKILL),
		"Mira: 1 mano igual a su Ataque ligero")


func _equip(item_id: String) -> void:
	Equipment.unequip_slot(PLAYER, "weapon")
	if item_id == "":
		return
	Inventory.add_item(PLAYER, item_id, 1)
	_assert(Equipment.equip_item(PLAYER, item_id), "Se equipa %s" % item_id)


func _test_28b_roll_follows_weapon() -> void:
	print("\n-- 28b: cambiar de arma cambia la tirada --")
	Equipment.register_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	# Valores distintos entre sí para que se vea cuál se usa.
	var values: Dictionary = {ONE_HANDED: 70, TWO_HANDED: 40, PROJECTILE: 55, THROW: 33, SKILL: 12}
	for skill_id: String in values:
		Characters.set_skill_value(PLAYER, skill_id, values[skill_id])

	var cases: Array = [
		["", ONE_HANDED], ["iron_sword", ONE_HANDED], ["steel_sword", ONE_HANDED],
		["enchanted_spear", ONE_HANDED], ["great_axe", TWO_HANDED],
		["shortbow", PROJECTILE], ["javelin", THROW],
	]
	for case: Array in cases:
		_equip(case[0])
		var rolled: String = Combat.get_roll_skill_id(PLAYER, SKILL)
		var chance: float = Combat.get_success_chance(PLAYER, SKILL)
		var expected: float = SkillRoller.get_success_chance(values[case[1]])
		_assert(rolled == case[1] and is_equal_approx(chance, expected),
			"%s: tira %s al %d%%" % [case[0] if case[0] != "" else "sin arma", case[1], values[case[1]]])

	_equip("iron_sword")
	_assert(Combat.get_roll_skill_id(PLAYER, "skill.attack.heavy") == "skill.attack.heavy",
		"Una técnica sigue tirando su propio valor")


func _test_28b_enemy_unchanged() -> void:
	print("\n-- 28b: un enemigo tira como antes --")
	Characters.register_entity(ENEMY, "telmori_warrior_base")
	Resources.register_entity(ENEMY)
	var kit: Array[String] = Characters.get_definition("telmori_warrior_base").skills.duplicate()
	kit.append(SKILL)
	Skills.register_entity_skills(ENEMY, kit)
	Characters.set_skill_value(ENEMY, SKILL, 45)
	_assert(Combat.get_roll_skill_id(ENEMY, SKILL) == SKILL,
		"Sin valor en la habilidad de arma, usa el suyo")
	_assert(is_equal_approx(Combat.get_success_chance(ENEMY, SKILL),
		SkillRoller.get_success_chance(45)), "Probabilidad del enemigo: su 45 %")
	_assert(Combat.get_roll_skill_id(ENEMY, "skill.enemy.basic_attack") == "skill.enemy.basic_attack",
		"Su ataque propio no mira el arma")


func _test_28b_real_attack_improves_weapon_skill() -> void:
	print("\n-- 28b: un ataque de verdad mejora la habilidad del arma --")
	_equip("iron_sword")
	Characters.set_skill_value(PLAYER, ONE_HANDED, 100)
	Resources.restore_resource(PLAYER, "stamina")
	var participants: Array[String] = [PLAYER, ENEMY]
	GameLoop.participants = participants
	var order: Array[String] = [ENEMY]
	GameLoop.turn_order = order
	EventBus.combat_started.emit([ENEMY])
	SkillRoller.set_seed(28)
	var results: Array = []
	var listener := func(_actor: String, _skill: String, _target: String, result: Dictionary) -> void:
		results.append(result)
	EventBus.combat_action_executed.connect(listener)
	EventBus.execute_combat_action.emit({
		"actor": PLAYER, "skill_id": SKILL, "target": ENEMY,
		"request_id": Combat.next_request_id(),
	})
	SkillRoller.reset_rng()
	EventBus.combat_action_executed.disconnect(listener)
	_assert(results.size() == 1 and results[0].get("success", false), "El ataque acierta")
	_assert(Skills.get_skill_instance(PLAYER, ONE_HANDED).ticks_this_combat == 1,
		"1 mano recibe el aviso de progresión")
	_assert(Skills.get_skill_instance(PLAYER, SKILL).ticks_this_combat == 0,
		"Ataque ligero no recibe aviso")
	EventBus.combat_ended.emit("victory")


# ============================================
# 28c — objetos y daño
# ============================================

## Daño de un golpe normal (SUCCESS, sin armadura) con lo que lleve equipado.
func _damage(entity_id: String, skill_id: String) -> float:
	return Combat._skill_raw_damage(entity_id, Skills.get_skill_definition(skill_id),
		SkillRoller.RollResult.SUCCESS)


func _test_28c_damage_follows_weapon() -> void:
	print("\n-- 28c: cambiar de arma cambia el daño --")
	var melee: float = AttributeResolver.resolve(PLAYER, "melee_damage")
	var ranged: float = AttributeResolver.resolve(PLAYER, "ranged_damage")
	var base: float = AttributeResolver.resolve(PLAYER, "base_damage")
	_assert(is_equal_approx(melee + 4.0, base), "Puño + 4 = daño base de antes (%.1f)" % base)

	var cases: Array = [
		["", melee], ["iron_sword", melee + 4.0], ["steel_sword", melee + 5.0],
		["enchanted_spear", melee + 4.0], ["great_axe", melee + 7.0],
		["shortbow", ranged + 3.0], ["javelin", ranged + 3.0],
	]
	for case: Array in cases:
		_equip(case[0])
		var damage: float = _damage(PLAYER, SKILL)
		_assert(is_equal_approx(damage, case[1] * 1.2),
			"%s: Ataque ligero %.1f" % [case[0] if case[0] != "" else "sin arma", damage])

	_equip("great_axe")
	_assert(is_equal_approx(_damage(PLAYER, "skill.attack.heavy"), (melee + 7.0) * 2.0),
		"Gran hacha: el Ataque pesado también suma el arma")
	_equip("iron_sword")
	_assert(is_equal_approx(_damage(PLAYER, "skill.attack.sweep"), (melee + 4.0) * 0.5),
		"Barrido: ×0,5")
	_assert(is_equal_approx(_damage(PLAYER, "skill.attack.throw_rock"), ranged * 0.7),
		"Lanzar piedra no suma el arma")
	_assert(is_equal_approx(_damage(PLAYER, "skill.magic.fireball"), base * 1.5),
		"Bola de fuego no mira el arma")
	var enemy_base: float = AttributeResolver.resolve(ENEMY, "base_damage")
	_assert(is_equal_approx(_damage(ENEMY, SKILL), enemy_base * 1.2), "Enemigo: daño como antes")


func _equipped(slot: String) -> String:
	return Equipment.get_equipped_item(PLAYER, slot)


func _test_28c_two_handed_and_shield() -> void:
	print("\n-- 28c: dos manos y escudo --")
	Inventory.add_item(PLAYER, "wooden_shield", 1)
	for weapon_id: String in ["great_axe", "shortbow"]:
		_equip("iron_sword")
		Equipment.equip_item(PLAYER, "wooden_shield")
		var armor: float = AttributeResolver.resolve(PLAYER, "armor_rating")
		_equip_over(weapon_id)
		_assert(_equipped("weapon") == weapon_id and _equipped("shield") == "",
			"%s quita el escudo" % weapon_id)
		_assert(is_equal_approx(AttributeResolver.resolve(PLAYER, "armor_rating"), armor - 1.0),
			"%s: se pierde la armadura del escudo" % weapon_id)
		Equipment.equip_item(PLAYER, "wooden_shield")
		_assert(_equipped("shield") == "wooden_shield" and _equipped("weapon") == "",
			"El escudo quita %s" % weapon_id)
	for weapon_id: String in ["iron_sword", "javelin"]:
		_equip_over(weapon_id)
		_assert(_equipped("weapon") == weapon_id and _equipped("shield") == "wooden_shield",
			"%s convive con el escudo" % weapon_id)
	var armor_before: float = AttributeResolver.resolve(PLAYER, "armor_rating")
	Equipment.equip_item(PLAYER, "wooden_shield")
	_assert(is_equal_approx(AttributeResolver.resolve(PLAYER, "armor_rating"), armor_before),
		"Reequipar el escudo no duplica su armadura")


## Equipar encima, sin vaciar antes el slot del arma (como hace el jugador).
func _equip_over(item_id: String) -> void:
	Inventory.add_item(PLAYER, item_id, 1)
	Equipment.equip_item(PLAYER, item_id)


func _inventory_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for item_id: String in Items.list_items():
		var quantity: int = Inventory.get_item_quantity(PLAYER, item_id)
		if quantity > 0:
			snapshot[item_id] = quantity
	return snapshot


func _test_28c_full_inventory() -> void:
	print("\n-- 28c: con la mochila llena no se pierde nada --")
	for item_id: String in Items.list_items():
		if Inventory.get_item_quantity(PLAYER, item_id) == 0:
			Inventory.add_item(PLAYER, item_id, 1)
	_equip("iron_sword")
	Equipment.equip_item(PLAYER, "wooden_shield")
	var before: Dictionary = _inventory_snapshot()
	_equip_owned("great_axe")
	_equip_owned("wooden_shield")
	_equip_owned("shortbow")
	_assert(before.size() >= 15 and _inventory_snapshot() == before,
		"Mismos %d tipos de objeto y cantidades" % before.size())


func _equip_owned(item_id: String) -> void:
	_assert(Equipment.equip_item(PLAYER, item_id), "Se equipa %s con la mochila llena" % item_id)


func _test_28c_item_detail() -> void:
	print("\n-- 28c: el inventario explica daño y manos --")
	_equip("iron_sword")
	var builder := ItemDetailBuilder.new()
	var detail: ItemDetailData = builder.build(PLAYER, Items.get_item("great_axe"), 1, false)
	var texts: Array = detail.modifier_lines.map(func(l): return "%s %s" % [l.label, l.text])
	_assert(texts == [tr("INVENTORY_MOD_WEAPON_DAMAGE") + " +7",
		tr("INVENTORY_MOD_HANDS") + " " + tr("INVENTORY_TWO_HANDED")], "Gran hacha: %s" % str(texts))
	_assert(tr("INVENTORY_MOD_WEAPON_DAMAGE") != "INVENTORY_MOD_WEAPON_DAMAGE"
		and tr("INVENTORY_TWO_HANDED") != "INVENTORY_TWO_HANDED", "Con textos")
	_assert(detail.compare_lines.size() == 1 and is_equal_approx(detail.compare_lines[0].delta, 3.0),
		"Comparado con la espada de hierro: +3")


# ============================================
# 28d — dominio y técnicas
# ============================================

const HEAVY: String = "skill.attack.heavy"
const POWER: String = "skill.attack.power_strike"
const BLEED: String = "skill.attack.bleeding_strike"
const ROCK: String = "skill.attack.throw_rock"


func _forget(skill_id: String) -> void:
	Skills._entity_skills[PLAYER].erase(skill_id)
	Characters.remove_skill_value(PLAYER, skill_id)


func _test_28d_learning_threshold() -> void:
	print("\n-- 28d: con el arma a 29 no se aprende, con 30 sí --")
	print("(Los avisos «missing prerequisites» de esta sección son los esperados)")
	_forget(HEAVY)
	Characters.set_skill_value(PLAYER, TWO_HANDED, 29)
	_assert(not Skills.learn_skill(PLAYER, HEAVY), "2 manos 29: no se puede aprender")
	EventBus.skill_unlock_requested.emit(PLAYER, HEAVY)
	_assert(not Skills.has_skill(PLAYER, HEAVY) and not Characters.get_all_skill_values(PLAYER).has(HEAVY),
		"La no aprendida no tiene instancia ni valor")
	Characters.set_skill_value(PLAYER, TWO_HANDED, 30)
	EventBus.skill_unlock_requested.emit(PLAYER, HEAVY)
	_assert(Skills.is_skill_unlocked(PLAYER, HEAVY), "2 manos 30: la narrativa la enseña")
	_assert(Characters.get_skill_value(PLAYER, HEAVY) == 20, "Valor inicial: el del arma − 10")

	_forget(ROCK)
	Characters.set_skill_value(PLAYER, THROW, 29)
	_assert(not Skills.learn_skill(PLAYER, ROCK), "Arrojar 29: no hay Lanzar piedra")
	Characters.set_skill_value(PLAYER, THROW, 30)
	_assert(Skills.learn_skill(PLAYER, ROCK), "Arrojar 30: Lanzar piedra")
	for skill_id: String in [POWER, "skill.attack.sweep", "skill.attack.stunning_blow",
			BLEED, "skill.attack.reckless_strike"]:
		var definition: SkillDefinition = Skills.get_skill_definition(skill_id)
		_assert(definition.weapon_skill_id != "" and definition.requires_weapon
				and definition.prerequisite_requirements.get(definition.weapon_skill_id, 0) == 30,
			"%s exige su arma a 30" % skill_id)


func _test_28d_kit() -> void:
	print("\n-- 28d: el kit inicial solo trae las técnicas dominadas --")
	for case: Array in [["s28_kit_low", 29], ["s28_kit_high", 60]]:
		var id: String = case[0]
		Characters.register_entity(id, "player_new")
		Resources.register_entity(id)
		ReferenceHero.apply_values(id)
		Characters.set_skill_value(id, TWO_HANDED, case[1])
		SkillMaterializer.register_kit(id, ReferenceHero.skills())
		var learned: bool = case[1] >= 30
		var state: CharacterState = Characters.get_character_state(id)
		_assert(Skills.has_skill(id, HEAVY) == learned and Skills.has_skill(id, POWER) == learned
				and Characters.get_all_skill_values(id).has(HEAVY) == learned
				and (state.loadout.get_skill("attack_2") == HEAVY) == learned,
			"2 manos %d: técnicas %s (instancia, valor y loadout)" % [case[1], "sí" if learned else "no"])
		_assert(Skills.has_skill(id, TWO_HANDED) and Skills.has_skill(id, SKILL),
			"El resto del kit está")


func _test_28d_book_value() -> void:
	print("\n-- 28d: aprender por libro --")
	_forget(HEAVY)
	Characters.set_skill_value(PLAYER, TWO_HANDED, 55)
	var book := ItemDefinition.new()
	book.id = "s28_book"
	book.learning_data = {"skill_id": HEAVY, "source_level": 30, "source_type": "BOOK"}
	var bridge := ItemCharacterBridge.new()
	add_child(bridge)
	_assert(bridge._apply_learning(PLAYER, book) and Characters.get_skill_value(PLAYER, HEAVY) == 45,
		"Libro: se aprende al valor del arma − 10")


func _test_28d_weapon_required() -> void:
	print("\n-- 28d: cada técnica, con un arma de su habilidad --")
	Characters.set_skill_value(PLAYER, ONE_HANDED, 60)
	Skills.learn_skill(PLAYER, BLEED)
	# Spike 29a — sin arma ya no vale ninguna técnica.
	var cases: Array = [["", false, false], ["iron_sword", false, true],
		["great_axe", true, false], ["shortbow", false, false], ["javelin", false, false]]
	for case: Array in cases:
		_equip(case[0])
		var name: String = case[0] if case[0] != "" else "sin arma"
		_assert((Combat.get_weapon_block_reason(PLAYER, HEAVY) == "") == case[1]
				and (Combat.get_weapon_block_reason(PLAYER, BLEED) == "") == case[2],
			"%s: pesado %s, sangrante %s" % [name, case[1], case[2]])
		_assert(Combat.get_weapon_block_reason(PLAYER, ROCK) == ""
				and Combat.get_weapon_block_reason(PLAYER, SKILL) == "",
			"%s: Lanzar piedra y Ataque ligero siempre" % name)
	_assert(Combat.get_weapon_block_reason(ENEMY, HEAVY) == "", "A un enemigo no le afecta")
	_equip("iron_sword")
	Resources.restore_resource(PLAYER, "stamina")
	var ids: Array = Combat.get_candidates(PLAYER).map(
		func(c: Dictionary) -> String: return c.action_id)
	_assert(not HEAVY in ids, "La IA no propone una técnica sin su arma")


func _test_28d_hud_and_loadout() -> void:
	print("\n-- 28d: HUD y Loadout explican el motivo --")
	_equip("iron_sword")
	var vm := LoadoutViewModel.new()
	add_child(vm)
	vm.open(PLAYER)
	var state: CharacterState = Characters.get_character_state(PLAYER)
	state.loadout.assign_skill("attack_2", HEAVY)
	vm.open(PLAYER)
	var slot: LoadoutViewModel.SlotData = vm.slots["attack_2"]
	_assert(slot.weapon_missing and slot.weapon_name_key == "SKILL_WEAPON_TWO_HANDED_NAME",
		"Loadout: falta un arma de 2 manos")
	_equip("great_axe")
	vm.open(PLAYER)
	_assert(not vm.slots["attack_2"].weapon_missing, "Loadout: con gran hacha, sin aviso")
	vm.free()

	_equip("iron_sword")
	var hud := CombatHudViewModel.new()
	add_child(hud)
	hud._refresh_slots()
	var found: CombatHudViewModel.ActionSlotData = null
	for data: CombatHudViewModel.ActionSlotData in hud.action_slots:
		if data.slot_id == "attack_2":
			found = data
	_assert(found != null and not found.is_available and found.reason_key == "COMBAT_REASON_WEAPON",
		"HUD: botón apagado con «Necesita arma»")
	_assert(tr("COMBAT_REASON_WEAPON") != "COMBAT_REASON_WEAPON"
			and tr("LOADOUT_DETAIL_WEAPON_MISSING") != "LOADOUT_DETAIL_WEAPON_MISSING",
		"Textos localizados")
	hud.free()


func _attack_with(skill_id: String) -> Dictionary:
	var results: Array = []
	var listener := func(_actor: String, _skill: String, _target: String, result: Dictionary) -> void:
		results.append(result)
	EventBus.combat_action_executed.connect(listener)
	Resources.restore_resource(PLAYER, "stamina")
	Resources.restore_resource(ENEMY, "health")
	EventBus.execute_combat_action.emit({
		"actor": PLAYER, "skill_id": skill_id, "target": ENEMY,
		"request_id": Combat.next_request_id(),
	})
	EventBus.combat_action_executed.disconnect(listener)
	return results[0] if not results.is_empty() else {}


func _test_28d_hit_improves_weapon() -> void:
	print("\n-- 28d: un acierto con técnica avisa al arma; un fallo, no --")
	_equip("great_axe")
	Characters.set_skill_value(PLAYER, TWO_HANDED, 60)
	var participants: Array[String] = [PLAYER, ENEMY]
	GameLoop.participants = participants
	var order: Array[String] = [ENEMY]
	GameLoop.turn_order = order
	for case: Array in [[HEAVY, 100, 1], [POWER, 1, 0]]:
		var skill_id: String = case[0]
		Skills.learn_skill(PLAYER, skill_id)
		Characters.set_skill_value(PLAYER, skill_id, case[1])
		EventBus.combat_started.emit([ENEMY])
		SkillRoller.set_seed(28)
		var result: Dictionary = _attack_with(skill_id)
		SkillRoller.reset_rng()
		_assert(result.get("success", false) == (case[2] == 1),
			"%s %s" % [skill_id, "acierta" if case[2] == 1 else "falla"])
		_assert(Skills.get_skill_instance(PLAYER, TWO_HANDED).ticks_this_combat == case[2],
			"Avisos a 2 manos: %d" % case[2])
		EventBus.combat_ended.emit("victory")

	_equip("iron_sword")
	EventBus.combat_started.emit([ENEMY])
	Resources.restore_resource(PLAYER, "stamina")
	var before: float = Resources.get_resource_amount(PLAYER, "stamina")
	_attack_with(HEAVY)
	_assert(is_equal_approx(Resources.get_resource_amount(PLAYER, "stamina"), before),
		"Sin su arma se rechaza antes de cobrar")
	EventBus.combat_ended.emit("victory")


# ============================================
# 28e — ventana, textos y partida guardada
# ============================================

const SAVE_SLOT: String = "test_spike28"


func _area_ids(area_id: String) -> Array[String]:
	for area: Dictionary in SkillMaterializer.load_areas():
		if area.get("id", "") == area_id:
			return SkillMaterializer.get_area_skill_ids(area)
	return []


func _test_28e_areas_and_texts() -> void:
	print("\n-- 28e: áreas y textos --")
	var manipulation: Array[String] = _area_ids("manipulation")
	_assert("skill.exploration.lockpick" in manipulation and "skill.exploration.tanning" in manipulation,
		"Forzar cerraduras y Curtir están en Manipulación")
	var weapons: Array[String] = _area_ids(SkillTreeViewModel.WEAPONS_AREA_ID)
	_assert(weapons == WEAPON_SKILLS, "Las tres armas en «Armas y magia»")
	var locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("es")
	_assert(tr("CC_INFO_ACCELERATES") == "Mejora el valor inicial de", "Texto de la creación")
	_assert(tr("SKILL_GENERAL_DODGE_DESC").ends_with("No actúa en combate."),
		"Esquivar avisa de que no actúa en combate")
	TranslationServer.set_locale(locale)


func _test_28e_save_and_load() -> void:
	print("\n-- 28e: guardar y cargar conserva armas y técnicas --")
	EntityLifecycle.unregister_everywhere(PLAYER)
	Characters.register_entity(PLAYER, "player_new")
	Resources.register_entity(PLAYER)
	ReferenceHero.apply_skills(PLAYER)
	Equipment.register_entity(PLAYER)
	Inventory.register_entity(PLAYER)
	Characters.set_skill_value(PLAYER, ONE_HANDED, 63)
	Characters.set_skill_value(PLAYER, TWO_HANDED, 47)
	Characters.set_skill_value(PLAYER, PROJECTILE, 31)
	Characters.set_skill_value(PLAYER, HEAVY, 52)
	Skills.learn_skill(PLAYER, BLEED)
	Characters.set_skill_value(PLAYER, BLEED, 44)
	_equip("great_axe")
	_assert(SaveManager.save_game(SAVE_SLOT), "Se guarda la partida")

	EntityLifecycle.unregister_everywhere(PLAYER)
	_assert(not Characters.has_entity(PLAYER) and not Skills.has_entity(PLAYER), "Sesión vacía")
	_assert(SaveManager.load_game(SAVE_SLOT), "Se carga la partida")
	_assert(Characters.get_skill_value(PLAYER, ONE_HANDED) == 63
			and Characters.get_skill_value(PLAYER, TWO_HANDED) == 47
			and Characters.get_skill_value(PLAYER, PROJECTILE) == 31, "Conserva los valores de arma")
	_assert(Skills.is_skill_unlocked(PLAYER, HEAVY) and Characters.get_skill_value(PLAYER, HEAVY) == 52,
		"Conserva una técnica del kit")
	_assert(Skills.is_skill_unlocked(PLAYER, BLEED) and Characters.get_skill_value(PLAYER, BLEED) == 44,
		"Conserva una técnica aprendida después")
	_assert(Equipment.get_equipped_item(PLAYER, "weapon") == "great_axe"
			and Combat.get_weapon_block_reason(PLAYER, HEAVY) == "", "Conserva el arma equipada")
	DirAccess.remove_absolute(SaveManager._get_save_path(SAVE_SLOT))

