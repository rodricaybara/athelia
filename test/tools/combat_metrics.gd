extends RefCounted

## CombatMetrics — Métricas de movimiento y alcance sobre los eventos actuales (M-2C.1a). SOLO PRUEBAS.
##
## Lógica pura (sin autoloads), como CombatReport: lee eventos ya parseados y devuelve diccionarios.
## Solo usa los eventos que existen hoy (`move`, `action_result`, `combat_end`): no se añade ningún
## evento de juego. Se usa con preload desde CombatReport.
##
## Por combate (`new_record` / `read_event`):
##   moves            {ally|enemy: {n, cells}}   eventos `move` y celdas recorridas (`cost`)
##   first_attack     {round, by}                primer action_result OK con etiqueta `attack` (by: player|companion|enemy)
##   damage           {side: {melee|ranged|other: daño APLICADO}}      por quien ataca
##   received_by_round {round: daño aplicado recibido por los aliados}
##   reserves         {ally|enemy: n}            action_result con `reserve` == true
##   skipped          {reason_code: n}           action_result SKIPPED por motivo
##   incap            {allies, incapacitated}    de `combat_end.statuses`
##
## Lo que los eventos NO dan (reserva por distancia frente a falta de acción ofensiva, turnos sin
## objetivo y su motivo, invariantes del tablero) sale del muestreo del simulador (BoardSampler).

const SIDES: Array[String] = ["ally", "enemy"]
const KINDS: Array[String] = ["melee", "ranged", "other"]


static func new_record() -> Dictionary:
	return {
		"moves": {"ally": {"n": 0, "cells": 0}, "enemy": {"n": 0, "cells": 0}},
		"first_attack": {"round": -1, "by": ""},
		"damage": {"ally": {"melee": 0.0, "ranged": 0.0, "other": 0.0}, "enemy": {"melee": 0.0, "ranged": 0.0, "other": 0.0}},
		"received_by_round": {},
		"reserves": {"ally": 0, "enemy": 0},
		"skipped": {},
		"incap": {"allies": 0, "incapacitated": 0},
	}


## Lado de un actor: el protagonista y los compañeros son aliados; el resto, enemigos.
static func side_of_actor(actor_id: String, side_of: Dictionary) -> String:
	if side_of.has(actor_id):
		return "enemy" if String(side_of[actor_id]) == "enemy" else "ally"
	return "ally" if (actor_id == "player" or actor_id.begins_with("companion_")) else "enemy"


static func actor_kind(actor_id: String, side_of: Dictionary) -> String:
	if actor_id == "player":
		return "player"
	return "companion" if side_of_actor(actor_id, side_of) == "ally" else "enemy"


## Lee UN evento (ya parseado) y acumula en `m`. `side_of` es {id: nombre de bando} de combat_start.
static func read_event(m: Dictionary, event: Dictionary, side_of: Dictionary) -> void:
	match String(event.get("event", "")):
		"move":
			var side: String = side_of_actor(String(event.get("actor_id", "")), side_of)
			m["moves"][side]["n"] += 1
			m["moves"][side]["cells"] += int(event.get("cost", 0))
		"action_result":
			_read_action(m, event, side_of)
		"combat_end":
			for status in event.get("statuses", []):
				if String(status.get("side", "")) == "enemy":
					continue
				m["incap"]["allies"] += 1
				if String(status.get("status", "")) == "INCAPACITATED":
					m["incap"]["incapacitated"] += 1


static func _read_action(m: Dictionary, event: Dictionary, side_of: Dictionary) -> void:
	var actor: String = String(event.get("actor_id", ""))
	var side: String = side_of_actor(actor, side_of)
	var status: String = String(event.get("status", ""))
	if status == "SKIPPED":
		var reason: String = String(event.get("reason_code", "?"))
		m["skipped"][reason] = int(m["skipped"].get(reason, 0)) + 1
	if event.get("reserve", null) == true:
		m["reserves"][side] += 1
	if status != "OK":
		return
	var tags: Array = event.get("skill_tags", []) if event.get("skill_tags", []) is Array else []
	if not tags.has("attack"):
		return
	var first: Dictionary = m["first_attack"]
	if int(first["round"]) < 0:
		first["round"] = int(event.get("round", 0))
		first["by"] = actor_kind(actor, side_of)
	var applied: float = _applied(event)
	if applied <= 0.0:
		return
	var kind: String = "ranged" if tags.has("ranged") else ("melee" if tags.has("melee") else "other")
	m["damage"][side][kind] += applied
	var targets: Array = event.get("target_ids", [])
	if not targets.is_empty() and side_of_actor(String(targets[0]), side_of) == "ally":
		var round_key: String = str(int(event.get("round", 0)))
		m["received_by_round"][round_key] = float(m["received_by_round"].get(round_key, 0.0)) + applied


## Daño aplicado: PV del objetivo antes − después (como CombatReport._applied_damage); 0 si no se sabe.
static func _applied(event: Dictionary) -> float:
	var before: Variant = event.get("before", null)
	var after: Variant = event.get("after", null)
	if not (before is Dictionary) or not (after is Dictionary):
		return 0.0
	var a: Variant = (before as Dictionary).get("target_health", null)
	var b: Variant = (after as Dictionary).get("target_health", null)
	if not (a is float or a is int) or not (b is float or b is int):
		return 0.0
	return maxf(0.0, float(a) - float(b))


# ================================================================ agregación

## Agrega los `m2c` de los registros de combate. Los CORTADOS se cuentan aparte y no entran en
## las medias de tiempo (primer ataque, daño por ronda): su duración la fija el tope, no el combate.
## `records`: registros de CombatReport.parse_combat (cada uno con `m2c`, `cut` y `run_player`/`sampling`).
static func aggregate(records: Array) -> Dictionary:
	var out: Dictionary = {
		"combats": records.size(), "cut": 0, "complete": 0,
		"moves": {"ally": {"n": 0, "cells": 0}, "enemy": {"n": 0, "cells": 0}},
		"first_attack_rounds": [], "first_attack_by": {}, "no_attack_combats": 0,
		"damage": {"ally": {"melee": 0.0, "ranged": 0.0, "other": 0.0}, "enemy": {"melee": 0.0, "ranged": 0.0, "other": 0.0}},
		"received_per_round_sum": 0.0, "rounds_sum": 0,
		"reserves": {"ally": 0, "enemy": 0}, "skipped": {},
		"incap": {"allies": 0, "incapacitated": 0},
		"player": {"waits": 0, "moves": 0, "retries": 0, "fallbacks": 0, "rejections": 0, "hp_lost": 0.0,
			"kite_retreat_attack": 0, "kite_retreat_no_attack": 0, "kite_damage_after_retreat": 0.0,
			"won_without_damage": 0, "wins": 0},
		"sampling": {"combats": 0, "turns": 0, "turns_without_target": 0, "reserve_distance": 0, "reserve_no_offense": 0,
			"without_target_by_reason": {}, "violation_combats": 0},
		"stuck": 0,
	}
	for record: Dictionary in records:
		var m: Dictionary = record.get("m2c", {})
		if m.is_empty():
			continue
		var cut: bool = bool(record.get("cut", false))
		if cut:
			out["cut"] += 1
			if String(record.get("cut_reason", "")).begins_with("player_stuck"):
				out["stuck"] += 1
		else:
			out["complete"] += 1
			if int(m["first_attack"]["round"]) < 0:
				out["no_attack_combats"] += 1
			else:
				(out["first_attack_rounds"] as Array).append(int(m["first_attack"]["round"]))
				var by: String = String(m["first_attack"]["by"])
				out["first_attack_by"][by] = int(out["first_attack_by"].get(by, 0)) + 1
			out["rounds_sum"] += int(record.get("rounds", 0))
			for round_key in m["received_by_round"]:
				out["received_per_round_sum"] += float(m["received_by_round"][round_key])
		for side in SIDES:
			out["moves"][side]["n"] += int(m["moves"][side]["n"])
			out["moves"][side]["cells"] += int(m["moves"][side]["cells"])
			out["reserves"][side] += int(m["reserves"][side])
			for kind in KINDS:
				out["damage"][side][kind] += float(m["damage"][side][kind])
		for reason in m["skipped"]:
			out["skipped"][reason] = int(out["skipped"].get(reason, 0)) + int(m["skipped"][reason])
		out["incap"]["allies"] += int(m["incap"]["allies"])
		out["incap"]["incapacitated"] += int(m["incap"]["incapacitated"])
		_add_player(out["player"], record)
		_add_sampling(out["sampling"], record.get("sampling", {}))
	return out


static func _add_player(sum: Dictionary, record: Dictionary) -> void:
	var run: Dictionary = record.get("run_player", {})
	for key in ["waits", "moves", "retries", "fallbacks", "rejections", "kite_retreat_attack", "kite_retreat_no_attack"]:
		sum[key] += int(run.get(key, 0))
	for key in ["hp_lost", "kite_damage_after_retreat"]:
		sum[key] += float(run.get(key, 0.0))
	if String(record.get("outcome", "")) == "victory" and not bool(record.get("cut", false)):
		sum["wins"] += 1
		if run.has("hp_lost") and float(run["hp_lost"]) <= 0.0:
			sum["won_without_damage"] += 1


static func _add_sampling(sum: Dictionary, sampling: Dictionary) -> void:
	if sampling.is_empty():
		return
	sum["combats"] += 1
	var counts: Dictionary = sampling.get("counts", {})
	for key in ["turns", "turns_without_target", "reserve_distance", "reserve_no_offense"]:
		sum[key] += int(counts.get(key, 0))
	var reasons: Dictionary = sampling.get("without_target_by_reason", {})
	for reason in reasons:
		sum["without_target_by_reason"][reason] = int(sum["without_target_by_reason"].get(reason, 0)) + int(reasons[reason])
	if int(sampling.get("violation_count", 0)) > 0:
		sum["violation_combats"] += 1


# ================================================================ informe

static func render(out: PackedStringArray, a: Dictionary) -> void:
	if a.is_empty() or int(a.get("combats", 0)) == 0:
		return
	var n: int = int(a["combats"])
	out.append("### Movimiento y alcance (M-2C.1a) — cuenta COMBATES (en una cadena, un combate por paso)")
	out.append("")
	out.append("| Métrica | Valor |")
	out.append("|---|---|")
	out.append("| Combates / completos / cortados por tope | %d / %d / %d (de ellos por atasco del jugador: %d) |" % [n, a["complete"], a["cut"], a["stuck"]])
	var rounds: Array = a["first_attack_rounds"]
	rounds.sort()
	out.append("| Ronda del primer ataque (media · mediana; solo completos) | %s · %s |" % [_mean_text(rounds), _median_text(rounds)])
	out.append("| Quién ataca primero | %s |" % _dict_text(a["first_attack_by"]))
	out.append("| Combates completos sin ningún ataque | %d |" % a["no_attack_combats"])
	for side in SIDES:
		var moves: Dictionary = a["moves"][side]
		out.append("| Movimientos %s (eventos `move`) · celdas | %d · %d (%.1f por combate) |" % [
			"aliados" if side == "ally" else "enemigos", moves["n"], moves["cells"], float(moves["n"]) / float(n)])
	for side in SIDES:
		var dmg: Dictionary = a["damage"][side]
		out.append("| Daño aplicado por %s: melé · distancia · otro | %.0f · %.0f · %.0f |" % [
			"aliados" if side == "ally" else "enemigos", dmg["melee"], dmg["ranged"], dmg["other"]])
	var rounds_sum: int = int(a["rounds_sum"])
	out.append("| Daño recibido por aliados por ronda (completos) | %s |" % (
			"%.1f" % (float(a["received_per_round_sum"]) / float(rounds_sum)) if rounds_sum > 0 else "—"))
	out.append("| Tasa de aliados incapacitados al terminar | %d / %d (%s) |" % [
			a["incap"]["incapacitated"], a["incap"]["allies"],
			"%.1f %%" % (100.0 * float(a["incap"]["incapacitated"]) / float(a["incap"]["allies"])) if int(a["incap"]["allies"]) > 0 else "—"])
	out.append("| Reservas de la IA (`reserve`): aliados · enemigos | %d · %d |" % [a["reserves"]["ally"], a["reserves"]["enemy"]])
	out.append("| `SKIPPED` por motivo | %s |" % _dict_text(a["skipped"]))
	var p: Dictionary = a["player"]
	out.append("| Protagonista: waits · moves · reintentos · fallbacks · rechazos | %d · %d · %d · %d · %d |" % [
			p["waits"], p["moves"], p["retries"], p["fallbacks"], p["rejections"]])
	if int(p["kite_retreat_attack"]) + int(p["kite_retreat_no_attack"]) > 0 or int(p["wins"]) > 0:
		out.append("| kite: se aleja y ataca · se aleja sin atacar · daño recibido tras alejarse | %d · %d · %.0f |" % [
				p["kite_retreat_attack"], p["kite_retreat_no_attack"], p["kite_damage_after_retreat"]])
		out.append("| Victorias (combates) · sin que el protagonista pierda PV | %d · %d |" % [p["wins"], p["won_without_damage"]])
	var s: Dictionary = a["sampling"]
	if int(s["combats"]) > 0:
		out.append("| Muestreo: combates · turnos muestreados · turnos sin objetivo a alcance | %d · %d · %d |" % [s["combats"], s["turns"], s["turns_without_target"]])
		out.append("| Turnos sin objetivo por motivo | %s |" % _dict_text(s["without_target_by_reason"]))
		out.append("| Reserva por distancia (sin objetivo con acción ofensiva) · por falta de acción ofensiva | %d · %d |" % [s["reserve_distance"], s["reserve_no_offense"]])
		out.append("| **Invariantes del tablero: combates con alguna violación** | %d |" % s["violation_combats"])
	else:
		out.append("| Muestreo | no activado en esta serie: sin turnos sin objetivo ni invariantes |")
	out.append("")


static func _mean_text(sorted_values: Array) -> String:
	if sorted_values.is_empty():
		return "—"
	var total: float = 0.0
	for value in sorted_values:
		total += float(value)
	return "%.1f" % (total / float(sorted_values.size()))


static func _median_text(sorted_values: Array) -> String:
	return "—" if sorted_values.is_empty() else str(sorted_values[int(sorted_values.size() * 0.5)])


static func _dict_text(values: Dictionary) -> String:
	if values.is_empty():
		return "—"
	var keys: Array = values.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for key in keys:
		parts.append("%s %s" % [key, values[key]])
	return ", ".join(parts)
