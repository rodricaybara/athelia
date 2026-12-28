extends Node
## Test M-2C.2a: extracción de métricas (CombatExtract) con eventos y muestreo sintéticos conocidos.
## Ejecutar: abrir test/iam2c2a_extract_test.tscn y pulsar F6, o .\test\run_ia_tests.ps1 -Solo iam2c2a_extract
## No juega combates: solo diccionarios y una carpeta temporal de user://.

const Extract = preload("res://test/tools/combat_extract.gd")
const Tables = preload("res://test/tools/combat_extract_tables.gd")
const Cli = preload("res://test/tools/combat_extract_cli.gd")

const E3: Dictionary = {"enforce_range": ["player", "enemy", "companion"], "movement_policy": "advance"}
const E0: Dictionary = {"enforce_range": [], "movement_policy": "none"}

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	print("=== IA-M2C2A (extracción) TEST ===")
	_test_enemy_categories()
	_test_skipped()
	_test_unrestricted()
	_test_logged_roles()
	_test_player_defends()
	_test_damage_first_attack_incap()
	_test_reasons_only_without_attack()
	_test_aggregate_sizes()
	_test_decompose_and_chain()
	_test_cli_round_trip()
	print("=== IA-M2C2A (extracción): %d OK, %d fallos ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


# ---------------------------------------------------------------- constructores

func _start() -> Dictionary:
	return {"event": "combat_start", "sides": {"player": [{"id": "player"}, {"id": "companion_mira"}],
		"enemy": [{"id": "wolf_1"}]}}


func _move(actor: String, round_n: int) -> Dictionary:
	return {"event": "move", "actor_id": actor, "round": round_n}


func _result(actor: String, round_n: int, tags: Array, extra: Dictionary = {}) -> Dictionary:
	var event: Dictionary = {"event": "action_result", "actor_id": actor, "round": round_n, "status": "OK",
		"action_id": "skill.x", "skill_tags": tags, "target_ids": []}
	event.merge(extra, true)
	return event


func _hit(actor: String, round_n: int, target: String, damage: float, weapon: String = "melee") -> Dictionary:
	return _result(actor, round_n, ["attack", weapon], {"target_ids": [target],
		"before": {"target_health": 50.0}, "after": {"target_health": 50.0 - damage}})


func _row(actor: String, round_n: int, in_range: Array, offensive: int, reason: String = "") -> Dictionary:
	return {"actor": actor, "round": round_n, "in_range": in_range, "offensive": offensive, "reason": reason}


func _extract(events: Array, rows: Array, config: Dictionary) -> Dictionary:
	var lines: PackedStringArray = PackedStringArray()
	for event in events:
		lines.append(JSON.stringify(event))
	return Extract.extract(lines, {} if rows.is_empty() else {"turns": rows, "violation_count": 0}, config)


func _count(rec: Dictionary, kind: String, category: String) -> int:
	return int(rec["turns"][kind].get(category, 0))


# ---------------------------------------------------------------- pruebas

## Una ronda por categoría de A.
func _test_enemy_categories() -> void:
	var events: Array = [_start(),
		_hit("wolf_1", 1, "player", 5.0),
		_move("wolf_1", 2), _hit("wolf_1", 2, "player", 5.0),
		_move("wolf_1", 3), _result("wolf_1", 3, ["defense"]),
		_result("wolf_1", 4, ["defense"], {"reserve": true}),
		_result("wolf_1", 5, ["recover"]),
		_result("wolf_1", 6, ["defense"], {"staggered": true}),
		_result("wolf_1", 7, ["flee"], {"fled": false, "action_id": "skill.enemy.flee"}),
		_result("wolf_1", 8, ["defense"]),
		_result("wolf_1", 9, ["attack"], {"status": "STALE"}), _result("wolf_1", 9, ["defense"])]
	var rows: Array = [_row("wolf_1", 3, [], 1), _row("wolf_1", 4, [], 1), _row("wolf_1", 5, [], 0),
		_row("wolf_1", 8, ["player"], 1), _row("wolf_1", 9, ["player"], 1)]
	var rec: Dictionary = _extract(events, rows, E3)
	_check(_count(rec, "enemy", "ataca") == 1, "ataca")
	_check(_count(rec, "enemy", "mueve_ataca") == 1, "se mueve y ataca")
	_check(_count(rec, "enemy", "mueve_no_ataca") == 1, "se mueve y no ataca")
	_check(_count(rec, "enemy", "reserva_distancia") == 1, "reserva por distancia")
	_check(_count(rec, "enemy", "reserva_sin_ofensiva") == 1, "reserva sin ofensiva")
	_check(_count(rec, "enemy", "omitido_estado") == 1, "omitido por estado")
	_check(_count(rec, "enemy", "huida") == 1, "huida")
	_check(_count(rec, "enemy", "otro") == 2, "otro (defensa con objetivo a alcance; STALE no cuenta)")
	_check(int(rec["moves"]["enemy"]) == 2 and int(rec["duplicate_turns"]) == 0, "movimientos y sin turnos duplicados")


func _test_skipped() -> void:
	var decision: Dictionary = {"event": "decision", "actor_id": "wolf_1", "round": 1, "candidates": [],
		"snapshot_summary": {"resources": {"stamina": 45.0}, "conditions": []}}
	var skipped: Dictionary = _result("wolf_1", 1, [], {"status": "SKIPPED", "reason_code": "no_candidates"})
	var rec: Dictionary = _extract([_start(), decision, skipped], [_row("player", 1, [], 1)], E3)
	_check(_count(rec, "enemy", "reserva_distancia") == 1 and rec["reach"]["enemy"].has("distancia_inferida|0"),
			"SKIPPED con stamina para atacar → distancia inferida")
	decision["snapshot_summary"]["resources"]["stamina"] = 5.0
	rec = _extract([_start(), decision, skipped], [], E3)
	_check(_count(rec, "enemy", "otro") == 1 and rec["reach"]["enemy"].has("sin_muestra|0"),
			"SKIPPED sin stamina → no se infiere")


func _test_unrestricted() -> void:
	var decision: Dictionary = {"event": "decision", "actor_id": "wolf_1", "round": 1,
		"candidates": [{"tags": ["attack"]}]}
	var rec: Dictionary = _extract([_start(), decision, _result("wolf_1", 1, ["defense"])], [], E0)
	_check(rec["reach"]["enemy"].has("sin_exigencia|0"), "E0: ofensiva en candidatas y sin exigir alcance")
	decision["candidates"] = [{"tags": ["defense"]}]
	rec = _extract([_start(), decision, _result("wolf_1", 1, ["defense"])], [], E0)
	_check(_count(rec, "enemy", "reserva_sin_ofensiva") == 1, "E0: sin candidata de ataque → sin ofensiva")


## M-2D.3 — los roles de la cabecera del log mandan sobre `enforce_range` de summary.json.
func _test_logged_roles() -> void:
	var decision: Dictionary = {"event": "decision", "actor_id": "wolf_1", "round": 1, "candidates": [],
		"snapshot_summary": {"resources": {"stamina": 45.0}, "conditions": []}}
	var skipped: Dictionary = _result("wolf_1", 1, [], {"status": "SKIPPED", "reason_code": "no_candidates"})
	var production: Dictionary = {"enforce_range": [], "movement_policy": "advance"}
	var rec: Dictionary = _extract([_start_with_roles(["enemy", "player"]), decision, skipped],
			[_row("player", 1, [], 1)], production)
	_check(rec["reach"]["enemy"].has("distancia_inferida|0"),
			"cabecera con enemy y sin argumentos → se le exige alcance")
	rec = _extract([_start_with_roles([]), decision, skipped], [], E3)
	_check(rec["reach"]["enemy"].has("sin_ofensiva|0") and not rec["reach"]["enemy"].has("distancia_inferida|0")
			and _count(rec, "enemy", "reserva_distancia") == 0, "cabecera con lista vacía → manda sobre el argumento")


func _start_with_roles(roles: Array) -> Dictionary:
	var event: Dictionary = _start()
	event["config"] = {"rules": {"range": {"enforced_for": roles, "unarmed_range": 1}}}
	return event


## La defensa del protagonista no emite evento: sale de la fila de muestra.
func _test_player_defends() -> void:
	var events: Array = [_start(), _hit("player", 3, "wolf_1", 4.0)]
	var rows: Array = [_row("player", 1, [], 1, "blocked"), _row("player", 2, [], 1, "approaching"),
		_row("player", 3, ["wolf_1"], 1)]
	events.insert(1, _move("player", 2))
	var rec: Dictionary = _extract(events, rows, E3)
	_check(int(rec["rebuilt_defends"]) == 2, "se reconstruyen 2 defensas (no la ronda con ataque)")
	_check(_count(rec, "player", "reserva_distancia") == 1 and _count(rec, "player", "mueve_no_ataca") == 1,
			"la reconstruida se clasifica igual que las demás")
	_check(int(rec["pre_turns"]["player"]) == 2 and int(rec["approach"]["player"]) == 1,
			"cuentan como turnos previos al primer ataque")
	_check(int(rec["reasons"]["player"].get("blocked", 0)) == 1, "motivo del muestreo")


func _test_damage_first_attack_incap() -> void:
	var events: Array = [_start(), _hit("companion_mira", 1, "wolf_1", 10.0, "ranged"),
		_hit("wolf_1", 2, "player", 7.0), _hit("player", 5, "wolf_1", 3.0),
		{"event": "combat_end", "rounds": 5, "statuses": [{"id": "player", "status": "INCAPACITATED"},
			{"id": "companion_mira", "status": "ALIVE"}, {"id": "wolf_1", "status": "DEAD"}]}]
	var rec: Dictionary = _extract(events, [], E0)
	_check(int(rec["rounds"]) == 5 and int(rec["first_round"]) == 1 and rec["first_by"] == "companion",
			"rondas y quién ataca primero")
	_check(float(rec["dealt"]["companion"]["ranged"]) == 10.0 and float(rec["received"]["player"]) == 7.0
			and float(rec["received"]["enemy"]) == 13.0, "daño infligido por arma y recibido por bando")
	_check(int(rec["incap"]["player"]) == 1 and int(rec["incap"]["companion"]) == 0, "incapacitados")
	_check(float(rec["early"]["enemy_damage"]) == 7.0 and float(rec["early"]["ally_damage"]) == 10.0,
			"ventana de las 3 primeras rondas")


func _test_reasons_only_without_attack() -> void:
	var rec: Dictionary = _extract([_start(), _hit("companion_mira", 1, "wolf_1", 1.0)],
			[_row("companion_mira", 1, [], 0, "no_offensive_action")], E3)
	_check(rec["reasons"]["companion"].is_empty(), "una fila de IA tras atacar no aporta motivo")


func _test_aggregate_sizes() -> void:
	var one: Dictionary = _extract([_start(), _hit("wolf_1", 1, "player", 1.0)], [], E0)
	var none: Dictionary = _extract([_start()], [], E0)
	var agg: Dictionary = Extract.aggregate([one, one, one, none])
	_check(int(agg["combats"]) == 4 and int(agg["sum"]["turns"]["enemy"]["ataca"]) == 3, "suma de 4 combates")
	_check(int(agg["no_attack"]) == 1 and int(agg["first_n"]["enemy"]) == 3, "combates sin ataque y primer ataque")
	_check(int(Extract.aggregate([])["combats"]) == 0, "serie vacía")


func _test_decompose_and_chain() -> void:
	var a: Dictionary = Extract.pair_features(_extract([_start(), _hit("wolf_1", 1, "player", 2.0),
		_hit("wolf_1", 2, "player", 2.0)], [], E0))
	var b: Dictionary = Extract.pair_features(_extract([_start(), _result("wolf_1", 1, ["defense"], {"reserve": true}),
		_hit("player", 1, "wolf_1", 9.0)], [_row("wolf_1", 1, [], 1)], E3))
	var out: Dictionary = Extract.decompose([{"out_a": "defeat", "out_b": "victory", "a": a, "b": b},
		{"out_a": "victory", "out_b": "victory", "a": a, "b": a}])
	_check(out.keys().size() == 2 and int(out["derrota→victoria"]["n"]) == 1, "grupos por cambio de desenlace")
	var changed: Dictionary = out["derrota→victoria"]
	_check(int(changed["a"]["enemy_attacks"]) == 2 and int(changed["b"]["enemy_attacks"]) == 0
			and int(changed["b"]["enemy_lost_distance"]) == 1 and int(changed["b"]["player_attacks"]) == 1,
			"rasgos de A y de B")
	var split: Dictionary = Extract.chain_split(100, 90, 45, 200, 190, 114)
	_check(is_equal_approx(split["delta"], 12.0) and is_equal_approx(split["from_first"], 2.5)
			and is_equal_approx(split["from_second"], 9.5), "cadena: Δ = 1.º + 2.º (series de tamaños distintos)")


## CLI sobre una carpeta temporal: extrae, reutiliza la caché y genera las tablas.
func _test_cli_round_trip() -> void:
	var root: String = "user://iam2c2a_tmp"
	var labels: Array[String] = ["m2c1b_E0_none_all", "m2c1b_E3_advance_all"]
	DirAccess.make_dir_recursive_absolute("%s/cache" % root)
	for label in labels:
		var dir: String = "%s/%s" % [root, label]
		DirAccess.make_dir_recursive_absolute(dir)
		var zip: ZIPPacker = ZIPPacker.new()
		zip.open("%s/combat_logs.zip" % dir)
		zip.start_file("combat_a.jsonl")
		var lines: String = ""
		for event in [_start(), _hit("wolf_1", 1, "player", 2.0), {"event": "combat_end", "rounds": 1, "statuses": []}]:
			lines += JSON.stringify(event) + "\n"
		zip.write_file(lines.to_utf8_buffer())
		zip.close_file()
		zip.close()
		_write("%s/runs.jsonl" % dir, JSON.stringify({"scenario": "wolves_3", "index": 0, "seed": 1000,
			"outcome": "victory", "cut": false, "log_files": ["combat_a.jsonl"]}) + "\n")
		_write("%s/summary.json" % dir, JSON.stringify({"config": E0}))
	_check(Cli.extract_series("%s/%s" % [root, labels[0]], "%s/cache/a.json" % root, true), "extrae desde el zip")
	_check(Cli.extract_series("%s/%s" % [root, labels[1]], "%s/cache/b.json" % root, true), "extrae la segunda serie")
	var before: int = FileAccess.get_modified_time("%s/cache/a.json" % root)
	_check(Cli.extract_series("%s/%s" % [root, labels[0]], "%s/cache/a.json" % root, false)
			and FileAccess.get_modified_time("%s/cache/a.json" % root) == before, "reanudable: no reescribe")
	var series: Dictionary = {labels[0]: JSON.parse_string(FileAccess.get_file_as_string("%s/cache/a.json" % root)),
		labels[1]: JSON.parse_string(FileAccess.get_file_as_string("%s/cache/b.json" % root))}
	var result: Dictionary = Tables.build(series, root)
	var markdown: String = result["markdown"]
	_check(markdown.contains("## A.") and markdown.contains("## F.") and markdown.contains("victoria→victoria"),
			"tablas A–F y pares de D")
	_remove(root)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(path: String) -> void:
	for child in DirAccess.get_directories_at(path):
		_remove("%s/%s" % [path, child])
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute("%s/%s" % [path, file_name])
	DirAccess.remove_absolute(path)
