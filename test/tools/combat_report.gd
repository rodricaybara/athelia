class_name CombatReport
extends RefCounted

## CombatReport — Métricas sobre los .jsonl de combate (IA-5a, spec v1.7.1 §12.1). SOLO PRUEBAS.
##
## Lógica pura (sin autoloads): lee ficheros o líneas, devuelve diccionarios y texto. La
## consola la usa a través de test/tools/combat_report_cli.gd.
##
## Reglas:
##   - Las comparaciones son siempre agregadas y con el MISMO `scenario_hash`: aggregate()
##     rechaza un conjunto con hashes distintos; la agrupación por hash la hace group_by_hash().
##   - Las ejecuciones con `git_dirty` se excluyen por defecto (load_dir(include_dirty=false)).
##   - El desenlace real sale de runs.jsonl (un combate cortado queda como `defeat` en el log):
##     si existe, manda sobre `combat_end.outcome`.
##
## Los nombres de evento y de campo son los del log de IA-1b a IA-4c.

const OUTCOMES: Array[String] = ["victory", "defeat", "escaped", "cut"]
const ROUND_BUCKETS: Array[int] = [5, 8, 11, 14, 17, 20, 30, 60]


# ================================================================ lectura

## Carga todos los combate_*.jsonl de `dir_path` (más runs.jsonl si existe).
## Devuelve {records, skipped_dirty, unreadable, runs_found}.
static func load_dir(dir_path: String, include_dirty: bool = false) -> Dictionary:
	var runs_by_file: Dictionary = _load_runs(dir_path)
	var records: Array = []
	var skipped_dirty: int = 0
	var unreadable: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return {"records": records, "skipped_dirty": 0, "unreadable": ["carpeta ilegible: %s" % dir_path], "runs_found": false}
	var names: Array[String] = []
	for file_name in dir.get_files():
		if file_name.begins_with("combat_") and file_name.get_extension() == "jsonl":
			names.append(file_name)
	names.sort()
	for file_name in names:
		var text: String = FileAccess.get_file_as_string("%s/%s" % [dir_path, file_name])
		var record: Dictionary = parse_combat(text.split("\n"), file_name)
		if runs_by_file.has(file_name):
			_apply_run(record, runs_by_file[file_name])
		if record["problems"].has("combat_start ilegible") and record["hash"] == "":
			unreadable.append(file_name)
		if bool(record["git_dirty"]) and not include_dirty:
			skipped_dirty += 1
			continue
		records.append(record)
	return {"records": records, "skipped_dirty": skipped_dirty, "unreadable": unreadable, "runs_found": not runs_by_file.is_empty()}


static func _load_runs(dir_path: String) -> Dictionary:
	var result: Dictionary = {}
	var path: String = "%s/runs.jsonl" % dir_path
	if not FileAccess.file_exists(path):
		return result
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.strip_edges().is_empty():
			continue
		var run: Variant = JSON.parse_string(line)
		if typeof(run) != TYPE_DICTIONARY:
			continue
		for file_name in run.get("log_files", []):
			result[String(file_name)] = run
	return result


static func _apply_run(record: Dictionary, run: Dictionary) -> void:
	record["scenario"] = String(run.get("scenario", record["scenario"]))
	record["cut"] = bool(run.get("cut", false))
	record["outcome"] = String(run.get("outcome", record["outcome"]))


# ================================================================ un combate

## Convierte las líneas de UN combate en un registro de métricas y comprobaciones.
static func parse_combat(lines: PackedStringArray, file_name: String = "") -> Dictionary:
	var rec: Dictionary = {
		"file": file_name, "scenario": "", "hash": "", "label": "", "ai_version": "", "git_dirty": false,
		"outcome": "", "cut": false, "rounds": 0, "problems": [], "error_codes": [],
		"event_seq_gaps": 0, "decision_seq_gaps": 0, "events": 0, "bytes": 0,
		"player_hp_ratio": null, "player_down": false, "mira_down": false, "group_won_player_down": false,
		"enemies_total": 0, "enemies_fled": 0, "flee_events": 0,
		"actions": {}, "damage": {}, "hits": {}, "stamina": {}, "switches": 0, "switch_chances": 0,
		"orders": {}, "mira_order": "",
	}
	var events: Array = []
	for line in lines:
		var text: String = line.strip_edges()
		if text.is_empty():
			continue
		rec["bytes"] += text.length() + 1
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) != TYPE_DICTIONARY:
			rec["problems"].append("línea ilegible")
			continue
		events.append(parsed)
	rec["events"] = events.size()
	if events.is_empty():
		rec["problems"].append("combat_start ilegible")
		return rec

	# Integridad: event_seq 0..n-1 sin huecos; empieza combat_start y acaba combat_end.
	for i in events.size():
		if int(events[i].get("event_seq", -1)) != i:
			rec["event_seq_gaps"] += 1
	if String(events[0].get("event", "")) != "combat_start":
		rec["problems"].append("no empieza con combat_start")
	if String(events[events.size() - 1].get("event", "")) != "combat_end":
		rec["problems"].append("no acaba con combat_end")

	var profile_of: Dictionary = {}
	var side_of: Dictionary = {}
	var decision_seqs: Dictionary = {}
	var last_target: Dictionary = {}
	for event in events:
		var kind: String = String(event.get("event", ""))
		match kind:
			"combat_start":
				_read_start(rec, event, profile_of, side_of)
			"decision":
				# Quien no estaba en `sides` (refuerzos) toma el perfil de su primera decisión.
				var decision_actor: String = String(event.get("actor_id", ""))
				if not decision_actor.is_empty() and not profile_of.has(decision_actor) and event.get("profile_id", null) != null:
					profile_of[decision_actor] = String(event["profile_id"])
				if event.has("decision_seq") and event["decision_seq"] != null:
					decision_seqs[int(event["decision_seq"])] = true
				var order_id: String = String(event.get("order_id", ""))
				if not order_id.is_empty():
					rec["orders"][order_id] = int(rec["orders"].get(order_id, 0)) + 1
			"action_result":
				_read_action(rec, event, profile_of, last_target)
			"flee":
				rec["flee_events"] += 1
			"error":
				rec["error_codes"].append(String(event.get("code", "?")))
			"combat_end":
				_read_end(rec, event)
	var max_seq: int = -1
	for seq in decision_seqs:
		max_seq = maxi(max_seq, int(seq))
	for expected in range(max_seq + 1):
		if not decision_seqs.has(expected):
			rec["decision_seq_gaps"] += 1
	return rec


static func _read_start(rec: Dictionary, event: Dictionary, profile_of: Dictionary, side_of: Dictionary) -> void:
	var version: Dictionary = event.get("version", {})
	rec["hash"] = String(version.get("scenario_hash", ""))
	rec["label"] = String(version.get("run_label", ""))
	rec["ai_version"] = String(version.get("ai_version", ""))
	rec["git_dirty"] = version.get("git_dirty", false) == true
	var mira_order: Variant = event.get("mira_order", null)
	if mira_order != null:
		rec["mira_order"] = String(mira_order)
	var sides: Dictionary = event.get("sides", {})
	for side_name in sides:
		for entry in sides[side_name]:
			var entity_id: String = String(entry.get("id", ""))
			side_of[entity_id] = String(side_name)
			var profile: Variant = entry.get("profile_id", null)
			profile_of[entity_id] = String(profile) if profile != null else "player"
			if String(side_name) == "enemy":
				rec["enemies_total"] += 1


static func _read_action(rec: Dictionary, event: Dictionary, profile_of: Dictionary, last_target: Dictionary) -> void:
	if String(event.get("status", "")) != "OK":
		return
	var actor: String = String(event.get("actor_id", ""))
	var profile: String = String(profile_of.get(actor, "?"))
	var action: String = String(event.get("action_id", "?"))
	var per_profile: Dictionary = rec["actions"].get(profile, {})
	per_profile[action] = int(per_profile.get(action, 0)) + 1
	rec["actions"][profile] = per_profile
	var damage: Variant = event.get("damage", null)
	if damage is float or damage is int:
		rec["damage"][profile] = float(rec["damage"].get(profile, 0.0)) + float(damage)
	if damage is float or damage is int:
		# Solo ataques: con daño o con la etiqueta "attack" (un fallo trae daño 0).
		var tags: Array = event.get("skill_tags", []) if event.get("skill_tags", []) is Array else []
		if float(damage) > 0.0 or tags.has("attack"):
			_count_hit(rec["hits"], profile, event, float(damage))
	var cost: Variant = event.get("cost", null)
	if cost is Dictionary:
		for resource_id in cost:
			var key: String = "%s:%s" % [profile, String(resource_id)]
			rec["stamina"][key] = float(rec["stamina"].get(key, 0.0)) + float(cost[resource_id])
	var targets: Array = event.get("target_ids", [])
	if not targets.is_empty():
		var target: String = String(targets[0])
		if last_target.has(actor):
			rec["switch_chances"] += 1
			if last_target[actor] != target:
				rec["switches"] += 1
		last_target[actor] = target


## Daño por ataque (IA-5a). OJO: `damage` del log es el daño BRUTO de la tirada (antes de
## armadura y buffs). Lo que perdió el objetivo (`before.target_health` − `after.target_health`)
## es el daño APLICADO, y es el que mide el suelo de 1 y el efecto de la armadura. Se cuentan
## los dos por separado: intentos, fallos, impactos y media bruta; impactos con aplicado
## medible, su media, los que quedan al mínimo (<= 1) y sus tramos.
const HIT_BUCKETS: Array = ["1", "1-3", "3-6", "6-12", ">12"]


static func _empty_hits() -> Dictionary:
	return {"attacks": 0, "misses": 0, "hits": 0, "raw_sum": 0.0,
		"applied_hits": 0, "applied_sum": 0.0, "floor": 0, "buckets": {}}


static func _applied_damage(event: Dictionary) -> Variant:
	var before: Variant = event.get("before", null)
	var after: Variant = event.get("after", null)
	if not (before is Dictionary) or not (after is Dictionary):
		return null
	var health_before: Variant = (before as Dictionary).get("target_health", null)
	var health_after: Variant = (after as Dictionary).get("target_health", null)
	if not (health_before is float or health_before is int) or not (health_after is float or health_after is int):
		return null
	var delta: float = float(health_before) - float(health_after)
	if delta < 0.0:
		return null
	return delta


static func _count_hit(hits: Dictionary, profile: String, event: Dictionary, damage: float) -> void:
	var entry: Dictionary = hits.get(profile, _empty_hits())
	entry["attacks"] += 1
	if event.get("success", true) == false or damage <= 0.0:
		entry["misses"] += 1
	else:
		entry["hits"] += 1
		entry["raw_sum"] = float(entry["raw_sum"]) + damage
		var applied: Variant = _applied_damage(event)
		if applied != null and float(applied) > 0.0:
			var value: float = float(applied)
			entry["applied_hits"] += 1
			entry["applied_sum"] = float(entry["applied_sum"]) + value
			var bucket: String = ">12"
			if value <= 1.0001:
				entry["floor"] += 1
				bucket = "1"
			elif value <= 3.0:
				bucket = "1-3"
			elif value <= 6.0:
				bucket = "3-6"
			elif value <= 12.0:
				bucket = "6-12"
			entry["buckets"][bucket] = int(entry["buckets"].get(bucket, 0)) + 1
	hits[profile] = entry


static func _merge_hits(target: Dictionary, source: Dictionary) -> void:
	for profile in source:
		var src: Dictionary = source[profile]
		var dst: Dictionary = target.get(profile, _empty_hits())
		for key in ["attacks", "misses", "hits", "applied_hits", "floor"]:
			dst[key] += int(src[key])
		for key in ["raw_sum", "applied_sum"]:
			dst[key] = float(dst[key]) + float(src[key])
		for bucket in src["buckets"]:
			dst["buckets"][bucket] = int(dst["buckets"].get(bucket, 0)) + int(src["buckets"][bucket])
		target[profile] = dst


static func _read_end(rec: Dictionary, event: Dictionary) -> void:
	rec["outcome"] = String(event.get("outcome", ""))
	rec["rounds"] = int(event.get("rounds", 0))
	for status in event.get("statuses", []):
		var entity_id: String = String(status.get("id", ""))
		var state: String = String(status.get("status", ""))
		if entity_id == "player":
			if state == "INCAPACITATED":
				rec["player_down"] = true
			var health: Variant = status.get("health", null)
			var health_max: Variant = status.get("health_max", null)
			if (health is float or health is int) and (health_max is float or health_max is int) and float(health_max) > 0.0:
				rec["player_hp_ratio"] = float(health) / float(health_max)
		elif entity_id.begins_with("companion_") and state == "INCAPACITATED":
			rec["mira_down"] = true
		if String(status.get("side", "")) == "enemy" and state == "FLED":
			rec["enemies_fled"] += 1
	rec["group_won_player_down"] = rec["player_down"] and rec["outcome"] == "victory"


# ================================================================ agregación

## Agrupa por scenario_hash: {hash: [records]}.
static func group_by_hash(records: Array) -> Dictionary:
	var groups: Dictionary = {}
	for record in records:
		var key: String = String(record["hash"])
		if not groups.has(key):
			groups[key] = []
		groups[key].append(record)
	return groups


## Métricas agregadas de UN escenario. Con hashes distintos devuelve {"error": ...}.
static func aggregate(records: Array) -> Dictionary:
	if records.is_empty():
		return {"error": "sin combates"}
	var hash_text: String = String(records[0]["hash"])
	for record in records:
		if String(record["hash"]) != hash_text:
			return {"error": "scenario_hash distintos: no se pueden agregar (usa group_by_hash)"}

	var n: int = records.size()
	var outcomes: Dictionary = {}
	for key in OUTCOMES:
		outcomes[key] = 0
	var rounds: Array = []
	var hp_ratios: Array = []
	var counters: Dictionary = {"player_down": 0, "mira_down": 0, "group_won_player_down": 0, "with_flee": 0,
		"enemies_fled": 0, "enemies_total": 0, "switches": 0, "switch_chances": 0,
		"event_seq_gaps": 0, "decision_seq_gaps": 0, "with_problems": 0, "bytes": 0, "events": 0}
	var actions: Dictionary = {}
	var damage: Dictionary = {}
	var hit_stats: Dictionary = {}
	var resources: Dictionary = {}
	var orders: Dictionary = {}
	var error_codes: Dictionary = {}
	var scenarios: Dictionary = {}
	var versions: Dictionary = {}
	var mira_orders: Dictionary = {}

	for r in records:
		var outcome: String = String(r["outcome"])
		outcomes[outcome] = int(outcomes.get(outcome, 0)) + 1
		rounds.append(int(r["rounds"]))
		if r["player_hp_ratio"] != null:
			hp_ratios.append(float(r["player_hp_ratio"]))
		for key in ["player_down", "mira_down", "group_won_player_down"]:
			if bool(r[key]):
				counters[key] += 1
		if int(r["flee_events"]) > 0:
			counters["with_flee"] += 1
		for key in ["enemies_fled", "enemies_total", "switches", "switch_chances", "event_seq_gaps", "decision_seq_gaps", "bytes", "events"]:
			counters[key] += int(r[key])
		if not (r["problems"] as Array).is_empty() or int(r["event_seq_gaps"]) > 0 or int(r["decision_seq_gaps"]) > 0:
			counters["with_problems"] += 1
		_merge_nested(actions, r["actions"])
		for profile in r["damage"]:
			damage[profile] = float(damage.get(profile, 0.0)) + float(r["damage"][profile])
		_merge_hits(hit_stats, r["hits"])
		for key in r["stamina"]:
			resources[key] = float(resources.get(key, 0.0)) + float(r["stamina"][key])
		for key in r["orders"]:
			orders[key] = int(orders.get(key, 0)) + int(r["orders"][key])
		for code in r["error_codes"]:
			error_codes[code] = int(error_codes.get(code, 0)) + 1
		scenarios[String(r["scenario"])] = true
		versions[String(r["ai_version"])] = true
		mira_orders[String(r["mira_order"])] = true

	rounds.sort()
	hp_ratios.sort()
	return {
		"hash": hash_text,
		"scenario": ", ".join(scenarios.keys()),
		"ai_versions": versions.keys(),
		"mira_orders": mira_orders.keys(),
		"n": n,
		"outcomes": outcomes,
		"rounds": {"mean": _mean(rounds), "median": _percentile(rounds, 0.5), "p10": _percentile(rounds, 0.1),
			"p90": _percentile(rounds, 0.9), "min": rounds[0], "max": rounds[rounds.size() - 1],
			"histogram": _histogram(rounds)},
		"player_hp_ratio": {"mean": _mean(hp_ratios), "min": hp_ratios[0] if not hp_ratios.is_empty() else null,
			"p10": _percentile(hp_ratios, 0.1), "n": hp_ratios.size()},
		"counters": counters,
		"actions_by_profile": actions,
		"damage_by_profile": damage,
		"hit_stats_by_profile": hit_stats,
		"resources_spent": resources,
		"orders_used": orders,
		"error_codes": error_codes,
	}


static func _merge_nested(target: Dictionary, source: Dictionary) -> void:
	for profile in source:
		var inner: Dictionary = target.get(profile, {})
		for action in source[profile]:
			inner[action] = int(inner.get(action, 0)) + int(source[profile][action])
		target[profile] = inner


static func _mean(values: Array) -> Variant:
	if values.is_empty():
		return null
	var total: float = 0.0
	for value in values:
		total += float(value)
	return total / float(values.size())


## Percentil por vecino más cercano sobre un array ORDENADO.
static func _percentile(sorted_values: Array, fraction: float) -> Variant:
	if sorted_values.is_empty():
		return null
	var index: int = clampi(int(round(fraction * float(sorted_values.size() - 1))), 0, sorted_values.size() - 1)
	return sorted_values[index]


static func _histogram(rounds: Array) -> Dictionary:
	var result: Dictionary = {}
	for limit in ROUND_BUCKETS:
		result["<=%d" % limit] = 0
	result[">%d" % ROUND_BUCKETS[ROUND_BUCKETS.size() - 1]] = 0
	for value in rounds:
		var placed: bool = false
		for limit in ROUND_BUCKETS:
			if int(value) <= limit:
				result["<=%d" % limit] += 1
				placed = true
				break
		if not placed:
			result[">%d" % ROUND_BUCKETS[ROUND_BUCKETS.size() - 1]] += 1
	return result


# ================================================================ texto

static func pct(part: Variant, whole: Variant) -> String:
	if float(whole) <= 0.0:
		return "—"
	return "%.1f %%" % (100.0 * float(part) / float(whole))


static func render_markdown(report: Dictionary, title: String = "Informe de combates") -> String:
	var out: PackedStringArray = PackedStringArray()
	out.append("# %s" % title)
	out.append("")
	if report.has("error"):
		out.append("**Error:** %s" % report["error"])
		return "\n".join(out)
	for entry in report.get("excluded", []):
		out.append("> %s" % entry)
	for hash_text in report["groups"]:
		var g: Dictionary = report["groups"][hash_text]
		if g.has("error"):
			out.append("## %s\n\n**Error:** %s\n" % [hash_text, g["error"]])
			continue
		_render_group(out, g)
	return "\n".join(out)


static func _render_group(out: PackedStringArray, g: Dictionary) -> void:
	var n: int = int(g["n"])
	var o: Dictionary = g["outcomes"]
	var c: Dictionary = g["counters"]
	out.append("## %s  (`%s`)" % [g["scenario"], String(g["hash"]).substr(0, 12)])
	out.append("")
	out.append("N = %d · IA %s · orden de Mira: %s" % [n, ", ".join(PackedStringArray(g["ai_versions"])), ", ".join(PackedStringArray(g["mira_orders"]))])
	out.append("")
	out.append("| Métrica | Valor |")
	out.append("|---|---|")
	out.append("| Victorias | %d (%s) |" % [o["victory"], pct(o["victory"], n)])
	out.append("| Derrotas | %d (%s) |" % [o["defeat"], pct(o["defeat"], n)])
	out.append("| Huidas del protagonista | %d (%s) |" % [o["escaped"], pct(o["escaped"], n)])
	out.append("| Cortados (límite de rondas o atasco) | %d (%s) |" % [o["cut"], pct(o["cut"], n)])
	out.append("| Combates con huida de algún enemigo | %d (%s) |" % [c["with_flee"], pct(c["with_flee"], n)])
	out.append("| Enemigos huidos / total | %d / %d (%s) |" % [c["enemies_fled"], c["enemies_total"], pct(c["enemies_fled"], c["enemies_total"])])
	var rd: Dictionary = g["rounds"]
	out.append("| Rondas (media · mediana · p10-p90 · min-max) | %.1f · %s · %s-%s · %s-%s |" % [rd["mean"], rd["median"], rd["p10"], rd["p90"], rd["min"], rd["max"]])
	var hp: Dictionary = g["player_hp_ratio"]
	if hp["n"] > 0:
		out.append("| PV finales del protagonista (media · p10 · mín) | %s · %s · %s |" % [_ratio_text(hp["mean"]), _ratio_text(hp["p10"]), _ratio_text(hp["min"])])
	out.append("| Mira incapacitada | %d (%s) |" % [c["mira_down"], pct(c["mira_down"], n)])
	out.append("| Protagonista incapacitado | %d (%s) |" % [c["player_down"], pct(c["player_down"], n)])
	out.append("| Protagonista cae y el grupo gana | %d (%s) |" % [c["group_won_player_down"], pct(c["group_won_player_down"], n)])
	out.append("| Cambio de objetivo (entre acciones consecutivas) | %s |" % pct(c["switches"], c["switch_chances"]))
	out.append("")
	out.append("Distribución de rondas: " + " · ".join(PackedStringArray((rd["histogram"] as Dictionary).keys().map(func(k: String) -> String: return "%s: %d" % [k, rd["histogram"][k]]))))
	out.append("")
	out.append("**Acciones por perfil**")
	out.append("")
	var profiles: Array = (g["actions_by_profile"] as Dictionary).keys()
	profiles.sort()
	for profile in profiles:
		var parts: PackedStringArray = PackedStringArray()
		var per: Dictionary = g["actions_by_profile"][profile]
		var action_ids: Array = per.keys()
		action_ids.sort()
		for action_id in action_ids:
			parts.append("%s %d" % [String(action_id).replace("skill.", ""), per[action_id]])
		out.append("- `%s` (daño bruto total %.0f): %s" % [profile, float(g["damage_by_profile"].get(profile, 0.0)), ", ".join(parts)])
	out.append("")
	out.append("**Daño por ataque** (bruto = tirada antes de armadura; aplicado = PV que perdió el objetivo. Tramos del aplicado: 1 / 1-3 / 3-6 / 6-12 / >12)")
	out.append("")
	var hit_profiles: Array = (g["hit_stats_by_profile"] as Dictionary).keys()
	hit_profiles.sort()
	for profile in hit_profiles:
		var h: Dictionary = g["hit_stats_by_profile"][profile]
		var tramos: PackedStringArray = PackedStringArray()
		for bucket in HIT_BUCKETS:
			tramos.append(str(int(h["buckets"].get(bucket, 0))))
		var mean_raw: String = "—"
		if int(h["hits"]) > 0:
			mean_raw = "%.1f" % (float(h["raw_sum"]) / float(h["hits"]))
		var mean_applied: String = "—"
		if int(h["applied_hits"]) > 0:
			mean_applied = "%.1f" % (float(h["applied_sum"]) / float(h["applied_hits"]))
		out.append("- `%s`: fallos %d de %d (%s) · impactos %d · bruto medio %s · aplicado medio %s · al mínimo %d de %d (%s) · %s" % [
			profile, h["misses"], h["attacks"], pct(h["misses"], h["attacks"]), h["hits"], mean_raw, mean_applied,
			h["floor"], h["applied_hits"], pct(h["floor"], h["applied_hits"]), " / ".join(tramos)])
	out.append("")
	out.append("**Recursos consumidos** (por combate): " + _per_combat_text(g["resources_spent"], n))
	out.append("")
	out.append("**Órdenes en las decisiones**: " + _per_combat_text(g["orders_used"], n))
	out.append("")
	out.append("**Integridad**: huecos de `event_seq` %d · huecos de `decision_seq` %d · combates con problemas %d · eventos `error`: %s · %.1f KB por combate" % [
		c["event_seq_gaps"], c["decision_seq_gaps"], c["with_problems"], str(g["error_codes"]) if not (g["error_codes"] as Dictionary).is_empty() else "ninguno",
		float(c["bytes"]) / 1024.0 / float(n)])
	out.append("")


static func _ratio_text(value: Variant) -> String:
	if value == null:
		return "—"
	return "%.0f %%" % (100.0 * float(value))


static func _per_combat_text(values: Dictionary, n: int) -> String:
	if values.is_empty():
		return "—"
	var keys: Array = values.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for key in keys:
		parts.append("`%s` %.1f" % [key, float(values[key]) / float(n)])
	return " · ".join(parts)


## Informe completo de una carpeta: carga, agrupa por hash y agrega cada grupo.
static func build_report(dir_path: String, include_dirty: bool = false) -> Dictionary:
	var loaded: Dictionary = load_dir(dir_path, include_dirty)
	var excluded: Array = []
	if int(loaded["skipped_dirty"]) > 0:
		excluded.append("Excluidos %d combates con `git_dirty` (usa --include-dirty para incluirlos)." % loaded["skipped_dirty"])
	for entry in loaded["unreadable"]:
		excluded.append("Ilegible: %s" % entry)
	if not bool(loaded["runs_found"]):
		excluded.append("Sin runs.jsonl: el desenlace sale de combat_end (un combate cortado aparece como `defeat`).")
	var groups: Dictionary = {}
	var by_hash: Dictionary = group_by_hash(loaded["records"])
	for hash_text in by_hash:
		groups[hash_text] = aggregate(by_hash[hash_text])
	if by_hash.size() > 1:
		excluded.append("Hay %d scenario_hash distintos: se informa por separado y no se mezclan." % by_hash.size())
	return {"groups": groups, "excluded": excluded}
