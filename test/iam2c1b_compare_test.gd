extends Node
## Test M-2C.1b: comparación emparejada (CombatCompare) con datos sintéticos de resultado conocido.
## Ejecutar: abrir test/iam2c1b_compare_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2c1b_compare
## No juega combates: solo lee diccionarios (y, en una prueba, una carpeta temporal de user://).

const CompareScript = preload("res://test/tools/combat_compare.gd")
const MetricsScript = preload("res://test/tools/combat_metrics.gd")
const SCENARIO: String = "wolves_3"
const CHAIN: String = "chain_x"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-M2C1B (comparación emparejada) TEST ===")
	_test_identical()
	_test_one_changed()
	_test_different_sizes()
	_test_standard_error_and_threshold()
	_test_pattern_vs_few()
	_test_chain_first_changed()
	_test_seed_mismatch_and_cut()
	_test_empty_and_render()
	_test_disk_round_trip()
	_test_report_null_action()
	print("=== IA-M2C1B (comparación emparejada): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ---------------------------------------------------------------- constructores sintéticos

func _run(scenario: String, index: int, outcome: String, seed_value: int = -1, cut: bool = false) -> Dictionary:
	return {"scenario": scenario, "index": index, "seed": (1000 + index) if seed_value < 0 else seed_value,
		"outcome": outcome, "cut": cut, "rounds": 5, "log_files": ["%s_%d.jsonl" % [scenario, index]]}


## n combates sueltos; `defeats` = índices que acaban en derrota. `overrides` = {índice: outcome}.
func _runs(n: int, defeats: Array = [], overrides: Dictionary = {}) -> Array:
	var runs: Array = []
	for i in n:
		var outcome: String = "defeat" if defeats.has(i) else "victory"
		if overrides.has(i):
			outcome = String(overrides[i])
		runs.append(_run(SCENARIO, i, outcome))
	return runs


func _chain_run(index: int, outcomes: Array) -> Dictionary:
	var steps: Array = []
	var files: Array = []
	for k in outcomes.size():
		steps.append({"scenario": "step_%d" % k, "outcome": String(outcomes[k]), "rounds": 5, "hp_start": {}, "potions_used": []})
		files.append("%s_%d_%d.jsonl" % [CHAIN, index, k])
	# como en el simulador: la semilla guardada es la del último paso jugado (+100000 por paso)
	return {"scenario": CHAIN, "index": index, "seed": 1000 + index + (outcomes.size() - 1) * 100000, "outcome": String(outcomes[outcomes.size() - 1]),
		"cut": false, "rounds": 10, "log_files": files, "chain_steps": steps}


func _rec(ally_cells: int, res_enemy: int, first_by: String = "enemy") -> Dictionary:
	var record: Dictionary = {"m2c": MetricsScript.new_record(), "rounds": 5}
	record["m2c"]["moves"]["ally"]["cells"] = ally_cells
	record["m2c"]["reserves"]["enemy"] = res_enemy
	record["m2c"]["first_attack"] = {"round": 2, "by": first_by}
	return record


func _series(runs: Array, records: Dictionary = {}) -> Dictionary:
	return CompareScript.build_series(runs, records)


func _level(result: Dictionary, scenario: String, level: String) -> Dictionary:
	return result["scenarios"][scenario]["levels"][level]


# ---------------------------------------------------------------- pruebas

func _test_identical() -> void:
	print("-- Series idénticas")
	var a: Dictionary = _series(_runs(20, [14, 15, 16, 17, 18, 19]))
	var b: Dictionary = _series(_runs(20, [14, 15, 16, 17, 18, 19]))
	var result: Dictionary = CompareScript.compare(a, b)
	var lv: Dictionary = _level(result, SCENARIO, "run")
	_check(lv["matched"] == 20 and lv["wins_a"] == 14 and lv["wins_b"] == 14, "20 emparejados, 14 victorias en cada serie")
	_check(is_zero_approx(float(lv["diff_points"])) and lv["win_to_loss"] == 0 and lv["loss_to_win"] == 0, "diferencia 0 y ningún combate cambia")
	_check(lv["outcome_changed"] == 0, "ningún desenlace cambia")
	_check(lv["verdict"] == CompareScript.VERDICT_NONE, "diferencia 0 = no concluyente")
	_check(result["scenarios"][SCENARIO]["only_a"] == 0 and result["scenarios"][SCENARIO]["only_b"] == 0, "sin combates sin correspondencia")


func _test_one_changed() -> void:
	print("-- Un desenlace cambiado entre 20")
	var a: Dictionary = _series(_runs(20))
	var b: Dictionary = _series(_runs(20, [3]))
	var lv: Dictionary = _level(CompareScript.compare(a, b), SCENARIO, "run")
	_check(lv["win_to_loss"] == 1 and lv["loss_to_win"] == 0, "1 combate pasa de victoria a derrota")
	_check(is_equal_approx(float(lv["diff_points"]), -5.0), "diferencia B − A = −5 puntos")
	_check(lv["verdict"] == CompareScript.VERDICT_NONE, "−5 puntos (< 7) = no concluyente")
	_check(lv["mechanism"]["changed"] == 1 and bool(lv["mechanism"]["few"]), "se informa como pocos combates")
	var reverse: Dictionary = _level(CompareScript.compare(b, a), SCENARIO, "run")
	_check(reverse["loss_to_win"] == 1 and is_equal_approx(float(reverse["diff_points"]), 5.0), "invertido: derrota→victoria y +5 puntos")


func _test_different_sizes() -> void:
	print("-- Series de tamaños distintos")
	var a: Dictionary = _series(_runs(20, [0, 1]))
	var b: Dictionary = _series(_runs(15, [0, 1]))
	var result: Dictionary = CompareScript.compare(a, b)
	var s: Dictionary = result["scenarios"][SCENARIO]
	_check(s["matched"] == 15 and s["only_a"] == 5 and s["only_b"] == 0, "15 emparejados; 5 solo en A")
	var lv: Dictionary = s["levels"]["run"]
	_check(lv["full"]["n_a"] == 20 and lv["full"]["wins_a"] == 18 and lv["full"]["n_b"] == 15 and lv["full"]["wins_b"] == 13, "las tasas de la serie entera usan cada tamaño")
	_check(is_equal_approx(float(lv["diff_points"]), 0.0) and lv.has("se_unpaired_points"), "diferencia emparejada 0 y EE sin emparejar disponible")
	var reverse: Dictionary = CompareScript.compare(b, a)
	_check(reverse["scenarios"][SCENARIO]["only_b"] == 5, "invertido: 5 solo en B")


func _test_standard_error_and_threshold() -> void:
	print("-- Error estándar y umbral de 7 puntos")
	var a: Dictionary = _series(_runs(100))
	var b: Dictionary = _series(_runs(100, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]))
	var lv: Dictionary = _level(CompareScript.compare(a, b), SCENARIO, "run")
	_check(is_equal_approx(float(lv["diff_points"]), -10.0), "10 combates de 100 cambian: −10 puntos")
	_check(absf(float(lv["se_paired_points"]) - 3.0) < 0.0001, "EE emparejado = 3,0 puntos (caso conocido)")
	_check(lv["verdict"] == CompareScript.VERDICT_PRACTICAL, "−10 puntos supera la referencia práctica")
	var six: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, [0, 1, 2, 3, 4, 5]))), SCENARIO, "run")
	_check(six["verdict"] == CompareScript.VERDICT_NONE, "−6 puntos = no concluyente")
	var seven: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, [0, 1, 2, 3, 4, 5, 6]))), SCENARIO, "run")
	_check(seven["verdict"] == CompareScript.VERDICT_PRACTICAL, "−7 puntos exactos ya llega a la referencia")
	var wide: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, [0, 1, 2, 3, 4, 5, 6])), 10.0), SCENARIO, "run")
	_check(wide["verdict"] == CompareScript.VERDICT_NONE, "con umbral 10, −7 puntos es no concluyente")


func _test_pattern_vs_few() -> void:
	print("-- Pocos combates frente a patrón repetido")
	var flips: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	var records_a: Dictionary = {}
	var records_b_same: Dictionary = {}
	var records_b_mixed: Dictionary = {}
	var mixed: Array = [[5, 0], [5, 2], [1, 0], [1, 2], [5, 1]]
	for i in 100:
		var file_name: String = "%s_%d.jsonl" % [SCENARIO, i]
		records_a[file_name] = _rec(3, 1)
		records_b_same[file_name] = _rec(8 if flips.has(i) else 3, 1)
		var combo: Array = mixed[i % 5] if flips.has(i) else [3, 1]
		records_b_mixed[file_name] = _rec(int(combo[0]), int(combo[1]))
	var a: Dictionary = _series(_runs(100), records_a)
	var same: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, flips), records_b_same)), SCENARIO, "run")
	_check(bool(same["mechanism"]["pattern_repeated"]) and not bool(same["mechanism"]["few"]), "10 cambiados con la misma firma: patrón repetido")
	_check(int(same["mechanism"]["top_signatures"][0]["count"]) == 10, "la firma dominante reúne los 10")
	_check(float(same["mechanism"]["mean_deltas"]["win→loss|ally_cells"]) == 5.0, "media del cambio en celdas aliadas = +5")
	var varied: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, flips), records_b_mixed)), SCENARIO, "run")
	_check(not bool(varied["mechanism"]["pattern_repeated"]) and not bool(varied["mechanism"]["few"]), "10 cambiados con firmas distintas: sin patrón dominante")
	_check(int(varied["mechanism"]["top_signatures"][0]["count"]) == 2, "la firma dominante reúne solo 2 de 10")
	var few: Dictionary = _level(CompareScript.compare(a, _series(_runs(100, [0, 1, 2]), records_b_same)), SCENARIO, "run")
	_check(bool(few["mechanism"]["few"]) and not bool(few["mechanism"]["pattern_repeated"]), "3 cambiados: pocos combates")
	var no_logs: Dictionary = _level(CompareScript.compare(_series(_runs(20)), _series(_runs(20, [0]))), SCENARIO, "run")
	_check(String(no_logs["mechanism"]["top_signatures"][0]["signature"]).contains("sin log"), "sin logs de combate la firma lo dice")


func _test_chain_first_changed() -> void:
	print("-- Cadena con el primer combate cambiado")
	var runs_a: Array = []
	var runs_b: Array = []
	for i in 10:
		runs_a.append(_chain_run(i, ["victory", "victory"]))
		match i:
			0:
				runs_b.append(_chain_run(i, ["defeat"]))
			1:
				runs_b.append(_chain_run(i, ["victory", "defeat"]))
			_:
				runs_b.append(_chain_run(i, ["victory", "victory"]))
	var result: Dictionary = CompareScript.compare(_series(runs_a), _series(runs_b))
	var s: Dictionary = result["scenarios"][CHAIN]
	_check(bool(s["is_chain"]) and s["levels"].has("first") and s["levels"].has("second"), "una cadena se compara en tres niveles")
	var chain_level: Dictionary = s["levels"]["run"]
	_check(chain_level["matched"] == 10 and chain_level["win_to_loss"] == 2 and is_equal_approx(float(chain_level["diff_points"]), -20.0), "cadena completa: 2 de 10 pierden (−20 puntos)")
	_check(chain_level["verdict"] == CompareScript.VERDICT_PRACTICAL, "−20 puntos supera la referencia práctica")
	var first: Dictionary = s["levels"]["first"]
	_check(first["matched"] == 10 and first["win_to_loss"] == 1, "primer combate: 1 de 10 cambia")
	var second: Dictionary = s["levels"]["second"]
	_check(second["skipped_first_changed"] == 1, "el segundo combate de la cadena con primero cambiado NO se compara")
	_check(second["matched"] == 9 and second["win_to_loss"] == 1, "segundo combate: 9 comparables, 1 pasa a derrota")
	_check(second["full"]["n_a"] == 10 and second["full"]["n_b"] == 9, "llegan al segundo combate 10 en A y 9 en B")
	var text: String = CompareScript.render_markdown(result)
	_check(text.contains("segundo no comparado por primer combate cambiado: 1"), "el informe dice cuántos segundos no se compararon")


func _test_seed_mismatch_and_cut() -> void:
	print("-- Semilla distinta y combates cortados")
	var runs_b: Array = _runs(10)
	runs_b[2] = _run(SCENARIO, 2, "victory", 9999)
	var result: Dictionary = CompareScript.compare(_series(_runs(10)), _series(runs_b))
	var s: Dictionary = result["scenarios"][SCENARIO]
	_check(s["matched"] == 9 and s["seed_mismatch"] == 1, "un registro con otra semilla no se empareja")
	var cut_b: Array = _runs(10)
	cut_b[0] = _run(SCENARIO, 0, "victory", -1, true)
	cut_b[1] = _run(SCENARIO, 1, "cut", -1, true)
	var cut_level: Dictionary = _level(CompareScript.compare(_series(_runs(10)), _series(cut_b)), SCENARIO, "run")
	_check(cut_level["win_to_loss"] == 2 and cut_level["wins_b"] == 8, "un combate cortado no cuenta como victoria")
	var dup: Array = _runs(5)
	dup.append(_run(SCENARIO, 0, "defeat"))
	var dup_series: Dictionary = _series(dup)
	_check(dup_series["duplicates"] == 1, "una clave repetida se detecta")


func _test_empty_and_render() -> void:
	print("-- Sin correspondencia y texto")
	var only: Dictionary = _series([_run("solo_a", 0, "victory"), _run("solo_a", 1, "defeat")])
	var other: Dictionary = _series(_runs(3))
	var result: Dictionary = CompareScript.compare(only, other)
	var lv: Dictionary = _level(result, "solo_a", "run")
	_check(lv["verdict"] == CompareScript.VERDICT_EMPTY and lv["diff_points"] == null, "sin emparejados: sin datos")
	_check(result["scenarios"]["solo_a"]["only_a"] == 2 and result["scenarios"][SCENARIO]["only_b"] == 3, "se cuentan los combates sin correspondencia en cada lado")
	var text: String = CompareScript.render_markdown(CompareScript.compare(_series(_runs(20)), _series(_runs(20, [3]))))
	_check(text.contains("no concluyente") and not text.contains("supera la referencia"), "el informe marca −5 puntos como no concluyente y no como efecto")
	var big: String = CompareScript.render_markdown(CompareScript.compare(_series(_runs(100)), _series(_runs(100, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]))))
	_check(big.contains("supera la referencia práctica") and big.contains("-10.0"), "el informe muestra −10 puntos como superior a la referencia")
	_check(CompareScript.resolve_dir("e0") == "user://logs/combat_sim/e0" and CompareScript.resolve_dir("C:\\x\\y") == "C:\\x\\y" and CompareScript.resolve_dir("user://a/b") == "user://a/b", "resolve_dir: etiqueta o ruta")
	var dirty: Dictionary = _series(_runs(3))
	dirty["git_dirty_combats"] = 2
	_check((CompareScript.compare(dirty, other)["warnings"] as Array).size() == 1, "una serie con git_dirty genera aviso")


func _test_disk_round_trip() -> void:
	print("-- Lectura desde carpeta (runs.jsonl)")
	var dir_path: String = "user://logs/combat_sim/_test_m2c1b_compare"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var file: FileAccess = FileAccess.open("%s/runs.jsonl" % dir_path, FileAccess.WRITE)
	for run: Dictionary in _runs(6, [5]):
		file.store_line(JSON.stringify(run))
	file.close()
	var series: Dictionary = CompareScript.load_series(dir_path)
	_check((series["runs"] as Dictionary).size() == 6 and bool(series["runs_found"]), "load_series lee los 6 registros")
	var result: Dictionary = CompareScript.compare(series, series)
	_check(_level(result, SCENARIO, "run")["matched"] == 6 and is_zero_approx(float(_level(result, SCENARIO, "run")["diff_points"])), "una serie comparada consigo misma: 0 puntos")
	DirAccess.remove_absolute("%s/runs.jsonl" % dir_path)
	DirAccess.remove_absolute(dir_path)


func _test_report_null_action() -> void:
	print("-- CombatReport con un action_result sin acción (aturdimiento de la emboscada)")
	var report_script: GDScript = preload("res://test/tools/combat_report.gd")
	var lines: PackedStringArray = PackedStringArray()
	lines.append(JSON.stringify({"event": "combat_start", "event_seq": 0, "round": 0, "version": {"scenario_hash": "h", "run_label": "t", "ai_version": "x", "git_dirty": false},
		"sides": {"ally": [{"id": "player"}], "enemy": [{"id": "w1", "profile_id": "soldier"}]}}))
	lines.append(JSON.stringify({"event": "action_result", "event_seq": 1, "round": 1, "status": "OK", "actor_id": "player", "action_id": null,
		"staggered": true, "success": false, "skill_tags": [], "target_ids": [], "damage": null, "cost": {}}))
	lines.append(JSON.stringify({"event": "action_result", "event_seq": 2, "round": 1, "status": "OK", "actor_id": "player", "action_id": "skill.attack.light",
		"skill_tags": ["attack", "melee"], "target_ids": ["w1"], "damage": 4.0, "before": {"target_health": 10.0}, "after": {"target_health": 6.0}}))
	lines.append(JSON.stringify({"event": "combat_end", "event_seq": 3, "round": 1, "outcome": "victory", "rounds": 1, "statuses": []}))
	var rec: Dictionary = report_script.parse_combat(lines, "null_action.jsonl")
	var player_actions: Dictionary = (rec["actions"] as Dictionary).get("player", {})
	_check(player_actions.size() == 1 and int(player_actions.get("skill.attack.light", 0)) == 1, "el evento sin acción no cuenta como acción y el ataque sí")
	_check((rec["problems"] as Array).is_empty() and rec["events"] == 4, "el combate sigue siendo íntegro (sin errores de script en la salida)")
