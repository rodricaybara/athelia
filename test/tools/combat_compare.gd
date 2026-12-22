extends RefCounted

## CombatCompare — Comparación EMPAREJADA de dos series del simulador (M-2C.1b). SOLO PRUEBAS.
##
## Lógica pura (sin autoloads), como CombatReport. Compara una serie A (referencia, p. ej. E0) con
## una serie B (la misma matriz con interruptores encendidos).
##
## UNIDAD DE EMPAREJADO (derivada de combat_sim_runner.gd):
##   - La semilla de un combate es seed_base + índice, IGUAL para todos los escenarios de la serie;
##     en una cadena, el paso k usa run_seed + k * 100000. Con el mismo --seed-base, dos series
##     comparten semilla por (escenario, índice).
##   - Clave de emparejado = "<escenario>#<índice>" (para una cadena, el id de la cadena). Dos
##     registros con la misma clave pero semilla distinta NO se emparejan (se cuentan aparte).
##     En una cadena, runs.jsonl guarda la semilla del ÚLTIMO paso jugado: se resta (pasos − 1) × 100000.
##   - Niveles: "run" (combate suelto, o cadena completa), y en cadenas además "first" (primer
##     combate) y "second" (segundo). El segundo SOLO se compara si el primero tuvo el MISMO
##     desenlace en A y en B: si cambia, el segundo parte de un estado distinto y no es comparable.
##
## "Victoria" = outcome "victory" y no cortado. Todo lo demás (derrota, huida, cortado) es "no victoria".
## Una diferencia menor que `threshold` puntos (7 por defecto) se marca NO CONCLUYENTE: 7 puntos es una
## referencia práctica de la decisión Q8, no una frontera estadística. El error estándar es orientativo.

const ReportScript = preload("res://test/tools/combat_report.gd")
const PRACTICAL_POINTS: float = 7.0
const FEW_CHANGES: int = 5          # hasta este número de combates cambiados se habla de «pocos combates»
const PATTERN_SHARE: float = 0.5    # parte de los cambiados que comparte firma para hablar de patrón repetido
const OUTPUT_ROOT: String = "user://logs/combat_sim"
const CHAIN_STEP_SEED_STRIDE: int = 100000   # el paso k de una cadena usa run_seed + k * 100000 (combat_sim_runner.gd)
const VERDICT_NONE: String = "no concluyente"
const VERDICT_PRACTICAL: String = "supera la referencia práctica (no es prueba estadística)"
const VERDICT_EMPTY: String = "sin datos"


# ================================================================ carga

## Carpeta de una serie: etiqueta (user://logs/combat_sim/<etiqueta>) o ruta completa.
static func resolve_dir(arg: String) -> String:
	if arg.contains("/") or arg.contains("\\") or arg.contains(":"):
		return arg
	return "%s/%s" % [OUTPUT_ROOT, arg]


## Lee runs.jsonl y los combat_*.jsonl de una carpeta y construye la serie.
static func load_series(dir_path: String) -> Dictionary:
	var runs: Array = []
	var path: String = "%s/runs.jsonl" % dir_path
	if FileAccess.file_exists(path):
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().is_empty():
				continue
			var parsed: Variant = JSON.parse_string(line)
			if typeof(parsed) == TYPE_DICTIONARY:
				runs.append(parsed)
	var loaded: Dictionary = ReportScript.load_dir(dir_path, true)
	var by_file: Dictionary = {}
	var dirty: int = 0
	for record: Dictionary in loaded["records"]:
		by_file[String(record["file"])] = record
		if bool(record["git_dirty"]):
			dirty += 1
	var series: Dictionary = build_series(runs, by_file)
	series["dir"] = dir_path
	series["git_dirty_combats"] = dirty
	series["runs_found"] = not runs.is_empty()
	return series


## Construye la serie desde registros de runs.jsonl y {fichero: registro de CombatReport.parse_combat}.
## Devuelve {runs: {clave: run}, by_scenario: {escenario: [claves]}, duplicates}.
static func build_series(runs: Array, records_by_file: Dictionary) -> Dictionary:
	var by_key: Dictionary = {}
	var by_scenario: Dictionary = {}
	var duplicates: int = 0
	for raw: Dictionary in runs:
		var scenario: String = String(raw.get("scenario", ""))
		var index: int = int(raw.get("index", 0))
		var key: String = "%s#%d" % [scenario, index]
		if by_key.has(key):
			duplicates += 1
			continue
		var files: Array = raw.get("log_files", [])
		var chain_steps: Array = raw.get("chain_steps", [])
		var steps: Array = []
		if chain_steps.is_empty():
			steps.append(_make_step(scenario, String(raw.get("outcome", "")), int(raw.get("rounds", 0)), _file_at(files, 0), records_by_file))
		else:
			for i in chain_steps.size():
				var step: Dictionary = chain_steps[i]
				steps.append(_make_step(String(step.get("scenario", "")), String(step.get("outcome", "")),
					int(step.get("rounds", 0)), _file_at(files, i), records_by_file))
		# runs.jsonl guarda en una cadena la semilla del ULTIMO paso jugado (run_seed + k * 100000): se vuelve a la
		# semilla base de la cadena. Si no, dos cadenas que llegan a pasos distintos no se emparejarian nunca.
		var base_seed: int = int(raw.get("seed", -1))
		if not chain_steps.is_empty() and base_seed >= 0:
			base_seed -= (chain_steps.size() - 1) * CHAIN_STEP_SEED_STRIDE
		by_key[key] = {
			"key": key, "scenario": scenario, "index": index, "seed": base_seed,
			"outcome": String(raw.get("outcome", "")), "cut": bool(raw.get("cut", false)),
			"is_chain": not chain_steps.is_empty(), "steps": steps,
		}
		if not by_scenario.has(scenario):
			by_scenario[scenario] = []
		(by_scenario[scenario] as Array).append(key)
	return {"runs": by_key, "by_scenario": by_scenario, "duplicates": duplicates}


static func _file_at(files: Array, index: int) -> String:
	return String(files[index]) if index < files.size() else ""


static func _make_step(scenario: String, outcome: String, rounds: int, file_name: String, records_by_file: Dictionary) -> Dictionary:
	var rec: Dictionary = records_by_file.get(file_name, {})
	return {"scenario": scenario, "outcome": outcome, "rounds": rounds, "file": file_name, "mech": _mech(rec, rounds)}


## Rasgos mecánicos de un combate, sacados de `m2c` (los eventos existentes). {} si no hay log.
static func _mech(rec: Dictionary, rounds: int) -> Dictionary:
	if rec.is_empty() or not rec.has("m2c"):
		return {}
	var m: Dictionary = rec["m2c"]
	return {
		"ally_cells": int(m["moves"]["ally"]["cells"]), "enemy_cells": int(m["moves"]["enemy"]["cells"]),
		"res_ally": int(m["reserves"]["ally"]), "res_enemy": int(m["reserves"]["enemy"]),
		"first_round": int(m["first_attack"]["round"]), "first_by": String(m["first_attack"]["by"]),
		"rounds": rounds,
	}


static func _is_win(outcome: String, cut: bool = false) -> bool:
	return outcome == "victory" and not cut


# ================================================================ comparación

static func compare(a: Dictionary, b: Dictionary, threshold: float = PRACTICAL_POINTS) -> Dictionary:
	var names: Dictionary = {}
	for scenario in (a["by_scenario"] as Dictionary):
		names[scenario] = true
	for scenario in (b["by_scenario"] as Dictionary):
		names[scenario] = true
	var ordered: Array = names.keys()
	ordered.sort()
	var result: Dictionary = {"threshold": threshold, "scenarios": {}, "warnings": []}
	for tag in ["a", "b"]:
		var series: Dictionary = a if tag == "a" else b
		if int(series.get("git_dirty_combats", 0)) > 0:
			result["warnings"].append("La serie %s tiene %d combates con git_dirty: NO cuenta como medición." % [tag.to_upper(), int(series["git_dirty_combats"])])
		if int(series.get("duplicates", 0)) > 0:
			result["warnings"].append("La serie %s repite %d claves (escenario, índice): se usó la primera." % [tag.to_upper(), int(series["duplicates"])])
		if series.has("runs_found") and not bool(series["runs_found"]):
			result["warnings"].append("La serie %s no tiene runs.jsonl." % tag.to_upper())
	for scenario: String in ordered:
		result["scenarios"][scenario] = _compare_scenario(scenario, a, b, threshold)
	return result


## M-2C.2a: el emparejado, separado para que otras herramientas usen la MISMA unidad.
## Devuelve {keys_a, keys_b, pairs: [{key, a, b}], only_a, only_b, seed_mismatch}.
static func match_runs(scenario: String, a: Dictionary, b: Dictionary) -> Dictionary:
	var keys_a: Array = (a["by_scenario"] as Dictionary).get(scenario, [])
	var keys_b: Array = (b["by_scenario"] as Dictionary).get(scenario, [])
	var pairs: Array = []
	var only_a: Array = []
	var only_b: Array = []
	var seed_mismatch: Array = []
	var set_b: Dictionary = {}
	for key in keys_b:
		set_b[key] = true
	var set_a: Dictionary = {}
	for key in keys_a:
		set_a[key] = true
	var sorted_a: Array = keys_a.duplicate()
	sorted_a.sort_custom(func(x: String, y: String) -> bool: return int(a["runs"][x]["index"]) < int(a["runs"][y]["index"]))
	for key: String in sorted_a:
		if not set_b.has(key):
			only_a.append(key)
			continue
		var run_a: Dictionary = a["runs"][key]
		var run_b: Dictionary = b["runs"][key]
		if int(run_a["seed"]) != int(run_b["seed"]):
			seed_mismatch.append(key)
			continue
		pairs.append({"key": key, "a": run_a, "b": run_b})
	for key in keys_b:
		if not set_a.has(key):
			only_b.append(key)
	return {"keys_a": keys_a, "keys_b": keys_b, "pairs": pairs, "only_a": only_a, "only_b": only_b,
		"seed_mismatch": seed_mismatch}


static func _compare_scenario(scenario: String, a: Dictionary, b: Dictionary, threshold: float) -> Dictionary:
	var matched: Dictionary = match_runs(scenario, a, b)
	var keys_a: Array = matched["keys_a"]
	var keys_b: Array = matched["keys_b"]
	var pairs: Array = matched["pairs"]
	var only_a: Array = matched["only_a"]
	var only_b: Array = matched["only_b"]
	var seed_mismatch: Array = matched["seed_mismatch"]
	var is_chain: bool = false
	for pair: Dictionary in pairs:
		if bool(pair["a"]["is_chain"]):
			is_chain = true
			break
	var out: Dictionary = {
		"is_chain": is_chain, "n_a": keys_a.size(), "n_b": keys_b.size(), "matched": pairs.size(),
		"only_a": only_a.size(), "only_b": only_b.size(), "seed_mismatch": seed_mismatch.size(),
		"only_a_examples": only_a.slice(0, 5), "only_b_examples": only_b.slice(0, 5),
		"levels": {},
	}
	# Nivel "run": combate suelto o cadena completa
	var run_pairs: Array = []
	for pair: Dictionary in pairs:
		run_pairs.append(_pair_entry(pair["key"], String(pair["a"]["outcome"]), bool(pair["a"]["cut"]), String(pair["b"]["outcome"]), bool(pair["b"]["cut"]),
			_last_mech(pair["a"]), _last_mech(pair["b"])))
	out["levels"]["run"] = _level(run_pairs, _series_wins(a, keys_a, "run"), _series_wins(b, keys_b, "run"), keys_a.size(), keys_b.size(), threshold)
	if is_chain:
		var first_pairs: Array = []
		var second_pairs: Array = []
		var skipped_first_changed: int = 0
		for pair: Dictionary in pairs:
			var steps_a: Array = pair["a"]["steps"]
			var steps_b: Array = pair["b"]["steps"]
			if steps_a.is_empty() or steps_b.is_empty():
				continue
			var s1a: Dictionary = steps_a[0]
			var s1b: Dictionary = steps_b[0]
			first_pairs.append(_pair_entry(pair["key"], String(s1a["outcome"]), false, String(s1b["outcome"]), false, s1a["mech"], s1b["mech"]))
			if String(s1a["outcome"]) != String(s1b["outcome"]):
				skipped_first_changed += 1
				continue
			if steps_a.size() > 1 and steps_b.size() > 1:
				var s2a: Dictionary = steps_a[1]
				var s2b: Dictionary = steps_b[1]
				second_pairs.append(_pair_entry(pair["key"], String(s2a["outcome"]), false, String(s2b["outcome"]), false, s2a["mech"], s2b["mech"]))
		out["levels"]["first"] = _level(first_pairs, _series_wins(a, keys_a, "first"), _series_wins(b, keys_b, "first"), keys_a.size(), keys_b.size(), threshold)
		var second_level: Dictionary = _level(second_pairs, _series_wins(a, keys_a, "second"), _series_wins(b, keys_b, "second"),
			_series_reached(a, keys_a, 1), _series_reached(b, keys_b, 1), threshold)
		second_level["skipped_first_changed"] = skipped_first_changed
		out["levels"]["second"] = second_level
	return out


static func _last_mech(run: Dictionary) -> Dictionary:
	var steps: Array = run["steps"]
	return {} if steps.is_empty() else (steps[steps.size() - 1] as Dictionary)["mech"]


static func _pair_entry(key: String, out_a: String, cut_a: bool, out_b: String, cut_b: bool, mech_a: Dictionary, mech_b: Dictionary) -> Dictionary:
	return {"key": key, "out_a": out_a, "out_b": out_b, "win_a": _is_win(out_a, cut_a), "win_b": _is_win(out_b, cut_b),
		"mech_a": mech_a, "mech_b": mech_b}


## Victorias de la serie ENTERA (no solo las emparejadas) en un nivel.
static func _series_wins(series: Dictionary, keys: Array, level: String) -> int:
	var wins: int = 0
	for key in keys:
		var run: Dictionary = series["runs"][key]
		var steps: Array = run["steps"]
		match level:
			"run":
				if _is_win(String(run["outcome"]), bool(run["cut"])):
					wins += 1
			"first":
				if not steps.is_empty() and String((steps[0] as Dictionary)["outcome"]) == "victory":
					wins += 1
			"second":
				if steps.size() > 1 and String((steps[1] as Dictionary)["outcome"]) == "victory":
					wins += 1
	return wins


static func _series_reached(series: Dictionary, keys: Array, step_index: int) -> int:
	var reached: int = 0
	for key in keys:
		if (series["runs"][key]["steps"] as Array).size() > step_index:
			reached += 1
	return reached


## Estadísticas de un nivel. `pairs`: combates emparejados comparables. `n_full_*`: tamaño de la serie entera.
static func _level(pairs: Array, wins_full_a: int, wins_full_b: int, n_full_a: int, n_full_b: int, threshold: float) -> Dictionary:
	var n: int = pairs.size()
	var wins_a: int = 0
	var wins_b: int = 0
	var win_to_loss: Array = []
	var loss_to_win: Array = []
	var outcome_changed: int = 0
	for pair: Dictionary in pairs:
		wins_a += 1 if bool(pair["win_a"]) else 0
		wins_b += 1 if bool(pair["win_b"]) else 0
		if String(pair["out_a"]) != String(pair["out_b"]):
			outcome_changed += 1
		if bool(pair["win_a"]) and not bool(pair["win_b"]):
			win_to_loss.append(pair)
		elif not bool(pair["win_a"]) and bool(pair["win_b"]):
			loss_to_win.append(pair)
	var c10: int = win_to_loss.size()
	var c01: int = loss_to_win.size()
	var level: Dictionary = {
		"matched": n, "wins_a": wins_a, "wins_b": wins_b,
		"win_to_loss": c10, "loss_to_win": c01, "both_win": wins_a - c10, "both_not_win": n - wins_a - c01,
		"outcome_changed": outcome_changed,
		"full": {"n_a": n_full_a, "wins_a": wins_full_a, "n_b": n_full_b, "wins_b": wins_full_b},
		"threshold": threshold,
	}
	if n == 0:
		level["verdict"] = VERDICT_EMPTY
		level["diff_points"] = null
		return level
	var rate_a: float = 100.0 * float(wins_a) / float(n)
	var rate_b: float = 100.0 * float(wins_b) / float(n)
	var diff: float = rate_b - rate_a
	var mean: float = float(c01 - c10) / float(n)
	var variance: float = maxf(0.0, float(c10 + c01) / float(n) - mean * mean)
	level["rate_a"] = rate_a
	level["rate_b"] = rate_b
	level["diff_points"] = diff
	level["se_paired_points"] = 100.0 * sqrt(variance / float(n))
	if n_full_a > 0 and n_full_b > 0:
		var pa: float = float(wins_full_a) / float(n_full_a)
		var pb: float = float(wins_full_b) / float(n_full_b)
		level["rate_full_a"] = 100.0 * pa
		level["rate_full_b"] = 100.0 * pb
		level["diff_full_points"] = 100.0 * (pb - pa)
		level["se_unpaired_points"] = 100.0 * sqrt(pa * (1.0 - pa) / float(n_full_a) + pb * (1.0 - pb) / float(n_full_b))
	level["verdict"] = VERDICT_PRACTICAL if absf(diff) >= threshold else VERDICT_NONE
	level["mechanism"] = _mechanism(win_to_loss, loss_to_win)
	return level


# ================================================================ mecanismo

static func _sign(delta: float) -> String:
	if delta > 0.0:
		return "+"
	return "-" if delta < 0.0 else "="


## ¿La diferencia viene de pocos combates o de un patrón repetido? Firma de cada combate cambiado:
## signo del cambio (B − A) en celdas aliadas y enemigas recorridas, en reservas aliadas y enemigas, en la
## ronda del primer ataque, y quién ataca primero (A→B). Orientativo: son rasgos de los eventos existentes.
static func _mechanism(win_to_loss: Array, loss_to_win: Array) -> Dictionary:
	var changed: Array = []
	for pair: Dictionary in win_to_loss:
		changed.append({"dir": "win→loss", "pair": pair})
	for pair: Dictionary in loss_to_win:
		changed.append({"dir": "loss→win", "pair": pair})
	var total: int = changed.size()
	var out: Dictionary = {"changed": total, "few": total <= FEW_CHANGES, "top_signatures": [], "pattern_repeated": false, "mean_deltas": {}}
	if total == 0:
		return out
	var signatures: Dictionary = {}
	var sums: Dictionary = {}
	var with_logs: int = 0
	for entry: Dictionary in changed:
		var pair: Dictionary = entry["pair"]
		var ma: Dictionary = pair["mech_a"]
		var mb: Dictionary = pair["mech_b"]
		var signature: String
		if ma.is_empty() or mb.is_empty():
			signature = "%s · sin log" % entry["dir"]
		else:
			with_logs += 1
			signature = "%s · mov aliados %s · mov enemigos %s · reservas aliadas %s · reservas enemigas %s · 1.er ataque %s→%s (ronda %s)" % [
				entry["dir"], _sign(float(mb["ally_cells"]) - float(ma["ally_cells"])), _sign(float(mb["enemy_cells"]) - float(ma["enemy_cells"])),
				_sign(float(mb["res_ally"]) - float(ma["res_ally"])), _sign(float(mb["res_enemy"]) - float(ma["res_enemy"])),
				String(ma["first_by"]), String(mb["first_by"]), _sign(float(mb["first_round"]) - float(ma["first_round"]))]
			for feature in ["ally_cells", "enemy_cells", "res_ally", "res_enemy", "rounds"]:
				var bucket: String = "%s|%s" % [entry["dir"], feature]
				sums[bucket] = float(sums.get(bucket, 0.0)) + float(mb[feature]) - float(ma[feature])
		signatures[signature] = int(signatures.get(signature, 0)) + 1
	var ranked: Array = signatures.keys()
	ranked.sort_custom(func(x: String, y: String) -> bool:
		return int(signatures[x]) > int(signatures[y]) or (int(signatures[x]) == int(signatures[y]) and x < y))
	for i in mini(3, ranked.size()):
		out["top_signatures"].append({"signature": ranked[i], "count": signatures[ranked[i]], "share": float(signatures[ranked[i]]) / float(total)})
	var top_share: float = float(signatures[ranked[0]]) / float(total)
	out["pattern_repeated"] = total > FEW_CHANGES and top_share >= PATTERN_SHARE
	out["with_logs"] = with_logs
	var counts: Dictionary = {"win→loss": win_to_loss.size(), "loss→win": loss_to_win.size()}
	for bucket: String in sums:
		var direction: String = bucket.split("|")[0]
		out["mean_deltas"][bucket] = float(sums[bucket]) / float(maxi(1, int(counts[direction])))
	return out


# ================================================================ texto

static func render_markdown(result: Dictionary, title: String = "Comparación emparejada") -> String:
	var out: PackedStringArray = PackedStringArray()
	out.append("# %s" % title)
	out.append("")
	out.append("Diferencia = B − A, en puntos de victoria, sobre los combates emparejados (misma semilla, escenario y posición). Menos de %.0f puntos = **no concluyente** (referencia práctica, no prueba estadística). El error estándar es orientativo." % float(result["threshold"]))
	out.append("")
	for warning in result.get("warnings", []):
		out.append("> %s" % warning)
	for scenario in result["scenarios"]:
		var s: Dictionary = result["scenarios"][scenario]
		out.append("## %s" % scenario)
		out.append("")
		out.append("Serie A: %d · serie B: %d · emparejados: %d · solo en A: %d · solo en B: %d · semilla distinta: %d" % [
			s["n_a"], s["n_b"], s["matched"], s["only_a"], s["only_b"], s["seed_mismatch"]])
		out.append("")
		out.append("| Nivel | Emparejados | Victorias A → B | Dif. (puntos) | EE (puntos) | Victoria→derrota | Derrota→victoria | Desenlace cambiado | Veredicto |")
		out.append("|---|---|---|---|---|---|---|---|---|")
		for level_name in ["run", "first", "second"]:
			if not (s["levels"] as Dictionary).has(level_name):
				continue
			var lv: Dictionary = s["levels"][level_name]
			var label: String = {"run": "cadena completa" if bool(s["is_chain"]) else "combate", "first": "primer combate", "second": "segundo combate"}[level_name]
			if lv["diff_points"] == null:
				out.append("| %s | 0 | — | — | — | — | — | — | %s |" % [label, lv["verdict"]])
				continue
			out.append("| %s | %d | %.1f %% → %.1f %% | %+.1f | %.1f | %d | %d | %d | %s |" % [
				label, lv["matched"], lv["rate_a"], lv["rate_b"], lv["diff_points"], lv["se_paired_points"],
				lv["win_to_loss"], lv["loss_to_win"], lv["outcome_changed"], lv["verdict"]])
			if level_name == "second":
				out.append("| | | | | | | | | segundo no comparado por primer combate cambiado: %d |" % int(lv.get("skipped_first_changed", 0)))
		out.append("")
		for level_name in ["run", "first", "second"]:
			if not (s["levels"] as Dictionary).has(level_name):
				continue
			var mech: Dictionary = (s["levels"][level_name] as Dictionary).get("mechanism", {})
			if mech.is_empty() or int(mech["changed"]) == 0:
				continue
			var head: String = "pocos combates" if bool(mech["few"]) else ("patrón repetido" if bool(mech["pattern_repeated"]) else "sin patrón dominante")
			out.append("Cambiados en «%s»: %d → %s." % [level_name, mech["changed"], head])
			for entry in mech["top_signatures"]:
				out.append("- %d (%.0f %%): %s" % [entry["count"], 100.0 * float(entry["share"]), entry["signature"]])
		out.append("")
	return "\n".join(out)
