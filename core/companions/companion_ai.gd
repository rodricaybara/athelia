extends Node
## CompanionAI - IA de combate para companions del grupo
##
## Escucha companion_turn_started y decide una acción automáticamente
## según la estrategia configurada en PartyManager para este companion.
##
## La estrategia se lee en tiempo de ejecución: Party.get_strategy(companion_id)
## Se puede cambiar en cualquier momento vía Party.set_strategy() o PartyUI.
##
## IA-1c: la elección de skill y objetivo sigue siendo la de siempre (selector legacy; las
## órdenes y el selector nuevo llegan en IA-3). Aquí solo se añade la gestión de fallos
## (AIActionRequester: reintento STALE, reserva, skipped) y el evento `decision` con
## kind "legacy_selector". Los enemigos huidos ya no son objetivo.

@export var companion_id: String = "companion_mira"
@export var attack_skill_id: String = "skill.attack.light"  ## fallback si no hay skill disponible
@export var decision_delay: float = 0.6

## IA-1c — Contexto de IA del combate. Lo asigna la escena ANTES de add_child().
var ai_context: CombatAIContext = null

const PLAYER_ID: String = "player"

var _requester: AIActionRequester = null
var _own_context: CombatAIContext = null
## Objetivos ya descartados en la decisión en curso (un reintento no repite una elección que falló).
var _excluded_targets: Array[String] = []
var _last_choice: Dictionary = {}


func _ready() -> void:
	if EventBus:
		EventBus.companion_turn_started.connect(_on_companion_turn_started)
	else:
		push_error("[CompanionAI] EventBus not found!")
	_requester = AIActionRequester.new()
	_requester.setup(companion_id)
	_requester.redecider = _redecide
	print("[CompanionAI] Initialized — %s" % companion_id)


func _exit_tree() -> void:
	if _requester != null:
		_requester.shutdown()


func _on_companion_turn_started(acting_companion_id: String) -> void:
	if acting_companion_id != companion_id:
		return

	if Party.is_incapacitated(companion_id):
		print("[CompanionAI] %s is incapacitated — skipping turn" % companion_id)
		_skip_turn("incapacitated")
		return

	var strategy: Party.CompanionStrategy = Party.get_strategy(companion_id)
	print("[CompanionAI] %s deciding (strategy: %s)..." % [
		companion_id, Party.CompanionStrategy.keys()[strategy]
	])

	await get_tree().create_timer(GameLoop.presentation_delay(decision_delay)).timeout
	# El combate pudo acabar durante la espera: tras combat_ended la IA no emite nada.
	if not is_inside_tree() or not GameLoop.is_in_combat():
		return
	_decide_and_act()


func _decide_and_act() -> void:
	var seq: int = _context().next_decision_seq()
	_excluded_targets.clear()
	_last_choice = _select()
	_announce(seq, 1, _last_choice, "")
	if _last_choice.is_empty():
		print("[CompanionAI] %s: sin acción posible — reserva o pasa el turno" % companion_id)
		_requester.begin_fallback(seq, "no_valid_action")
		return

	var skill_id: String = String(_last_choice["skill_id"])
	var target: String = String(_last_choice["target"])
	print("[CompanionAI] %s → %s on %s" % [companion_id, skill_id, target if not target.is_empty() else "SELF"])
	_requester.begin(seq, skill_id, target)


## Selector legacy: {"skill_id", "target"} ("" = SELF) o {} si no hay nada que hacer.
func _select() -> Dictionary:
	var strategy: Party.CompanionStrategy = Party.get_strategy(companion_id)
	var skill_id: String = _pick_best_skill(strategy)
	if not _can_afford(skill_id):
		skill_id = attack_skill_id   # reserva: el ataque básico del companion
		if not _can_afford(skill_id):
			return {}
	var target: String = _pick_best_target(skill_id, strategy)
	if target.is_empty() and not _is_self_target_skill(skill_id):
		return {}
	return {"skill_id": skill_id, "target": target}


## Reintento tras un fallo STALE: vuelve a elegir con el estado actual; si el selector repite
## la elección que falló, se descarta ese objetivo y se prueba otra vez. Mismo decision_seq.
func _redecide() -> Dictionary:
	var choice: Dictionary = _select()
	if not choice.is_empty() and choice == _last_choice:
		var failed_target: String = String(choice["target"])
		if failed_target.is_empty():
			choice = {}   # SELF que falló: no hay otro objetivo que probar
		else:
			_excluded_targets.append(failed_target)
			choice = _select()
			if not choice.is_empty() and choice == _last_choice:
				choice = {}
	_announce(_requester.decision_seq(), _requester.attempt() + 1, choice, "retry")
	_last_choice = choice
	return choice


## Evento `decision` (kind "legacy_selector") y una línea en el Output.
func _announce(seq: int, attempt: int, choice: Dictionary, note: String) -> void:
	var chosen: String = String(choice.get("target", ""))
	var skill_id: String = String(choice.get("skill_id", ""))
	var strategy_name: String = Party.CompanionStrategy.keys()[Party.get_strategy(companion_id)]
	var profile_id: String = ""
	var state: CombatAIState = _context().get_state(companion_id)
	if state != null and state.profile != null:
		profile_id = String(state.profile.id)
	print("[CompanionAI] %s decisión #%d.%d (legacy_selector): estrategia=%s skill=%s chosen=%s%s" % [
		companion_id, seq, attempt, strategy_name,
		skill_id if not skill_id.is_empty() else "-",
		chosen if not chosen.is_empty() else ("SELF" if not skill_id.is_empty() else "-"),
		(" [%s]" % note) if not note.is_empty() else "",
	])
	EventBus.emit_signal("ai_decision_made", {
		"decision_seq": seq,
		"actor_id": companion_id,
		"kind": "legacy_selector",
		"attempt": attempt,
		"profile": profile_id,
		"strategy": strategy_name,
		"skill_id": skill_id,
		"chosen_id": chosen,
	})


func _context() -> CombatAIContext:
	if ai_context != null:
		return ai_context
	if _own_context == null:
		_own_context = CombatAIContext.new()
	return _own_context


# ============================================
# SELECCIÓN DE SKILL
# ============================================

func _pick_best_skill(strategy: Party.CompanionStrategy) -> String:
	match strategy:
		Party.CompanionStrategy.AREA_FOCUS:
			return _pick_area_skill_or_fallback()
		Party.CompanionStrategy.BERSERKER:
			return _pick_heaviest_skill()
		_:
			return _pick_primary_attack()


func _pick_primary_attack() -> String:
	var skills_node: Node = get_node_or_null("/root/Skills")
	if not skills_node:
		return attack_skill_id

	var candidates: Array[String] = []
	var known: Array[String] = Characters.list_known_skills(companion_id)

	for skill_id in known:
		var instance: SkillInstance = skills_node.get_skill_instance(companion_id, skill_id)
		if not instance or not instance.is_available():
			continue
		var def: SkillDefinition = skills_node.get_skill_definition(skill_id)
		if not def or def.mode != "COMBAT":
			continue
		if "attack" in skill_id or "attack" in def.tags:
			candidates.append(skill_id)

	if candidates.is_empty():
		return attack_skill_id

	for skill_id in candidates:
		var def: SkillDefinition = Skills.get_skill_definition(skill_id)
		if def and def.target_type == "SINGLE_ENEMY":
			return skill_id

	return candidates[0]


func _pick_area_skill_or_fallback() -> String:
	var skills_node: Node = get_node_or_null("/root/Skills")
	if not skills_node:
		return _pick_primary_attack()

	var known: Array[String] = Characters.list_known_skills(companion_id)
	for skill_id in known:
		var instance: SkillInstance = skills_node.get_skill_instance(companion_id, skill_id)
		if not instance or not instance.is_available():
			continue
		var def: SkillDefinition = skills_node.get_skill_definition(skill_id)
		if not def or def.mode != "COMBAT":
			continue
		if def.target_type in ["AREA", "MULTI_ENEMY"]:
			return skill_id

	return _pick_primary_attack()


func _pick_heaviest_skill() -> String:
	var skills_node: Node = get_node_or_null("/root/Skills")
	if not skills_node:
		return _pick_primary_attack()

	var best_skill: String = ""
	var best_cost: float   = -1.0
	var known: Array[String] = Characters.list_known_skills(companion_id)

	for skill_id in known:
		var instance: SkillInstance = skills_node.get_skill_instance(companion_id, skill_id)
		if not instance or not instance.is_available():
			continue
		var def: SkillDefinition = skills_node.get_skill_definition(skill_id)
		if not def or def.mode != "COMBAT":
			continue
		var cost: float = def.get_cost("stamina")
		if cost > best_cost:
			best_cost  = cost
			best_skill = skill_id

	return best_skill if not best_skill.is_empty() else _pick_primary_attack()


# ============================================
# SELECCIÓN DE TARGET
# ============================================

func _pick_best_target(skill_id: String, strategy: Party.CompanionStrategy) -> String:
	var def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if def and def.target_type == "AREA":
		return _get_any_enemy()

	match strategy:
		Party.CompanionStrategy.DEFENSIVE:
			return _pick_strongest_enemy()
		_:
			return _pick_weakest_enemy()


func _pick_weakest_enemy() -> String:
	var enemies: Array[String] = _get_active_enemies()
	var best: String = ""
	var lowest_hp: float = INF
	for enemy_id in enemies:
		var hp: float = Resources.get_resource_amount(enemy_id, "health")
		if hp > 0.0 and hp < lowest_hp:
			lowest_hp = hp
			best = enemy_id
	return best


func _pick_strongest_enemy() -> String:
	var enemies: Array[String] = _get_active_enemies()
	var best: String = ""
	var highest_hp: float = -1.0
	for enemy_id in enemies:
		var hp: float = Resources.get_resource_amount(enemy_id, "health")
		if hp > highest_hp:
			highest_hp = hp
			best = enemy_id
	return best


func _get_any_enemy() -> String:
	var enemies: Array[String] = _get_active_enemies()
	return enemies[0] if not enemies.is_empty() else ""


## Enemigos en combate: sin huidos (IA-1c, decisión 13) ni descartados en esta decisión.
func _get_active_enemies() -> Array[String]:
	var result: Array[String] = []
	var game_loop: GameLoopSystem = get_node_or_null("/root/GameLoop")
	if not game_loop:
		return result
	var in_combat: Array[String] = Combat.get_combatant_ids(CombatTags.SIDE_ENEMY)
	for enemy_id in in_combat:
		if not _excluded_targets.has(enemy_id):
			result.append(enemy_id)
	return result


## IA-0b — ver EnemyAI._can_afford(): evita el turno colgado por un fallo sin gestor.
func _can_afford(skill_id: String) -> bool:
	var def: SkillDefinition = Skills.get_skill_definition(skill_id)
	if def == null:
		return true
	var bundle = def.get_cost_bundle()
	if bundle == null or bundle.is_empty():
		return true
	return Resources.can_pay(companion_id, bundle)


func _is_self_target_skill(skill_id: String) -> bool:
	var def: SkillDefinition = Skills.get_skill_definition(skill_id)
	return def != null and def.target_type == "SELF"


## Turno sin acción (decisión 12): combat_action_completed {skipped}, no companion_action_completed.
func _skip_turn(reason: String) -> void:
	var seq: int = _context().next_decision_seq()
	_announce(seq, 1, {}, reason)
	_requester.skip(reason, seq)
