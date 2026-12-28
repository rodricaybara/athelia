extends RefCounted

## CombatExtract — Métricas por turno a partir de los datos YA recogidos (M-2C.2a). SOLO PRUEBAS.
##
## Lógica pura (sin autoloads). Lee eventos `combat_*.jsonl` y, si existe, la muestra del mismo
## combate de `sampling.jsonl`. No juega combates ni añade eventos.
##
## UN TURNO = un `action_result` final (OK o SKIPPED) de un actor en una ronda. STALE y ERROR son
## intentos del mismo turno y no cuentan. EXCEPCIÓN: la defensa del protagonista (`skill.combat.defend`)
## no emite `action_result`; esos turnos se reconstruyen con la fila de muestra sin resultado
## (`rebuilt_defends`). Sin muestra no se pueden reconstruir (en E0 no hay ninguna defensa). Categorías EXCLUYENTES, por este orden:
##   huida               intento de huir (con o sin éxito)
##   omitido_estado      aturdido o desarmado; o BROKEN que no ataca ni huye
##   ataca / mueve_ataca acción con etiqueta `attack` ejecutada, sin / con movimiento en esa ronda
##   mueve_no_ataca      se mueve y no ataca (con cualquier alcance: ver `reach`)
##   reserva_distancia   quieto, con ofensiva utilizable y ningún oponente a alcance, y al actor se le exige
##   reserva_sin_ofensiva quieto y sin acción ofensiva utilizable
##   otro                quieto: defensa/recuperación elegida pudiendo atacar (o sin dato)
##
## `reach` (turnos sin ataque, sin huida ni estado) = "<situación>|<movido 0/1>", situación:
##   distancia, distancia_inferida (SKIPPED, ver ATTACK_STAMINA), sin_ofensiva, con_objetivo,
##   sin_exigencia (no se le exige alcance), sin_muestra.
## Se le exige alcance a un rol según `config.rules.range.enforced_for` del `combat_start` de cada
## log (los roles EFECTIVOS del combate). Solo si el log no lo lleva se usa `enforce_range`, que en
## summary.json recoge únicamente lo forzado por argumento. Además se le exige al protagonista si su
## política es advance/hold/kite (SimPlayer solo ataca entonces a quien tiene a alcance).
##
## OJO: las filas de la IA (`source` = ai_request) reflejan el estado DESPUÉS de resolver la acción y
## cerrar el turno (recursos pagados, cooldown puesto, presupuesto 0). En turnos de IA solo se usan
## `in_range` y `offensive`, y solo si no hubo ataque; `budget_left`, `moved` y `reason` no son fiables.
## Las filas del protagonista se toman antes de actuar.
##
## Fuente de «ofensiva utilizable»: la muestra (`offensive`). Sin muestra: candidatas de `decision`
## (válido solo si no se le exige alcance, porque entonces el alcance no filtra candidatas); para el
## protagonista, sin muestra y sin ataque = SimPlayer no tenía ninguna y usó la defensa.

const MetricsScript = preload("res://test/tools/combat_metrics.gd")
const KINDS: Array[String] = ["player", "companion", "enemy"]
const CATEGORIES: Array[String] = ["ataca", "mueve_ataca", "mueve_no_ataca", "reserva_distancia",
	"reserva_sin_ofensiva", "omitido_estado", "huida", "otro"]
const EARLY_ROUNDS: int = 3
## Coste del ataque más caro visto en los datos (heavy_attack / precise_thrust = 15 de stamina). Sirve para
## leer los turnos SKIPPED `no_candidates`, que no tienen fila de muestra: con stamina para atacar y
## sin candidatas, lo que falta es un oponente a alcance (`distancia_inferida`).
const ATTACK_STAMINA: float = 15.0


## `sample` = objeto `sample` de sampling.jsonl ({} si no hay). `config` = {enforce_range, movement_policy}.
static func extract(lines: PackedStringArray, sample: Dictionary, config: Dictionary) -> Dictionary:
	var rec: Dictionary = {
		"rounds": 0, "end": false, "turns": {}, "reach": {}, "first": {}, "first_round": -1, "first_by": "",
		"approach": {}, "pre_turns": {}, "dealt": {}, "received": {}, "members": {}, "incap": {},
		"moves": {}, "early": {"enemy_turns": 0, "enemy_attacks": 0, "enemy_damage": 0.0, "ally_damage": 0.0},
		"reasons": {}, "sampled": not sample.is_empty(), "violations": int(sample.get("violation_count", 0)),
		"duplicate_turns": 0, "bad_lines": 0, "rebuilt_defends": 0, "unlogged_ai_turns": 0,
	}
	for kind in KINDS:
		rec["turns"][kind] = {}
		rec["reach"][kind] = {}
		rec["reasons"][kind] = {}
		rec["first"][kind] = -1
		rec["approach"][kind] = 0
		rec["pre_turns"][kind] = 0
		rec["dealt"][kind] = {"melee": 0.0, "ranged": 0.0, "other": 0.0}
		rec["received"][kind] = 0.0
		rec["members"][kind] = 0
		rec["incap"][kind] = 0
		rec["moves"][kind] = 0
	var enforced: Array = config.get("enforce_range", [])
	var policy: String = String(config.get("movement_policy", "none"))
	var side_of: Dictionary = {}

	var samples: Dictionary = {}
	for row: Dictionary in sample.get("turns", []):
		var row_key: String = "%d|%s" % [int(row["round"]), String(row["actor"])]
		if not samples.has(row_key):
			samples[row_key] = row

	var moved: Dictionary = {}
	var decided: Dictionary = {}
	var closed: Dictionary = {}
	for line in lines:
		if line.strip_edges().is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if typeof(parsed) != TYPE_DICTIONARY:
			rec["bad_lines"] += 1
			continue
		var event: Dictionary = parsed
		var actor: String = str(event.get("actor_id", ""))
		var round_n: int = int(event.get("round", 0)) if event.get("round", null) != null else 0
		var key: String = "%d|%s" % [round_n, actor]
		match String(event.get("event", "")):
			"combat_start":
				var logged: Variant = _logged_roles(event)
				if logged != null:
					enforced = logged
				var sides: Dictionary = event.get("sides", {})
				for side_name in sides:
					for entry in sides[side_name]:
						side_of[String(entry.get("id", ""))] = String(side_name)
			"move":
				moved[key] = true
				rec["moves"][MetricsScript.actor_kind(actor, side_of)] += 1
			"decision":
				_read_decision(decided, key, event)
			"action_result":
				var status: String = String(event.get("status", ""))
				if status != "OK" and status != "SKIPPED":
					continue
				if closed.has(key):
					rec["duplicate_turns"] += 1
				closed[key] = true
				_close_turn(rec, event, MetricsScript.actor_kind(actor, side_of), round_n, moved.has(key),
						samples.get(key, {}), decided.get(key, {}), enforced, policy, side_of)
			"combat_end":
				rec["end"] = true
				rec["rounds"] = int(event.get("rounds", event.get("round", 0)))
				for status_entry in event.get("statuses", []):
					var kind: String = MetricsScript.actor_kind(String(status_entry.get("id", status_entry.get("actor_id", ""))), side_of)
					rec["members"][kind] += 1
					if String(status_entry.get("status", "")) == "INCAPACITATED":
						rec["incap"][kind] += 1
	_rebuild_defends(rec, samples, closed, moved, decided, enforced, policy, side_of)
	return rec


## Roles con alcance exigido anotados en la cabecera del log, o null si no los lleva. Una lista
## vacía es un dato válido (no se exigía a nadie).
static func _logged_roles(start: Dictionary) -> Variant:
	var node: Variant = start
	for key: String in ["config", "rules", "range"]:
		node = (node as Dictionary).get(key, null)
		if not node is Dictionary:
			return null
	var roles: Variant = (node as Dictionary).get("enforced_for", null)
	return roles if roles is Array else null


static func _rebuild_defends(rec: Dictionary, samples: Dictionary, closed: Dictionary, moved: Dictionary,
		decided: Dictionary, enforced: Array, policy: String, side_of: Dictionary) -> void:
	var first_attack: int = int(rec["first"]["player"])
	for key: String in samples:
		if closed.has(key):
			continue
		var row: Dictionary = samples[key]
		if MetricsScript.actor_kind(String(row["actor"]), side_of) != "player":
			rec["unlogged_ai_turns"] += 1
			continue
		var round_n: int = int(row["round"])
		var pre: int = int(rec["pre_turns"]["player"])
		var approach: int = int(rec["approach"]["player"])
		_close_turn(rec, {"status": "OK", "action_id": "skill.combat.defend", "skill_tags": ["defense"]},
				"player", round_n, moved.has(key), row, decided.get(key, {}), enforced, policy, side_of)
		var before_first: bool = first_attack < 0 or round_n < first_attack
		rec["pre_turns"]["player"] = pre + (1 if before_first else 0)
		rec["approach"]["player"] = approach + (1 if before_first and moved.has(key) else 0)
		rec["rebuilt_defends"] += 1


static func _read_decision(decided: Dictionary, key: String, event: Dictionary) -> void:
	if not decided.has(key):
		var attack: bool = false
		for candidate in event.get("candidates", []):
			if (candidate.get("tags", []) as Array).has("attack"):
				attack = true
				break
		var summary: Dictionary = event.get("snapshot_summary", {})
		var can_pay: bool = (event.get("candidates", []) as Array).is_empty() \
				and float(summary.get("resources", {}).get("stamina", 0.0)) >= ATTACK_STAMINA \
				and not str(summary.get("conditions", [])).contains("disarm")
		decided[key] = {"attack": attack, "broken": false, "can_pay": can_pay}
	var morale: Variant = event.get("morale_state", null)
	if morale != null and String(morale).to_upper() == "BROKEN":
		decided[key]["broken"] = true


static func _close_turn(rec: Dictionary, event: Dictionary, kind: String, round_n: int, has_moved: bool,
		row: Dictionary, decision: Dictionary, enforced: Array, policy: String, side_of: Dictionary) -> void:
	var tags: Array = event.get("skill_tags", []) if event.get("skill_tags", []) is Array else []
	var action_id: String = str(event.get("action_id", ""))
	var state: bool = event.get("staggered", null) == true or event.get("disarmed", null) == true
	var fled: bool = event.get("fled", null) == true or action_id.ends_with(".flee")
	var attack: bool = String(event.get("status", "")) == "OK" and tags.has("attack") and not state and not fled
	var category: String = ""
	if fled:
		category = "huida"
	elif state:
		category = "omitido_estado"
	elif attack:
		category = "mueve_ataca" if has_moved else "ataca"
	elif bool(decision.get("broken", false)):
		category = "omitido_estado"
	else:
		var restricted: bool = enforced.has(kind) or (kind == "player" and policy != "none")
		var situation: String = _situation(kind, restricted, row, decision)
		if restricted and row.is_empty() and String(event.get("status", "")) == "SKIPPED" \
				and event.get("reason_code", null) == "no_candidates" and bool(decision.get("can_pay", false)):
			situation = "distancia_inferida"
		var reach_key: String = "%s|%d" % [situation, 1 if has_moved else 0]
		rec["reach"][kind][reach_key] = int(rec["reach"][kind].get(reach_key, 0)) + 1
		if has_moved:
			category = "mueve_no_ataca"
		elif situation == "distancia" or situation == "distancia_inferida":
			category = "reserva_distancia"
		elif situation == "sin_ofensiva":
			category = "reserva_sin_ofensiva"
		else:
			category = "otro"
	rec["turns"][kind][category] = int(rec["turns"][kind].get(category, 0)) + 1
	# Motivo del muestreo SOLO en turnos sin ataque: las filas de la IA se toman al pedirse la acción,
	# cuando Combat (conectado antes a la señal) ya la ha resuelto; tras un ataque mienten.
	if not attack and not String(row.get("reason", "")).is_empty():
		rec["reasons"][kind][row["reason"]] = int(rec["reasons"][kind].get(row["reason"], 0)) + 1

	if int(rec["first"][kind]) < 0:
		if attack:
			rec["first"][kind] = round_n
		else:
			rec["pre_turns"][kind] += 1
			if has_moved:
				rec["approach"][kind] += 1
	if attack and int(rec["first_round"]) < 0:
		rec["first_round"] = round_n
		rec["first_by"] = kind
	if kind == "enemy" and round_n <= EARLY_ROUNDS:
		rec["early"]["enemy_turns"] += 1
		if attack:
			rec["early"]["enemy_attacks"] += 1
	if not attack:
		return
	var applied: float = MetricsScript._applied(event)
	if applied <= 0.0:
		return
	var weapon: String = "ranged" if tags.has("ranged") else ("melee" if tags.has("melee") else "other")
	rec["dealt"][kind][weapon] += applied
	var targets: Array = event.get("target_ids", [])
	if not targets.is_empty():
		rec["received"][MetricsScript.actor_kind(String(targets[0]), side_of)] += applied
	if round_n <= EARLY_ROUNDS:
		rec["early"]["enemy_damage" if kind == "enemy" else "ally_damage"] += applied


static func _situation(kind: String, restricted: bool, row: Dictionary, decision: Dictionary) -> String:
	var offense: int = -1   # -1 = no se sabe
	if not row.is_empty():
		offense = int(row.get("offensive", 0))
	elif kind == "player":
		offense = 0 if not restricted else -1
	elif not restricted and not decision.is_empty():
		offense = 1 if bool(decision["attack"]) else 0
	if offense == 0:
		return "sin_ofensiva"
	if not restricted:
		return "sin_exigencia" if offense > 0 else "sin_muestra"
	if row.is_empty():
		return "sin_muestra"
	return "distancia" if (row.get("in_range", []) as Array).is_empty() else "con_objetivo"


# ================================================================ agregación

## Suma recursiva de diccionarios numéricos (bool = 0/1). Las cadenas se ignoran.
static func add_into(total: Dictionary, rec: Dictionary) -> void:
	for key in rec:
		var value: Variant = rec[key]
		if value is Dictionary:
			if not total.has(key):
				total[key] = {}
			add_into(total[key], value)
		elif value is float or value is int or value is bool:
			total[key] = float(total.get(key, 0.0)) + float(value)


## Suma de combates, más los contadores que no salen de sumar (-1 = «nunca»).
static func aggregate(records: Array) -> Dictionary:
	var sum: Dictionary = {}
	var first_sum: Dictionary = {}
	var first_n: Dictionary = {}
	var first_by: Dictionary = {}
	var no_attack: int = 0
	var max_rounds: int = 0
	for rec: Dictionary in records:
		var plain: Dictionary = rec.duplicate()
		plain.erase("first")
		plain.erase("first_round")
		add_into(sum, plain)
		max_rounds = maxi(max_rounds, int(rec["rounds"]))
		if int(rec["first_round"]) < 0:
			no_attack += 1
		else:
			first_by[rec["first_by"]] = int(first_by.get(rec["first_by"], 0)) + 1
		for kind in KINDS:
			if int(rec["first"][kind]) >= 0:
				first_sum[kind] = int(first_sum.get(kind, 0)) + int(rec["first"][kind])
				first_n[kind] = int(first_n.get(kind, 0)) + 1
	return {"combats": records.size(), "sum": sum, "first_sum": first_sum, "first_n": first_n,
		"first_by": first_by, "no_attack": no_attack, "max_rounds": max_rounds}


## Rasgos por combate para la descomposición (D).
static func pair_features(rec: Dictionary) -> Dictionary:
	var enemy: Dictionary = rec["turns"]["enemy"]
	var attacks: int = int(enemy.get("ataca", 0)) + int(enemy.get("mueve_ataca", 0))
	var turns: int = 0
	for category in enemy:
		turns += int(enemy[category])
	var ally_attacks: int = 0
	var player_attacks: int = 0
	for kind in ["player", "companion"]:
		var n: int = int(rec["turns"][kind].get("ataca", 0)) + int(rec["turns"][kind].get("mueve_ataca", 0))
		ally_attacks += n
		if kind == "player":
			player_attacks = n
	var dealt: float = 0.0
	for kind in ["player", "companion"]:
		for weapon in rec["dealt"][kind]:
			dealt += float(rec["dealt"][kind][weapon])
	var lost_distance: int = 0
	for reach_key in rec["reach"]["enemy"]:
		if String(reach_key).begins_with("distancia"):
			lost_distance += int(rec["reach"]["enemy"][reach_key])
	return {
		"rounds": int(rec["rounds"]), "enemy_turns": turns, "enemy_attacks": attacks,
		"enemy_no_attack": turns - attacks, "enemy_lost_distance": lost_distance,
		"player_attacks": player_attacks, "ally_attacks": ally_attacks, "ally_damage": dealt,
		"player_received": float(rec["received"]["player"]), "companion_received": float(rec["received"]["companion"]),
		"early_enemy_turns": int(rec["early"]["enemy_turns"]), "early_enemy_attacks": int(rec["early"]["enemy_attacks"]),
		"early_enemy_damage": float(rec["early"]["enemy_damage"]), "early_ally_damage": float(rec["early"]["ally_damage"]),
	}


## D: agrupa pares por cambio de desenlace y suma los rasgos de A y de B.
## `pairs`: [{out_a, out_b, a: rasgos, b: rasgos}]. Devuelve {grupo: {n, a: {..}, b: {..}}}.
static func decompose(pairs: Array) -> Dictionary:
	var out: Dictionary = {}
	for pair: Dictionary in pairs:
		var win_a: bool = String(pair["out_a"]) == "victory"
		var win_b: bool = String(pair["out_b"]) == "victory"
		var group: String = ("victoria" if win_a else "derrota") + "→" + ("victoria" if win_b else "derrota")
		if not out.has(group):
			out[group] = {"n": 0, "a": {}, "b": {}}
		out[group]["n"] += 1
		add_into(out[group]["a"], pair["a"])
		add_into(out[group]["b"], pair["b"])
	return out


## E: Δ(cadena) = (p1B − p1A)·p2A + p1B·(p2B − p2A), en puntos. p2 = victorias del 2.º / cadenas que llegan.
static func chain_split(n_a: int, first_a: int, win_a: int, n_b: int, first_b: int, win_b: int) -> Dictionary:
	var p1a: float = float(first_a) / float(maxi(1, n_a))
	var p1b: float = float(first_b) / float(maxi(1, n_b))
	var p2a: float = float(win_a) / float(maxi(1, first_a))
	var p2b: float = float(win_b) / float(maxi(1, first_b))
	return {"p1_a": 100.0 * p1a, "p1_b": 100.0 * p1b, "p2_a": 100.0 * p2a, "p2_b": 100.0 * p2b,
		"delta": 100.0 * (p1b * p2b - p1a * p2a), "from_first": 100.0 * (p1b - p1a) * p2a,
		"from_second": 100.0 * p1b * (p2b - p2a)}
