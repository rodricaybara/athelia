class_name CombatOrders
extends RefCounted

## CombatOrders — Órdenes de un companion (IA-3a, spec 8).
##
## Estático y PURO: solo lee el snapshot congelado y las candidatas que recibe; no consulta
## Combat y no usa RNG. Una orden es una BONIFICACIÓN: marca qué candidatas la reciben, nunca
## añade ni quita ninguna. Las magnitudes están en ai_scales.json (`orders`, con signo) y
## CombatAI las multiplica por `obedience` del perfil.
##
## En los empates de «más débil» y «más peligroso» la bonificación la reciben todos los empatados.
## `protect_ally` queda reservada (necesita skills sobre aliados): hoy es una orden desconocida.

const FREE: StringName = &"free"
const PROTECT: StringName = &"protect"
const ATTACK_WEAKEST: StringName = &"attack_weakest"
const ATTACK_DANGEROUS: StringName = &"attack_dangerous"
const DEFENSIVE: StringName = &"defensive"
const CONSERVE: StringName = &"conserve"

## Conjunto cerrado, en el orden en que se mostrará.
const ORDER_IDS: Array[StringName] = [
	FREE, PROTECT, ATTACK_WEAKEST, ATTACK_DANGEROUS, DEFENSIVE, CONSERVE,
]

## Motivos de `order_reason` cuando la orden no es aplicable ("" cuando sí lo es).
const REASON_NO_ORDER: String = "no_order"
const REASON_FREE: String = "free"
const REASON_NO_ATTACKER: String = "no_attacker"
const REASON_ATTACKER_INVALID: String = "attacker_not_valid"
const REASON_NO_TARGETS: String = "no_targets"
const REASON_NO_CANDIDATES: String = "no_matching_candidates"

static var _warnings: Dictionary = {}

## IA-3b — Grupo de la escena de combate que informa de la orden a la interfaz.
const HOST_GROUP: StringName = &"combat_order_host"
## IA-3b — Motivos por los que no se puede cambiar la orden (LOCK_NONE = se puede).
const LOCK_NONE: StringName = &""
const LOCK_NOT_YOUR_TURN: StringName = &"not_your_turn"
const LOCK_PLAYER_DOWN: StringName = &"player_down"
const LOCK_COMPANION_DOWN: StringName = &"companion_down"

## IA-3c — Enteros de la estrategia de Party en partidas anteriores a SAVE_VERSION 7.
## Solo para migrar. AREA_FOCUS (2) y BERSERKER (3) van a free.
const LEGACY_STRATEGY_AGGRESSIVE: int = 0
const LEGACY_STRATEGY_DEFENSIVE: int = 1


## IA-3c — Claves de texto de una orden (combat.csv). Las usan combate y Party.
static func name_key(order_id: StringName) -> String:
	return "COMBAT_ORDER_%s" % String(order_id).to_upper()


static func description_key(order_id: StringName) -> String:
	return "COMBAT_ORDER_%s_DESC" % String(order_id).to_upper()


static func is_valid(order_id: StringName) -> bool:
	return ORDER_IDS.has(order_id)


## Orden que se aplica: "" (sin orden) → free sin aviso; desconocida → free con un aviso por id.
static func normalize(order_id: StringName) -> StringName:
	if order_id == &"":
		return FREE
	if is_valid(order_id):
		return order_id
	if not _warnings.has(order_id):
		_warnings[order_id] = true
		push_warning("[CombatOrders] Orden desconocida '%s': se trata como 'free'" % String(order_id))
	return FREE


## ÚNICA tabla de migración de la estrategia antigua → orden.
static func from_legacy_strategy(strategy: int) -> StringName:
	if strategy == LEGACY_STRATEGY_AGGRESSIVE:
		return ATTACK_WEAKEST
	if strategy == LEGACY_STRATEGY_DEFENSIVE:
		return ATTACK_DANGEROUS
	return FREE   # AREA_FOCUS, BERSERKER y cualquier valor fuera del enum


## Magnitud con signo de la orden según ai_scales.json (0 para free o sin declarar).
static func get_scale(order_id: StringName) -> float:
	var value: float = float(AIScales.get_value("orders.%s" % String(order_id), 0.0))
	return value if is_finite(value) else 0.0


## Qué candidatas reciben la bonificación. Devuelve
## { order_id, applicable, reason, targets: Array[String], tags: Array[StringName] }.
## `candidates` son las que se van a puntuar (CombatAI las pasa tras descartar las sin efecto).
static func resolve(order_id: StringName, snapshot: Dictionary, candidates: Array) -> Dictionary:
	var order: StringName = normalize(order_id)
	var targets: Array[String] = []
	var tags: Array[StringName] = []
	var reason: String = ""

	match order:
		PROTECT:
			var attacker: String = String((snapshot.get("player", {}) as Dictionary).get("last_attacker_id", ""))
			if attacker.is_empty():
				reason = REASON_NO_ATTACKER
			elif not _valid_targets(snapshot, candidates).has(attacker) or _is_out(snapshot, attacker):
				reason = REASON_ATTACKER_INVALID
			else:
				targets.append(attacker)
		ATTACK_WEAKEST:
			targets = _extreme(snapshot, candidates, "hp_state", TargetPicker.HP_RANK, false)
			if targets.is_empty():
				reason = REASON_NO_TARGETS
		ATTACK_DANGEROUS:
			targets = _extreme(snapshot, candidates, "threat", TargetPicker.THREAT_RANK, true)
			if targets.is_empty():
				reason = REASON_NO_TARGETS
		DEFENSIVE:
			tags.append(CombatTags.TAG_DEFENSE)
			tags.append(CombatTags.TAG_RECOVER)
		CONSERVE:
			tags.append(CombatTags.TAG_COSTLY)
		_:
			reason = REASON_FREE

	var resolution: Dictionary = {
		"order_id": order,
		"applicable": reason.is_empty(),
		"reason": reason,
		"targets": targets,
		"tags": tags,
	}
	# Una orden sin ninguna candidata que la reciba no es aplicable.
	if reason.is_empty():
		var any: bool = false
		for candidate in candidates:
			if matches(resolution, candidate):
				any = true
				break
		if not any:
			resolution["applicable"] = false
			resolution["reason"] = REASON_NO_CANDIDATES
	return resolution


## ¿Recibe esta candidata la bonificación de la orden ya resuelta?
static func matches(resolution: Dictionary, candidate: Dictionary) -> bool:
	if not bool(resolution.get("applicable", false)):
		return false
	var tags: Array = resolution.get("tags", [])
	if not tags.is_empty():
		var candidate_tags: Array = candidate.get("tags", [])
		for tag in tags:
			if candidate_tags.has(tag):
				return true
		return false
	var targets: Array = resolution.get("targets", [])
	for target_id in candidate.get("target_ids", []):
		if targets.has(String(target_id)):
			return true
	return false


## Avisos emitidos desde el último reset_warnings() (para pruebas).
static func get_warnings() -> Array:
	return _warnings.keys()


static func reset_warnings() -> void:
	_warnings.clear()


# ================================================================ internos

## Objetivos de las candidatas ofensivas (misma regla que el objetivo preferido).
static func _valid_targets(snapshot: Dictionary, candidates: Array) -> Array[String]:
	var working: Dictionary = snapshot.duplicate()   # superficial
	working["candidates"] = candidates
	return TargetPicker.valid_targets(working)


static func _opponent(snapshot: Dictionary, entity_id: String) -> Dictionary:
	for entry in snapshot.get("opponents", []):
		if String(entry.get("id", "")) == entity_id:
			return entry
	return {}


## Incapacitado o huido según las condiciones visibles del snapshot.
static func _is_out(snapshot: Dictionary, entity_id: String) -> bool:
	for condition in _opponent(snapshot, entity_id).get("conditions", []):
		var name: StringName = StringName(String(condition))
		if name == CombatTags.CONDITION_INCAPACITATED or name == CombatTags.CONDITION_FLED:
			return true
	return false


## Todos los objetivos válidos con el menor (o mayor) rango de `field`.
static func _extreme(snapshot: Dictionary, candidates: Array, field: String, ranks: Dictionary, highest: bool) -> Array[String]:
	var best_rank: int = -1 if highest else 99
	var best: Array[String] = []
	for target_id in _valid_targets(snapshot, candidates):
		var rank: int = int(ranks.get(StringName(String(_opponent(snapshot, target_id).get(field, ""))), 0))
		if (highest and rank > best_rank) or (not highest and rank < best_rank):
			best_rank = rank
			best = [target_id]
		elif rank == best_rank:
			best.append(target_id)
	return best
