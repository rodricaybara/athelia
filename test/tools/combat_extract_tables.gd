extends RefCounted

## CombatExtractTables — Tablas A–F de M-2C.2a a partir de las cachés de CombatExtractCli. SOLO PRUEBAS.
## El emparejado de D usa CombatCompare.build_series/match_runs (misma unidad que M-2C.1b).

const Extract = preload("res://test/tools/combat_extract.gd")
const Compare = preload("res://test/tools/combat_compare.gd")

## Victorias publicadas en M-2C.1b, para comprobar la extracción: [all, chain, nopot].
const PUBLISHED: Dictionary = {
	"E0_none": [1437, 131, 9], "E1a_advance": [1437, 138, 15], "E1b_advance": [1429, 141, 12],
	"E1b_hold": [1103, 60, 1], "E2_advance": [1429, 141, 12], "E3_advance": [1454, 159, 40],
	"E3_hold": [757, 6, 0], "E3_none": [763, 3, 0],
}
const DECOMPOSE_A: String = "E0_none"
const DECOMPOSE_B: String = "E3_advance"
const FEATURES: Array = [["rounds", "rondas"], ["enemy_turns", "turnos enemigos"], ["enemy_attacks", "ataques enemigos"],
	["enemy_no_attack", "turnos enemigos sin ataque"], ["enemy_lost_distance", "de ellos por distancia"],
	["player_attacks", "ataques del protagonista"], ["ally_attacks", "ataques de aliados"],
	["ally_damage", "daño de aliados"], ["player_received", "daño recibido protagonista"],
	["companion_received", "daño recibido compañeros"]]


static func build(series: Dictionary, root: String) -> Dictionary:
	var rows: Array = []   # [{label, config, group, scenario, records}]
	for label: String in series:
		rows.append_array(_rows_of(label, series[label]))
	var data: Dictionary = {"checks": _checks(series, root), "rows": {}, "decomposition": {}, "chain": {}}
	for row: Dictionary in rows:
		var agg: Dictionary = Extract.aggregate(row["records"])
		data["rows"]["%s|%s" % [row["label"], row["scenario"]]] = agg
		row["agg"] = agg
	var md: PackedStringArray = PackedStringArray(["# M-2C.2a — tablas", "",
		"Unidades: «combates» = un log (en una cadena, un combate por paso). Turnos = `action_result` finales. Generado por `test/tools/combat_extract_cli.gd`.", ""])
	_checks_table(md, data["checks"])
	_table_a(md, rows)
	_table_b(md, rows)
	_table_c(md, rows)
	_table_d(md, series, data)
	_table_e(md, series, data)
	_table_f(md, rows)
	return {"markdown": "\n".join(md) + "\n", "data": data}


static func _config_of(label: String) -> String:
	return label.trim_prefix("m2c1b_").left(label.trim_prefix("m2c1b_").rfind("_"))


static func _group_of(label: String) -> String:
	return label.get_slice("_", label.get_slice_count("_") - 1)


static func _rows_of(label: String, cached: Dictionary) -> Array:
	var buckets: Dictionary = {}
	var total: Array = []
	var group: String = _group_of(label)
	for run: Dictionary in cached["runs"]:
		var files: Array = run.get("log_files", [])
		var steps: Array = run.get("chain_steps", [])
		for i in files.size():
			var scenario: String = String(run.get("scenario", ""))
			if not steps.is_empty():
				scenario = "paso %d (%s)" % [i + 1, String(steps[i].get("scenario", ""))]
			if not buckets.has(scenario):
				buckets[scenario] = []
			var record: Dictionary = cached["records"][files[i]]
			(buckets[scenario] as Array).append(record)
			total.append(record)
	var names: Array = buckets.keys()
	names.sort()
	var rows: Array = []
	for scenario in names:
		rows.append({"label": label, "config": _config_of(label), "group": group, "scenario": scenario, "records": buckets[scenario]})
	rows.append({"label": label, "config": _config_of(label), "group": group, "scenario": "TOTAL", "records": total})
	return rows


# ---------------------------------------------------------------- comprobaciones

static func _checks(series: Dictionary, root: String) -> Array:
	var out: Array = []
	for label: String in series:
		var cached: Dictionary = series[label]
		var wins: int = 0
		for run: Dictionary in cached["runs"]:
			if String(run.get("outcome", "")) == "victory" and not bool(run.get("cut", false)):
				wins += 1
		var moves: Array = [0, 0]   # aliados, enemigos
		var missing_end: int = 0
		var duplicates: int = 0
		var bad: int = 0
		var violations: int = 0
		var rebuilt: int = 0
		var unlogged: int = 0
		for file_name in cached["records"]:
			var rec: Dictionary = cached["records"][file_name]
			moves[0] += int(rec["moves"]["player"]) + int(rec["moves"]["companion"])
			moves[1] += int(rec["moves"]["enemy"])
			missing_end += 0 if bool(rec["end"]) else 1
			duplicates += int(rec["duplicate_turns"])
			bad += int(rec["bad_lines"])
			violations += int(rec["violations"])
			rebuilt += int(rec["rebuilt_defends"])
			unlogged += int(rec["unlogged_ai_turns"])
		var published: Array = PUBLISHED.get(_config_of(label), [])
		var expected: int = -1 if published.is_empty() else int(published[["all", "chain", "nopot"].find(_group_of(label))])
		var report: Variant = null
		var report_path: String = "%s/%s/report.json" % [root, label]
		if FileAccess.file_exists(report_path):
			report = JSON.parse_string(FileAccess.get_file_as_string(report_path))
		var expected_moves: Array = []
		if report is Dictionary:
			expected_moves = [0, 0]
			for group_key in report.get("groups", {}):
				var m: Dictionary = report["groups"][group_key].get("m2c", {})
				if m.is_empty():
					continue
				expected_moves[0] += int(m["moves"]["ally"]["n"])
				expected_moves[1] += int(m["moves"]["enemy"]["n"])
		out.append({"label": label, "combats": cached["records"].size(), "wins": wins, "published": expected,
			"moves": moves, "report_moves": expected_moves, "missing_end": missing_end,
			"duplicate_turns": duplicates, "bad_lines": bad, "violations": violations, "rebuilt": rebuilt, "unlogged": unlogged,
			"commit": String(cached["config"].get("git", {}).get("commit", "?")),
			"sampling": bool(cached["config"].get("sampling", false))})
	return out


static func _checks_table(md: PackedStringArray, checks: Array) -> void:
	md.append("## 0. Comprobaciones de la extracción")
	md.append("")
	md.append("| Serie | Commit | Muestreo | Combates | Victorias (publicadas) | Movimientos aliados / enemigos (report.json) | Sin combat_end / turnos duplicados / líneas ilegibles / violaciones | Defensas reconstruidas / turnos IA sin resultado |")
	md.append("|---|---|---|---|---|---|---|---|")
	for c: Dictionary in checks:
		var ref: String = "—" if (c["report_moves"] as Array).is_empty() else "%d / %d" % [c["report_moves"][0], c["report_moves"][1]]
		md.append("| %s | %s | %s | %d | %d (%s) | %d / %d (%s) | %d / %d / %d / %d | %d / %d |" % [c["label"], c["commit"],
			"sí" if c["sampling"] else "no", c["combats"], c["wins"], "—" if int(c["published"]) < 0 else str(c["published"]),
			c["moves"][0], c["moves"][1], ref, c["missing_end"], c["duplicate_turns"], c["bad_lines"], c["violations"], c["rebuilt"], c["unlogged"]])
	md.append("")


# ---------------------------------------------------------------- utilidades

static func _turns(agg: Dictionary, kind: String) -> float:
	var total: float = 0.0
	var turns: Dictionary = agg["sum"]["turns"][kind]
	for category in turns:
		total += float(turns[category])
	return total


static func _cat(agg: Dictionary, kind: String, category: String) -> float:
	return float(agg["sum"]["turns"][kind].get(category, 0.0))


static func _attacks(agg: Dictionary, kind: String) -> float:
	return _cat(agg, kind, "ataca") + _cat(agg, kind, "mueve_ataca")


static func _pct(part: float, total: float) -> String:
	return "—" if total <= 0.0 else "%.1f" % (100.0 * part / total)


static func _div(part: float, total: float, format: String = "%.2f") -> String:
	return "—" if total <= 0.0 else format % (part / total)


static func _name(row: Dictionary) -> String:
	return "%s · %s | %s" % [row["config"], row["group"], row["scenario"]]


static func _reach(agg: Dictionary, kind: String, situation: String, moved: int = -1) -> float:
	var total: float = 0.0
	var reach: Dictionary = agg["sum"]["reach"][kind]
	for key in reach:
		var parts: PackedStringArray = String(key).split("|")
		if parts[0] == situation and (moved < 0 or int(parts[1]) == moved):
			total += float(reach[key])
	return total


static func _category_table(md: PackedStringArray, rows: Array, kind: String) -> void:
	md.append("| Serie | Escenario | Combates | Turnos/combate | %s | Ataques/combate | Ataques/ronda | Ataques/turno |" % " | ".join(Extract.CATEGORIES.map(func(c: String) -> String: return "% " + c)))
	md.append("|---|---|---|---|%s---|---|---|" % "---|".repeat(Extract.CATEGORIES.size()))
	for row: Dictionary in rows:
		var agg: Dictionary = row["agg"]
		var n: float = float(agg["combats"])
		var turns: float = _turns(agg, kind)
		if turns <= 0.0:
			continue
		var cells: PackedStringArray = PackedStringArray()
		for category in Extract.CATEGORIES:
			cells.append(_pct(_cat(agg, kind, category), turns))
		md.append("| %s | %d | %s | %s | %s | %s | %s |" % [_name(row), agg["combats"], _div(turns, n), " | ".join(cells),
			_div(_attacks(agg, kind), n), _div(_attacks(agg, kind), float(agg["sum"]["rounds"]), "%.3f"),
			_div(_attacks(agg, kind), turns, "%.3f")])
	md.append("")


static func _reach_table(md: PackedStringArray, rows: Array, kind: String) -> void:
	md.append("Turnos sin ataque (sin contar huida ni estado) según alcance, en % de TODOS los turnos del bando (quieto + movido):")
	md.append("")
	md.append("| Serie | Escenario | distancia, muestreada (quieto / movido) | distancia, inferida en SKIPPED (quieto / movido) | sin ofensiva (quieto / movido) | con objetivo a alcance | sin exigencia | sin muestra |")
	md.append("|---|---|---|---|---|---|---|---|")
	for row: Dictionary in rows:
		var agg: Dictionary = row["agg"]
		var turns: float = _turns(agg, kind)
		if turns <= 0.0:
			continue
		md.append("| %s | %s / %s | %s / %s | %s / %s | %s | %s | %s |" % [_name(row),
			_pct(_reach(agg, kind, "distancia", 0), turns), _pct(_reach(agg, kind, "distancia", 1), turns),
			_pct(_reach(agg, kind, "distancia_inferida", 0), turns), _pct(_reach(agg, kind, "distancia_inferida", 1), turns),
			_pct(_reach(agg, kind, "sin_ofensiva", 0), turns), _pct(_reach(agg, kind, "sin_ofensiva", 1), turns),
			_pct(_reach(agg, kind, "con_objetivo"), turns), _pct(_reach(agg, kind, "sin_exigencia"), turns),
			_pct(_reach(agg, kind, "sin_muestra"), turns)])
	md.append("")


static func _table_a(md: PackedStringArray, rows: Array) -> void:
	md.append("## A. Oportunidades de actuar de los enemigos")
	md.append("")
	_category_table(md, rows, "enemy")
	_reach_table(md, rows, "enemy")


static func _table_b(md: PackedStringArray, rows: Array) -> void:
	md.append("## B. Protagonista y compañeros")
	md.append("")
	for kind in ["player", "companion"]:
		md.append("### %s" % ("Protagonista" if kind == "player" else "Compañeros"))
		md.append("")
		_category_table(md, rows, kind)
		_reach_table(md, rows, kind)
	md.append("### Primer ataque")
	md.append("")
	md.append("«Turnos previos» = turnos del bando antes de su primer ataque, por combate; entre paréntesis, los que incluyen movimiento. La ronda es la media entre los combates en que ese bando llega a atacar (% de combates).")
	md.append("")
	md.append("| Serie | Escenario | Protagonista: ronda (%) · previos (mov.) | Compañeros: ronda (%) · previos (mov.) | Enemigos: ronda (%) · previos (mov.) | Quién ataca primero | Sin ningún ataque |")
	md.append("|---|---|---|---|---|---|---|")
	for row: Dictionary in rows:
		var agg: Dictionary = row["agg"]
		var n: float = float(agg["combats"])
		var cells: PackedStringArray = PackedStringArray()
		for kind in Extract.KINDS:
			var reached: float = float(agg["first_n"].get(kind, 0))
			cells.append("%s (%s) · %s (%s)" % [_div(float(agg["first_sum"].get(kind, 0)), reached), _pct(reached, n),
				_div(float(agg["sum"]["pre_turns"][kind]), n), _div(float(agg["sum"]["approach"][kind]), n)])
		var by: PackedStringArray = PackedStringArray()
		for kind in Extract.KINDS:
			if agg["first_by"].has(kind):
				by.append("%s %d" % [kind, agg["first_by"][kind]])
		md.append("| %s | %s | %s | %d |" % [_name(row), " | ".join(cells), ", ".join(by), agg["no_attack"]])
	md.append("")


static func _table_c(md: PackedStringArray, rows: Array) -> void:
	md.append("## C. Daño por ronda e incapacitados")
	md.append("")
	md.append("| Serie | Escenario | Rondas/combate (máx.) | Infligido/ronda: prota · comp · enem | Recibido/ronda: prota · comp · enem | Incapacitados por 100 combates: prota · comp (de sus miembros) | % daño a distancia: aliados · enemigos |")
	md.append("|---|---|---|---|---|---|---|")
	for row: Dictionary in rows:
		var agg: Dictionary = row["agg"]
		var sum: Dictionary = agg["sum"]
		var rounds: float = float(sum["rounds"])
		var dealt: PackedStringArray = PackedStringArray()
		var received: PackedStringArray = PackedStringArray()
		var weapon: Dictionary = {}
		for kind in Extract.KINDS:
			var d: Dictionary = sum["dealt"][kind]
			dealt.append(_div(float(d["melee"]) + float(d["ranged"]) + float(d["other"]), rounds))
			received.append(_div(float(sum["received"][kind]), rounds))
			var side: String = "enemy" if kind == "enemy" else "ally"
			if not weapon.has(side):
				weapon[side] = [0.0, 0.0]
			weapon[side][0] += float(d["ranged"])
			weapon[side][1] += float(d["melee"]) + float(d["ranged"]) + float(d["other"])
		md.append("| %s | %s (%d) | %s | %s | %s · %s (%s · %s) | %s · %s |" % [_name(row),
			_div(rounds, float(agg["combats"])), agg["max_rounds"], " · ".join(dealt), " · ".join(received),
			_div(100.0 * float(sum["incap"]["player"]), float(agg["combats"]), "%.1f"),
			_div(100.0 * float(sum["incap"]["companion"]), float(agg["combats"]), "%.1f"),
			_div(float(sum["members"]["player"]), float(agg["combats"]), "%.0f"),
			_div(float(sum["members"]["companion"]), float(agg["combats"]), "%.0f"),
			_pct(weapon["ally"][0], weapon["ally"][1]), _pct(weapon["enemy"][0], weapon["enemy"][1])])
	md.append("")


# ---------------------------------------------------------------- D y E

static func _find(series: Dictionary, config: String, group: String) -> Dictionary:
	return series.get("m2c1b_%s_%s" % [config, group], {})


static func _pairs(a: Dictionary, b: Dictionary) -> Dictionary:
	var sa: Dictionary = Compare.build_series(a["runs"], {})
	var sb: Dictionary = Compare.build_series(b["runs"], {})
	var levels: Dictionary = {}
	var names: Array = (sa["by_scenario"] as Dictionary).keys()
	names.sort()
	for scenario: String in names:
		for pair: Dictionary in Compare.match_runs(scenario, sa, sb)["pairs"]:
			var steps_a: Array = pair["a"]["steps"]
			var steps_b: Array = pair["b"]["steps"]
			if steps_a.is_empty() or steps_b.is_empty():
				continue
			var chain: bool = bool(pair["a"]["is_chain"])
			for i in mini(steps_a.size(), steps_b.size()):
				# Regla de combat_compare: el segundo solo si el primero acabó igual.
				if i > 0 and String(steps_a[0]["outcome"]) != String(steps_b[0]["outcome"]):
					break
				var level: String = scenario if not chain else ("primer combate" if i == 0 else "segundo combate")
				var entry: Dictionary = {"out_a": steps_a[i]["outcome"], "out_b": steps_b[i]["outcome"],
					"a": Extract.pair_features(a["records"][steps_a[i]["file"]]),
					"b": Extract.pair_features(b["records"][steps_b[i]["file"]])}
				if not levels.has(level):
					levels[level] = []
				(levels[level] as Array).append(entry)
				if not chain:
					if not levels.has("TOTAL"):
						levels["TOTAL"] = []
					(levels["TOTAL"] as Array).append(entry)
	return levels


static func _table_d(md: PackedStringArray, series: Dictionary, data: Dictionary) -> void:
	md.append("## D. Pares E3 `advance` (B) frente a E0 `none` (A), por cambio de desenlace")
	md.append("")
	md.append("Medias por combate, A → B. «3 primeras rondas» compara una ventana igual en ambos, menos afectada por la duración del combate.")
	md.append("")
	for group in ["all", "chain", "nopot"]:
		var a: Dictionary = _find(series, DECOMPOSE_A, group)
		var b: Dictionary = _find(series, DECOMPOSE_B, group)
		if a.is_empty() or b.is_empty():
			continue
		var levels: Dictionary = _pairs(a, b)
		var names: Array = levels.keys()
		names.sort()
		for level: String in names:
			var split: Dictionary = Extract.decompose(levels[level])
			data["decomposition"]["%s|%s" % [group, level]] = split
			var outcomes: Array = split.keys()
			outcomes.sort()
			md.append("### %s · %s (%d pares)" % [group, level, levels[level].size()])
			md.append("")
			md.append("| Medida | %s |" % " | ".join(outcomes.map(func(o: String) -> String: return "%s (n=%d)" % [o, split[o]["n"]])))
			md.append("|---|%s" % "---|".repeat(outcomes.size()))
			for feature: Array in FEATURES:
				var cells: PackedStringArray = PackedStringArray()
				for outcome: String in outcomes:
					var n: float = float(split[outcome]["n"])
					cells.append("%.2f → %.2f" % [float(split[outcome]["a"][feature[0]]) / n, float(split[outcome]["b"][feature[0]]) / n])
				md.append("| %s | %s |" % [feature[1], " | ".join(cells)])
			for ratio: Array in [["enemy_attacks", "enemy_turns", "ataques enemigos por turno enemigo"],
					["player_received", "rounds", "daño al protagonista por ronda"], ["ally_damage", "rounds", "daño de aliados por ronda"],
					["early_enemy_attacks", "early_enemy_turns", "3 primeras rondas: ataques por turno enemigo"],
					["early_enemy_damage", "", "3 primeras rondas: daño de enemigos"],
					["early_ally_damage", "", "3 primeras rondas: daño de aliados"]]:
				var cells: PackedStringArray = PackedStringArray()
				for outcome: String in outcomes:
					var values: PackedStringArray = PackedStringArray()
					for side in ["a", "b"]:
						var bottom: float = float(split[outcome]["n"]) if String(ratio[1]).is_empty() else float(split[outcome][side][ratio[1]])
						values.append(_div(float(split[outcome][side][ratio[0]]), bottom))
					cells.append(" → ".join(values))
				md.append("| %s | %s |" % [ratio[2], " | ".join(cells)])
			md.append("")


static func _chain_counts(cached: Dictionary) -> Array:
	var first: int = 0
	var wins: int = 0
	for run: Dictionary in cached["runs"]:
		var steps: Array = run.get("chain_steps", [])
		if not steps.is_empty() and String(steps[0]["outcome"]) == "victory":
			first += 1
		if String(run["outcome"]) == "victory" and not bool(run.get("cut", false)):
			wins += 1
	return [cached["runs"].size(), first, wins]


static func _table_e(md: PackedStringArray, series: Dictionary, data: Dictionary) -> void:
	md.append("## E. Cadenas: aporte de cada combate a la diferencia frente a E0")
	md.append("")
	md.append("Δ = (p1B − p1A)·p2A + p1B·(p2B − p2A). p1 = % de cadenas que ganan el 1.º; p2 = % del 2.º entre las que llegan.")
	md.append("")
	md.append("| Grupo | Serie B | p1 A → B | p2 A → B | Δ cadena | del 1.er combate | del 2.º |")
	md.append("|---|---|---|---|---|---|---|")
	for group in ["chain", "nopot"]:
		var a: Dictionary = _find(series, DECOMPOSE_A, group)
		for config in ["E1a_advance", "E1b_advance", "E2_advance", "E3_advance"]:
			var b: Dictionary = _find(series, config, group)
			if a.is_empty() or b.is_empty():
				continue
			var ca: Array = _chain_counts(a)
			var cb: Array = _chain_counts(b)
			var split: Dictionary = Extract.chain_split(ca[0], ca[1], ca[2], cb[0], cb[1], cb[2])
			data["chain"]["%s|%s" % [group, config]] = split
			md.append("| %s | %s | %.1f → %.1f | %.1f → %.1f | %+.1f | %+.1f | %+.1f |" % [group, config,
				split["p1_a"], split["p1_b"], split["p2_a"], split["p2_b"], split["delta"], split["from_first"], split["from_second"]])
	md.append("")


static func _table_f(md: PackedStringArray, rows: Array) -> void:
	md.append("## F. Protagonista: turnos SIN ATAQUE y sin oponente a alcance, por motivo del muestreo")
	md.append("")
	md.append("Solo el protagonista: en las filas de la IA el muestreo lee el estado con el turno ya cerrado (presupuesto 0, movimientos arrastrados de turnos sin fila), así que sus motivos NO son fiables.")
	md.append("")
	md.append("| Serie | Escenario | Por motivo (% de sus turnos) | % de combates en que llega a atacar |")
	md.append("|---|---|---|---|")
	for row: Dictionary in rows:
		if row["config"] == "E0_none":
			continue
		var agg: Dictionary = row["agg"]
		var parts: PackedStringArray = PackedStringArray()
		var reasons: Dictionary = agg["sum"]["reasons"]["player"]
		var names: Array = reasons.keys()
		names.sort()
		for reason in names:
			parts.append("%s %s" % [reason, _pct(float(reasons[reason]), _turns(agg, "player"))])
		md.append("| %s | %s | %s |" % [_name(row), ", ".join(parts) if not parts.is_empty() else "—",
			_pct(float(agg["first_n"].get("player", 0)), float(agg["combats"]))])
	md.append("")
