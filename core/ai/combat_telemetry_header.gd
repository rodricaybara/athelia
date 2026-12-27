class_name CombatTelemetryHeader
extends RefCounted

## CombatTelemetryHeader — Construye lo que CombatTelemetry escribe en `combat_start` y
## `combat_end` (IA-1b): configuración efectiva y sus hashes, composición de los bandos y
## estado final. Solo LEE, y solo por API pública de los demás sistemas
## (Characters, Resources, Equipment, Skills, Combat, GameLoop, AIScales, BehaviorProfileRegistry).
##
## `config_hash`   → datos de IA (escalas y perfiles), skills de combate (costes, efectos,
##                   cooldowns, etiquetas…) y, desde M-2A, las reglas mecánicas efectivas de alcance
##                   y movimiento (`rules`). Cambia si cambia cualquiera de ellos.
## `scenario_hash` → composición y estadísticas BASE de los bandos (atributos, valores de
##                   skill, máximos de recursos, equipo). No incluye salud actual.

## Skills que entran en `config_hash`: solo las de combate; el texto de interfaz no cuenta.
const SKILL_MODE_COMBAT: String = "COMBAT"
const SKILL_SKIPPED_PROPERTIES: Array[String] = ["name_key", "description_key"]
const SCENARIO_RESOURCES: Array[String] = ["health", "stamina"]


# ============================================================ utilidades

## Propiedades de script (`var`/`@export`) de un Resource u objeto como diccionario. Se omiten
## las que empiezan por `_` y las de `skip`. Sin acceso a miembros privados.
static func object_to_dict(source: Object, skip: Array[String] = []) -> Dictionary:
	var result: Dictionary = {}
	if source == null:
		return result
	for property in source.get_property_list():
		var usage: int = int(property["usage"])
		var property_name: String = String(property["name"])
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		if property_name.begins_with("_") or skip.has(property_name):
			continue
		result[property_name] = source.get(property_name)
	return result


# ============================================================ configuración

## Configuración efectiva de la IA: escalas (sin claves de comentario `_*`), perfiles y skills
## de combate. Se embebe en la cabecera y de ella sale `config_hash`.
static func build_config() -> Dictionary:
	var scales: Dictionary = AIScales.get_data().duplicate(true)
	for key in scales.keys():
		if String(key).begins_with("_"):
			scales.erase(key)

	var profiles: Dictionary = {}
	for profile_id in BehaviorProfileRegistry.get_profile_ids():
		var profile: BehaviorProfile = BehaviorProfileRegistry.get_profile(profile_id, false)
		profiles[String(profile_id)] = object_to_dict(profile)

	var skills: Dictionary = {}
	var skill_ids: Array = Skills.list_skills()
	skill_ids.sort()
	for skill_id in skill_ids:
		var definition: SkillDefinition = Skills.get_skill_definition(String(skill_id))
		if definition == null or definition.mode != SKILL_MODE_COMBAT:
			continue
		skills[String(skill_id)] = object_to_dict(definition, SKILL_SKIPPED_PROPERTIES)

	return {"ai_scales": scales, "profiles": profiles, "skills": skills, "rules": build_rules()}


## M-2A — Reglas mecánicas efectivas de alcance y movimiento, normalizadas y ordenadas. Sin
## valores de presentación. `weapon_ranges` está aquí porque `scenario_hash` cubre qué objeto
## lleva cada combatiente (su id), pero no el `weapon_range` de ese objeto.
static func build_rules() -> Dictionary:
	var enforced: Array[String] = Combat.range_enforced_roles.duplicate()
	enforced.sort()
	var moving: Array[String] = Combat.ai_movement_roles.duplicate()
	moving.sort()

	var derived_id: String = Combat.MOVEMENT_DERIVED_ID
	# Todos los atributos de la fórmula presentes: el resolver avisa por cada uno que falte.
	var zeros: Dictionary = {}
	for attribute_id in AttributeResolver.get_formula_attributes(derived_id):
		zeros[attribute_id] = 0.0
	var base: float = AttributeResolver.resolve_from_attributes(zeros, derived_id)
	var coefficients: Dictionary = {}
	for attribute_id in zeros:
		var probe: Dictionary = zeros.duplicate()
		probe[attribute_id] = 1.0
		coefficients[attribute_id] = AttributeResolver.resolve_from_attributes(probe, derived_id) - base

	var weapon_ranges: Dictionary = {}
	var item_ids: Array = Items.list_items()
	item_ids.sort()
	for item_id in item_ids:
		var item: ItemDefinition = Items.get_item(String(item_id))
		if item != null and not item.weapon_skill_id.is_empty():
			weapon_ranges[String(item_id)] = item.weapon_range

	var movement: Dictionary = {
		"ai_movement_for": moving,
		"budget": {
			"base": base,
			"coefficients": coefficients,
			"round_epsilon": Combat.MOVEMENT_ROUND_EPSILON,
		},
	}
	# M-2D.2 — solo si está activa: con la lista vacía, cabecera y config_hash no cambian.
	if not Combat.tie_reachable_roles.is_empty():
		var tie: Array[String] = Combat.tie_reachable_roles.duplicate()
		tie.sort()
		movement["tie_reachable_for"] = tie

	return {
		"range": {"enforced_for": enforced, "unarmed_range": Combat.get_unarmed_range()},
		"movement": movement,
		"weapon_ranges": weapon_ranges,
	}


# ================================================================ escenario

## Combatientes por bando que siguen en el combate: {"ally": [ids], "enemy": [ids]} (nombres
## de bando del código: CombatTags.SIDE_ALLY / SIDE_ENEMY). Solo lectura de Combat.
static func collect_sides() -> Dictionary:
	var ally_ids: Array[String] = Combat.get_combatant_ids(CombatTags.SIDE_ALLY)
	var enemy_ids: Array[String] = Combat.get_combatant_ids(CombatTags.SIDE_ENEMY)
	return {
		String(CombatTags.SIDE_ALLY): ally_ids,
		String(CombatTags.SIDE_ENEMY): enemy_ids,
	}


## Todos los ids de un reparto por bandos, en orden de bando.
static func flatten_ids(sides: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for side in sides:
		for entity_id in sides[side]:
			ids.append(String(entity_id))
	return ids


static func _definition_of(entity_id: String) -> CharacterDefinition:
	if not Characters.has_entity(entity_id):
		return null
	return Characters.get_character_definition(entity_id)


## Estadísticas base de un combatiente (lo que entra en `scenario_hash`).
static func combatant_scenario(entity_id: String) -> Dictionary:
	var definition: CharacterDefinition = _definition_of(entity_id)
	var known: bool = Characters.has_entity(entity_id)
	var max_resources: Dictionary = {}
	if Resources.has_entity(entity_id):
		for resource_id in SCENARIO_RESOURCES:
			if Resources.has_resource(entity_id, resource_id):
				var state: ResourceState = Resources.get_resource_state(entity_id, resource_id)
				if state != null:
					max_resources[resource_id] = state.max_effective
	var definition_id: Variant = null
	if definition != null:
		definition_id = definition.id
	return {
		"id": entity_id,
		"definition_id": definition_id,
		"attributes": Characters.get_all_base_attributes(entity_id) if known else {},
		"skill_values": Characters.get_all_skill_values(entity_id) if known else {},
		"max_resources": max_resources,
		"equipment": Equipment.get_all_equipment(entity_id),
		"profile_id": String(CombatAIContext.resolve_profile_id(entity_id)),   # IA-5a
		"armor_rating": AttributeResolver.resolve(entity_id, "armor_rating", {}) if known else 0.0,   # IA-5a
	}


## Composición y estadísticas de los bandos, con los ids ordenados para que el hash no
## dependa del orden de la iniciativa.
static func build_scenario(sides: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for side in sides:
		var ids: Array = (sides[side] as Array).duplicate()
		ids.sort()
		var entries: Array = []
		for entity_id in ids:
			entries.append(combatant_scenario(String(entity_id)))
		result[String(side)] = entries
	return result


## Bandos para la cabecera: por combatiente, id, definición, perfil de IA aplicado, si cayó al
## perfil seguro y estado de salud aparente. Quien no tiene estado de IA (el protagonista) lleva
## `profile_id` y `used_fallback` a null.
static func build_sides(sides: Dictionary, ai_context: CombatAIContext) -> Dictionary:
	var result: Dictionary = {}
	for side in sides:
		var entries: Array = []
		for entity_id in sides[side]:
			var id_text: String = String(entity_id)
			var definition: CharacterDefinition = _definition_of(id_text)
			var state: CombatAIState = ai_context.get_state(id_text) if ai_context != null else null
			var hp_state: Variant = null
			if Resources.has_entity(id_text) and Resources.has_resource(id_text, "health"):
				hp_state = String(Combat.get_hp_state(id_text))
			var definition_id: Variant = null
			if definition != null:
				definition_id = definition.id
			var profile_id: Variant = null
			var used_fallback: Variant = null
			if state != null:
				profile_id = String(state.profile.id)
				used_fallback = state.used_fallback
			entries.append({
				"id": id_text,
				"definition_id": definition_id,
				"profile_id": profile_id,
				"used_fallback": used_fallback,
				"hp_state": hp_state,
			})
		result[String(side)] = entries
	return result


## Resumen del encuentro activo o null (la ruta de exploración no tiene encuentro).
static func encounter_summary() -> Variant:
	var encounter: CombatEncounterDefinition = GameLoop.get_current_encounter()
	if encounter == null:
		return null
	return object_to_dict(encounter)


# ================================================================ cabecera

## Bloque `version` (spec v1.7.1 §11.2). `game_version` es null si `config/version` está vacío.
static func build_version(config_hash_text: String, scenario_hash_text: String, run_label: String = "") -> Dictionary:
	var git: Dictionary = CombatTelemetry.get_git_info()
	var game_version_text: String = str(ProjectSettings.get_setting("application/config/version", ""))
	var game_version: Variant = null
	if not game_version_text.is_empty():
		game_version = game_version_text
	return {
		"schema_version": CombatTelemetry.SCHEMA_VERSION,
		"ai_version": CombatTelemetry.AI_VERSION,
		"config_hash": config_hash_text,
		"git_commit": git["git_commit"],
		"git_dirty": git["git_dirty"],
		"git_ai_path_commit": git["git_ai_path_commit"],
		"game_version": game_version,
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"scenario_hash": scenario_hash_text,
		"run_label": run_label,
		"movement_policy": CombatRunOverrides.movement_policy,
	}


## IA-3a — Orden activa del primer combatiente que tenga una (hoy solo Mira), o null.
static func active_order_of(ai_context: CombatAIContext) -> Variant:
	if ai_context == null:
		return null
	for entity_id in ai_context.get_state_ids():
		var state: CombatAIState = ai_context.get_state(entity_id)
		if state != null and state.active_order != &"":
			return String(state.active_order)
	return null


## Contenido de `combat_start` (CombatTelemetry añade `combat_id` y el envoltorio).
## `roster` es el resultado de collect_sides() tomado al empezar.
static func build_start_payload(ai_context: CombatAIContext, roster: Dictionary, run_label: String = "") -> Dictionary:
	var config: Dictionary = build_config()
	var scenario: Dictionary = build_scenario(roster)
	scenario["encounter"] = encounter_summary()   # IA-5a: sorpresa, refuerzos y fondo entran en el hash
	scenario["mira_order"] = active_order_of(ai_context)
	var ai_seed: Variant = null
	var ai_rng_state: Variant = null
	if ai_context != null:
		ai_seed = ai_context.rng_seed_string()
		ai_rng_state = ai_context.rng_state_string()
	return {
		"version": build_version(CombatTelemetry.hash_value(config), CombatTelemetry.hash_value(scenario), run_label if not run_label.is_empty() else CombatRunOverrides.run_label),
		"scene_id": null,
		"adventure_id": null,
		"ai_seed": ai_seed,
		"ai_rng_state": ai_rng_state,
		"combat_rng_seed": CombatRunOverrides.combat_seed_text(),
		"sides": build_sides(roster, ai_context),
		"mira_order": active_order_of(ai_context),
		"encounter": encounter_summary(),
		"config": config,
	}


## Contenido de `combat_end`. `roster_ids` son los combatientes registrados al empezar más los
## refuerzos (al terminar, GameLoop ya vació sus listas). `outcome` es el `result` de
## `combat_ended` tal cual, o "aborted" (solo telemetría) si la escena se cerró sin él.
## IA-4c: `result` es el de combat_result_ready; de él salen `side`, `status` y `player_rescued`
## (null si no lo hay). Hay que llamarla DENTRO de esa señal: después, Combat ya ha borrado
## huidos y buffs.
static func build_end_payload(outcome: String, rounds: int, roster_ids: Array, ai_context: CombatAIContext, reinforcements: Array, result: Dictionary = {}) -> Dictionary:
	var by_id: Dictionary = {}
	for combatant in result.get("combatants", []):
		by_id[String(combatant["id"])] = combatant
	var statuses: Array = []
	for entity_id in roster_ids:
		var id_text: String = String(entity_id)
		var hp_state: Variant = null
		var conditions: Array = []
		if Resources.has_entity(id_text) and Resources.has_resource(id_text, "health"):
			hp_state = String(Combat.get_hp_state(id_text))
			conditions = Combat.get_visible_conditions(id_text)
		var side: Variant = null
		var status: Variant = null
		if by_id.has(id_text):
			side = by_id[id_text]["side"]
			status = CombatResult.status_name(by_id[id_text]["status"])
		var health: Variant = null   # IA-5a: PV finales para las métricas (solo telemetría)
		var health_max: Variant = null
		if hp_state != null:
			health = Resources.get_resource_amount(id_text, "health")
			health_max = AttributeResolver.resolve(id_text, "health_max", {})
		statuses.append({"id": id_text, "side": side, "status": status, "hp_state": hp_state, "conditions": conditions, "health": health, "health_max": health_max})
	var ai_rng_state: Variant = null
	if ai_context != null:
		ai_rng_state = ai_context.rng_state_string()
	return {
		"outcome": outcome,
		"rounds": rounds,
		"player_rescued": result.get("player_rescued", null),
		"ai_rng_state": ai_rng_state,
		"reinforcements": reinforcements,
		"statuses": statuses,
	}


## Detalles del evento `error` `profile_fallback`.
static func profile_fallback_details(state: CombatAIState) -> Dictionary:
	return {
		"entity_id": state.entity_id,
		"requested_profile_id": String(state.requested_profile_id),
		"applied_profile_id": String(state.profile.id),
	}
