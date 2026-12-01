extends Node
## Test IA-1c: TargetPicker, AIActionRequester (fallos y recuperación), telemetría de decisiones
## y resultados, y contratos de código.
## Ejecutar: abrir test/ia1c_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.
##
## Salida esperada que NO es un fallo: líneas «[AIActionRequester] ia1c_actor: pasa el turno (...)»
## (los escenarios de «skipped» las provocan a propósito). No debe aparecer ningún error ni
## advertencia en Depurador → Errores.
##
## Fuera de alcance (se valida en partida real, ver informe): integración con GameLoop/Combat.

const TMP_DIR: String = "user://logs/ia1c_test_tmp"
const ACTOR: String = "ia1c_actor"

var _passed: int = 0
var _failed: int = 0

var _saved_enabled: bool
var _saved_log_dir: String


# ================================================================ dobles de prueba

## Combat simulado: responde DENTRO del emit, como el flujo síncrono real.
## `steps` se consume una por petición: "ok", un código de fallo, o "hold" (sin respuesta).
class FakeCombat extends RefCounted:
	var steps: Array = []
	var requests: Array = []
	var completions: Array = []
	var redecide_calls: int = 0
	var no_redecision: bool = false
	var no_reserve: bool = false

	func emit_cb(signal_name: String, payload: Dictionary) -> void:
		if signal_name == "combat_action_requested":
			requests.append(payload.duplicate(true))
			var step: String = "ok"
			if not steps.is_empty():
				step = String(steps.pop_front())
			if step == "hold":
				return
			if step == "ok":
				complete({"success": true, "actor": payload["actor"], "request_id": payload["request_id"]})
			else:
				EventBus.emit_signal("combat_action_failed", payload["actor"], step, int(payload["request_id"]))
		elif signal_name == "combat_action_completed":
			complete(payload)

	func complete(result: Dictionary) -> void:
		completions.append(result.duplicate(true))
		EventBus.emit_signal("combat_action_completed", result)

	func redecide_cb() -> Dictionary:
		redecide_calls += 1
		if no_redecision:
			return {}
		return {"skill_id": "skill.enemy.basic_attack", "target": "ia1c_target_2"}

	func reserve_cb() -> Dictionary:
		if no_reserve:
			return {}
		return {"skill_id": "skill.enemy.defend", "target": ""}


func _ready() -> void:
	_saved_enabled = CombatTelemetry.enabled
	_saved_log_dir = CombatTelemetry.log_dir

	print("=== IA-1c TEST ===")
	_test_a_target_picker()
	_test_b_requester()
	_test_c_telemetry()
	_test_d_contracts()

	CombatTelemetry.enabled = _saved_enabled
	CombatTelemetry.log_dir = _saved_log_dir
	_clean_dir(TMP_DIR)
	print("=== IA-1c: %d OK, %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _same_list(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if String(a[i]) != String(b[i]):
			return false
	return true


func _clean_dir(dir_path: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)


func _fresh_tmp() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_DIR))
	_clean_dir(TMP_DIR)
	CombatTelemetry.enabled = true
	CombatTelemetry.log_dir = TMP_DIR


func _count_files(dir_path: String) -> int:
	var d: DirAccess = DirAccess.open(ProjectSettings.globalize_path(dir_path))
	if d == null:
		return 0
	return d.get_files().size()


func _read_events(path: String) -> Array:
	var out: Array = []
	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return out
	while not fa.eof_reached():
		var line: String = fa.get_line()
		if line.strip_edges() == "":
			continue
		out.append(JSON.parse_string(line))
	return out


func _events_named(events: Array, event_name: String) -> Array:
	var out: Array = []
	for e in events:
		if typeof(e) == TYPE_DICTIONARY and String(e.get("event", "")) == event_name:
			out.append(e)
	return out


# ================================================================ A — TargetPicker

func _opp(id: String, hp: StringName = &"healthy", threat: StringName = &"low") -> Dictionary:
	return {"id": id, "hp_state": hp, "threat": threat}


func _snap(opponents: Array, last_attacker: String = "") -> Dictionary:
	var ids: Array = []
	for o in opponents:
		ids.append(String(o["id"]))
	return {
		"candidates": [{
			"action_id": "skill.enemy.basic_attack",
			"tags": [&"enemy", &"basic", &"attack"],
			"target_ids": ids,
		}],
		"opponents": opponents,
		"self": {"last_attacker_id": last_attacker},
	}


func _profile(preference: StringName) -> BehaviorProfile:
	var p := BehaviorProfile.new()
	p.target_preference = preference
	return p


func _ctx(seed_value: int = 7) -> CombatAIContext:
	var c := CombatAIContext.new()
	c.set_seed(seed_value)
	return c


func _test_a_target_picker() -> void:
	print("-- A: TargetPicker")

	# weakest: menor hp_state, sin sorteo
	var ctx: CombatAIContext = _ctx()
	var snap: Dictionary = _snap([_opp("a", &"healthy"), _opp("b", &"badly_hurt"), _opp("c", &"hurt")])
	var r: Dictionary = TargetPicker.pick(snap, _profile(&"weakest"), ctx, "skill.enemy.basic_attack")
	_check(r["chosen_id"] == "b" and r["preferred_id"] == "b", "weakest elige al más herido")
	_check(r["tie"] == false and r["rng_state_before"] == r["rng_state_after"], "weakest sin empate no consume RNG")
	_check(_same_list(r["valid_targets"], ["a", "b", "c"]), "valid_targets ordenados")

	# weakest con empate: sorteo, reproducible con la misma semilla
	var tie_snap: Dictionary = _snap([_opp("a", &"badly_hurt"), _opp("b", &"badly_hurt"), _opp("c", &"healthy")])
	var r1: Dictionary = TargetPicker.pick(tie_snap, _profile(&"weakest"), _ctx(99), "")
	var r2: Dictionary = TargetPicker.pick(tie_snap, _profile(&"weakest"), _ctx(99), "")
	_check(r1["tie"] == true and r1["rng_state_before"] != r1["rng_state_after"], "empate real consume RNG")
	_check(r1["chosen_id"] == r2["chosen_id"] and r1["rng_state_after"] == r2["rng_state_after"], "empate reproducible con la misma semilla")
	_check(r1["chosen_id"] == "a" or r1["chosen_id"] == "b", "el sorteo solo elige entre los empatados")

	# most_dangerous
	var danger: Dictionary = _snap([_opp("a", &"healthy", &"low"), _opp("b", &"healthy", &"high"), _opp("c", &"healthy", &"medium")])
	var rd: Dictionary = TargetPicker.pick(danger, _profile(&"most_dangerous"), _ctx(), "")
	_check(rd["chosen_id"] == "b" and rd["tie"] == false, "most_dangerous elige la mayor amenaza")

	# last_attacker válido / inválido
	var rl: Dictionary = TargetPicker.pick(_snap([_opp("a"), _opp("b")], "b"), _profile(&"last_attacker"), _ctx(), "")
	_check(rl["chosen_id"] == "b" and rl["tie"] == false, "last_attacker válido")
	var rn: Dictionary = TargetPicker.pick(_snap([_opp("a"), _opp("b")], "zzz"), _profile(&"last_attacker"), _ctx(), "")
	_check(rn["preferred_id"] == "" and (rn["chosen_id"] == "a" or rn["chosen_id"] == "b"), "last_attacker inválido: sin preferido, elige un válido")
	var rn0: Dictionary = TargetPicker.pick(_snap([_opp("a"), _opp("b")], ""), _profile(&"last_attacker"), _ctx(), "")
	_check(rn0["preferred_id"] == "", "last_attacker vacío: sin preferido")

	# un solo candidato: ninguna preferencia consume RNG
	var single: Dictionary = _snap([_opp("only")])
	var all_quiet: bool = true
	for pref in [&"random", &"weakest", &"most_dangerous", &"last_attacker", &"none"]:
		var rs: Dictionary = TargetPicker.pick(single, _profile(pref), _ctx(), "")
		if rs["chosen_id"] != "only" or rs["rng_state_before"] != rs["rng_state_after"]:
			all_quiet = false
	_check(all_quiet, "un único objetivo: se elige y no se consume RNG (todas las preferencias)")

	# sin objetivos válidos (0 PV / huidos ya los excluye Combat: candidatas sin target_ids)
	var empty_snap: Dictionary = {
		"candidates": [{"action_id": "skill.enemy.basic_attack", "tags": [&"attack"], "target_ids": []}],
		"opponents": [],
		"self": {},
	}
	var re: Dictionary = TargetPicker.pick(empty_snap, _profile(&"random"), _ctx(), "")
	_check(re["chosen_id"] == "" and re["valid_targets"].is_empty() and re["rng_state_before"] == re["rng_state_after"], "sin objetivos: chosen vacío y sin RNG")

	# candidatas que no son ataque o de otra acción no cuentan
	var mixed: Dictionary = {
		"candidates": [
			{"action_id": "skill.enemy.defend", "tags": [&"defense"], "target_ids": ["x"]},
			{"action_id": "skill.enemy.heavy_attack", "tags": [&"attack"], "target_ids": ["y"]},
			{"action_id": "skill.enemy.basic_attack", "tags": [&"attack"], "target_ids": ["a"]},
		],
		"opponents": [_opp("a"), _opp("y")],
		"self": {},
	}
	var rm: Dictionary = TargetPicker.pick(mixed, _profile(&"none"), _ctx(), "skill.enemy.basic_attack")
	_check(_same_list(rm["valid_targets"], ["a"]) and rm["chosen_id"] == "a", "attack_action_id filtra y las no ofensivas se ignoran")
	var rm_all: Dictionary = TargetPicker.pick(mixed, _profile(&"none"), _ctx(), "")
	_check(_same_list(rm_all["valid_targets"], ["a", "y"]), "sin filtro cuentan todas las ofensivas (no las de defensa)")

	# perfil nulo → preferencia none, elige entre los válidos
	var rnull: Dictionary = TargetPicker.pick(_snap([_opp("a"), _opp("b")]), null, _ctx(), "")
	_check(rnull["preference"] == "none" and (rnull["chosen_id"] == "a" or rnull["chosen_id"] == "b"), "perfil nulo → none")

	# orden de las candidatas barajado: mismo resultado
	var fwd: Dictionary = _snap([_opp("a"), _opp("b"), _opp("c")])
	var rev: Dictionary = {
		"candidates": [{
			"action_id": "skill.enemy.basic_attack",
			"tags": [&"attack"],
			"target_ids": ["c", "b", "a"],
		}],
		"opponents": [_opp("c"), _opp("b"), _opp("a")],
		"self": {},
	}
	var rf: Dictionary = TargetPicker.pick(fwd, _profile(&"random"), _ctx(5), "")
	var rr: Dictionary = TargetPicker.pick(rev, _profile(&"random"), _ctx(5), "")
	_check(rf["chosen_id"] == rr["chosen_id"] and rf["rng_state_after"] == rr["rng_state_after"], "candidatas barajadas: misma decisión")

	# pureza: el snapshot no se modifica
	var original: Dictionary = _snap([_opp("a", &"hurt"), _opp("b", &"badly_hurt")], "a")
	var before_text: String = var_to_str(original)
	TargetPicker.pick(original, _profile(&"weakest"), _ctx(), "")
	TargetPicker.pick(original, _profile(&"random"), _ctx(), "")
	_check(var_to_str(original) == before_text, "pick() no modifica el snapshot")

	# reproducibilidad de una secuencia entera de sorteos
	var seq_a: Array = []
	var seq_b: Array = []
	var ca: CombatAIContext = _ctx(2026)
	var cb: CombatAIContext = _ctx(2026)
	var three: Dictionary = _snap([_opp("a"), _opp("b"), _opp("c")])
	for i in 30:
		seq_a.append(TargetPicker.pick(three, _profile(&"random"), ca, "")["chosen_id"])
		seq_b.append(TargetPicker.pick(three, _profile(&"random"), cb, "")["chosen_id"])
	_check(_same_list(seq_a, seq_b), "30 sorteos con la misma semilla: misma secuencia")

	# estadística: random es ~uniforme (semilla fija → resultado determinista)
	var counts: Dictionary = {"a": 0, "b": 0, "c": 0}
	var cs: CombatAIContext = _ctx(12345)
	for i in 600:
		var pick_id: String = String(TargetPicker.pick(three, _profile(&"random"), cs, "")["chosen_id"])
		counts[pick_id] = int(counts[pick_id]) + 1
	var uniform: bool = true
	for key in counts.keys():
		if int(counts[key]) < 140 or int(counts[key]) > 260:
			uniform = false
	print("        random 600 sorteos: ", counts)
	_check(uniform, "random reparte de forma ~uniforme entre 3 objetivos (140-260 de 600 cada uno)")


# ================================================================ B — AIActionRequester

func _make_requester(fake: FakeCombat) -> AIActionRequester:
	var r := AIActionRequester.new()
	r.require_combat = false
	r.emitter = fake.emit_cb
	r.redecider = fake.redecide_cb
	r.reserve_provider = fake.reserve_cb
	r.setup(ACTOR)
	return r


func _skipped(fake: FakeCombat) -> Array:
	var out: Array = []
	for c in fake.completions:
		if bool(c.get("skipped", false)):
			out.append(c)
	return out


func _test_b_requester() -> void:
	print("-- B: AIActionRequester")

	# 1. Camino feliz
	var f1 := FakeCombat.new()
	var r1: AIActionRequester = _make_requester(f1)
	r1.begin(5, "skill.enemy.basic_attack", "ia1c_target")
	_check(f1.requests.size() == 1 and f1.completions.size() == 1, "feliz: 1 petición y 1 cierre")
	_check(not bool(f1.completions[0].get("skipped", false)) and not r1.is_busy(), "feliz: cierre real y sin estado pendiente")
	_check(int(f1.requests[0]["decision_seq"]) == 5 and int(f1.requests[0]["attempt"]) == 1 and f1.requests[0]["reserve"] == false, "feliz: decision_seq, attempt y reserve en la petición")
	r1.shutdown()

	# 2. STALE → reintento con request_id nuevo y el mismo decision_seq
	var f2 := FakeCombat.new()
	f2.steps = ["INVALID_TARGET", "ok"]
	var r2: AIActionRequester = _make_requester(f2)
	r2.begin(5, "skill.enemy.basic_attack", "ia1c_target")
	_check(f2.requests.size() == 2 and f2.redecide_calls == 1, "STALE: un reintento tras re-decidir")
	_check(int(f2.requests[0]["request_id"]) != int(f2.requests[1]["request_id"]), "STALE: el reintento usa un request_id nuevo")
	_check(int(f2.requests[1]["request_id"]) > int(f2.requests[0]["request_id"]), "STALE: los request_id crecen")
	_check(int(f2.requests[0]["decision_seq"]) == 5 and int(f2.requests[1]["decision_seq"]) == 5, "STALE: mismo decision_seq")
	_check(int(f2.requests[1]["attempt"]) == 2 and String(f2.requests[1]["target"]) == "ia1c_target_2", "STALE: attempt 2 con el objetivo re-decidido")
	_check(f2.completions.size() == 1 and not bool(f2.completions[0].get("skipped", false)), "STALE: exactamente un cierre (no skipped)")
	r2.shutdown()

	# 3. Reintentos agotados → una reserva
	var f3 := FakeCombat.new()
	f3.steps = ["INVALID_TARGET", "INVALID_TARGET", "INVALID_TARGET", "ok"]
	var r3: AIActionRequester = _make_requester(f3)
	r3.begin(6, "skill.enemy.basic_attack", "ia1c_target")
	_check(f3.requests.size() == 4 and f3.redecide_calls == 2, "agotados: 3 intentos (2 reintentos) y después la reserva")
	_check(f3.requests[3]["reserve"] == true and String(f3.requests[3]["skill_id"]) == "skill.enemy.defend", "agotados: la 4.ª petición es la reserva")
	_check(int(f3.requests[3]["decision_seq"]) == 6, "agotados: la reserva conserva el decision_seq")
	_check(f3.completions.size() == 1 and _skipped(f3).is_empty(), "agotados: un solo cierre, el de la reserva")
	r3.shutdown()

	# 4. ERROR → reserva sin reintentar
	var f4 := FakeCombat.new()
	f4.steps = ["SKILL_NOT_FOUND", "ok"]
	var r4: AIActionRequester = _make_requester(f4)
	r4.begin(7, "skill.enemy.basic_attack", "ia1c_target")
	_check(f4.redecide_calls == 0, "ERROR: no se re-decide ni se reintenta")
	_check(f4.requests.size() == 2 and f4.requests[1]["reserve"] == true, "ERROR: va directa a la reserva")
	_check(f4.completions.size() == 1 and _skipped(f4).is_empty(), "ERROR: un solo cierre")
	r4.shutdown()

	# 5. La reserva también falla → skipped, sin reintentar la reserva
	print("  (a continuación: líneas «pasa el turno» provocadas a propósito)")
	var f5 := FakeCombat.new()
	f5.steps = ["SKILL_NOT_FOUND", "SKILL_NOT_FOUND"]
	var r5: AIActionRequester = _make_requester(f5)
	r5.begin(8, "skill.enemy.basic_attack", "ia1c_target")
	_check(f5.requests.size() == 2, "reserva fallida: la reserva no se reintenta")
	_check(_skipped(f5).size() == 1 and f5.completions.size() == 1, "reserva fallida: exactamente un cierre, skipped")
	if _skipped(f5).size() == 1:
		var sk: Dictionary = _skipped(f5)[0]
		_check(String(sk.get("reason", "")).begins_with("reserve_failed") and int(sk.get("decision_seq", -1)) == 8, "reserva fallida: motivo y decision_seq en el cierre")
		_check(sk.get("success", true) == false and String(sk.get("actor", "")) == ACTOR, "reserva fallida: success=false y actor")
	r5.shutdown()

	# 6. Sin reserva disponible → skipped
	var f6 := FakeCombat.new()
	f6.no_reserve = true
	f6.steps = ["SKILL_NOT_FOUND"]
	var r6: AIActionRequester = _make_requester(f6)
	r6.begin(9, "skill.enemy.basic_attack", "ia1c_target")
	_check(f6.requests.size() == 1 and _skipped(f6).size() == 1 and f6.completions.size() == 1, "sin reserva: 1 petición y un skipped")
	r6.shutdown()

	# 7. STALE sin nada que re-decidir → reserva
	var f7 := FakeCombat.new()
	f7.no_redecision = true
	f7.steps = ["ON_COOLDOWN", "ok"]
	var r7: AIActionRequester = _make_requester(f7)
	r7.begin(10, "skill.enemy.basic_attack", "ia1c_target")
	_check(f7.requests.size() == 2 and f7.requests[1]["reserve"] == true and f7.completions.size() == 1, "STALE sin re-decisión: pasa a la reserva")
	r7.shutdown()

	# 8. Respuestas ajenas se ignoran
	var f8 := FakeCombat.new()
	f8.steps = ["hold"]
	var r8: AIActionRequester = _make_requester(f8)
	r8.begin(11, "skill.enemy.basic_attack", "ia1c_target")
	var pending: int = r8.pending_request_id()
	EventBus.emit_signal("combat_action_failed", ACTOR, "INVALID_TARGET", pending + 999)
	EventBus.emit_signal("combat_action_failed", "otro_actor", "INVALID_TARGET", pending)
	_check(f8.requests.size() == 1 and r8.is_busy() and r8.pending_request_id() == pending, "ajenas: un fallo de otro request_id o de otro actor no hace nada")
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": ACTOR, "request_id": pending + 999})
	_check(r8.is_busy(), "ajenas: un cierre de otro request_id no libera la petición")
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": ACTOR, "request_id": pending})
	_check(not r8.is_busy(), "ajenas: el cierre de la propia petición sí la libera")
	r8.shutdown()

	# 9. skip() directo
	var f9 := FakeCombat.new()
	var r9: AIActionRequester = _make_requester(f9)
	r9.skip("no_valid_action", 12)
	_check(f9.completions.size() == 1 and _skipped(f9).size() == 1, "skip(): un único cierre skipped")
	if f9.completions.size() == 1:
		_check(int(f9.completions[0].get("decision_seq", -1)) == 12 and int(f9.completions[0].get("request_id", 0)) == -1, "skip(): decision_seq y request_id -1 (sin petición)")
		_check(String(f9.completions[0].get("reason", "")) == "no_valid_action", "skip(): motivo")
	r9.shutdown()

	# 10. begin_fallback: con reserva la usa; sin reserva, skipped
	var f10 := FakeCombat.new()
	var r10: AIActionRequester = _make_requester(f10)
	r10.begin_fallback(13, "no_offensive_candidates")
	_check(f10.requests.size() == 1 and f10.requests[0]["reserve"] == true and f10.completions.size() == 1 and _skipped(f10).is_empty(), "begin_fallback: usa la reserva")
	r10.shutdown()
	var f11 := FakeCombat.new()
	f11.no_reserve = true
	var r11: AIActionRequester = _make_requester(f11)
	r11.begin_fallback(14, "no_offensive_candidates")
	_check(f11.requests.is_empty() and _skipped(f11).size() == 1 and f11.completions.size() == 1, "begin_fallback sin reserva: skipped sin pedir nada")
	r11.shutdown()

	# 11. Tras shutdown() no reacciona
	var f12 := FakeCombat.new()
	f12.steps = ["hold"]
	var r12: AIActionRequester = _make_requester(f12)
	r12.begin(15, "skill.enemy.basic_attack", "ia1c_target")
	var pending12: int = r12.pending_request_id()
	r12.shutdown()
	EventBus.emit_signal("combat_action_failed", ACTOR, "INVALID_TARGET", pending12)
	_check(f12.requests.size() == 1 and not r12.is_busy(), "shutdown(): no reacciona a fallos posteriores")

	# 12. Cada petición recibe un request_id distinto (varias decisiones seguidas)
	var f13 := FakeCombat.new()
	var r13: AIActionRequester = _make_requester(f13)
	for seq in 5:
		r13.begin(seq, "skill.enemy.basic_attack", "ia1c_target")
	var ids: Dictionary = {}
	for req in f13.requests:
		ids[int(req["request_id"])] = true
	_check(f13.requests.size() == 5 and ids.size() == 5, "5 decisiones: 5 request_id distintos")
	r13.shutdown()


# ================================================================ C — telemetría

func _open_recorder() -> Dictionary:
	_fresh_tmp()
	var t := CombatTelemetry.new()
	t.begin({"marker": "ia1c"})
	var rec := CombatTelemetryRecorder.new()
	rec.setup(t)
	return {"t": t, "rec": rec}


func _close_recorder(handles: Dictionary) -> Array:
	var t: CombatTelemetry = handles["t"]
	var rec: CombatTelemetryRecorder = handles["rec"]
	rec.detach()
	t.end({"outcome": "test"})
	return _read_events(t.current_path())


func _started(actor: String, request_id: int, extra: Dictionary = {}) -> Dictionary:
	var data: Dictionary = {
		"actor": actor,
		"skill_id": "skill.enemy.basic_attack",
		"target": "ia1c_target",
		"request_id": request_id,
	}
	data.merge(extra, true)
	return data


func _test_c_telemetry() -> void:
	print("-- C: telemetría de decisiones y resultados")

	# 1. Decisión → STALE → decisión → OK, correlacionadas por decision_seq
	var h1: Dictionary = _open_recorder()
	EventBus.emit_signal("ai_decision_made", {"decision_seq": 0, "actor_id": ACTOR, "kind": "target_picker", "attempt": 1, "chosen_id": "ia1c_target"})
	EventBus.emit_signal("combat_action_started", _started(ACTOR, 100, {"decision_seq": 0, "attempt": 1, "reserve": false, "source": "ai"}))
	EventBus.emit_signal("combat_action_failed", ACTOR, "INVALID_TARGET", 100)
	EventBus.emit_signal("ai_decision_made", {"decision_seq": 0, "actor_id": ACTOR, "kind": "target_picker", "attempt": 2, "chosen_id": "ia1c_target"})
	EventBus.emit_signal("combat_action_started", _started(ACTOR, 101, {"decision_seq": 0, "attempt": 2, "reserve": false, "source": "ai"}))
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": ACTOR, "request_id": 101, "damage": 3.5, "critical": false})
	var ev1: Array = _close_recorder(h1)
	_check(ev1.size() == 6, "C1: combat_start, 2 decisiones, STALE, OK y combat_end (6 líneas)")
	var seq_ok: bool = true
	for i in ev1.size():
		if typeof(ev1[i]) != TYPE_DICTIONARY or int(ev1[i].get("event_seq", -1)) != i:
			seq_ok = false
	_check(seq_ok, "C1: event_seq consecutivo sin huecos")
	var results1: Array = _events_named(ev1, "action_result")
	if results1.size() == 2:
		var stale: Dictionary = results1[0]
		var okr: Dictionary = results1[1]
		_check(stale["status"] == "STALE" and stale["reason_code"] == "INVALID_TARGET" and int(stale["request_id"]) == 100 and int(stale["attempt"]) == 1, "C1: el STALE sale con SU request_id y attempt 1")
		_check(okr["status"] == "OK" and int(okr["request_id"]) == 101 and int(okr["attempt"]) == 2 and okr["reserve"] == false, "C1: el OK del reintento sale con el request_id 101 y attempt 2")
		_check(int(stale["decision_seq"]) == 0 and int(okr["decision_seq"]) == 0, "C1: ambos resultados correlan con su decisión (decision_seq 0)")
		_check(float(okr["damage"]) == 3.5 and okr["critical"] == false, "C1: el OK trae los datos del resultado")
	else:
		_check(false, "C1: dos action_result (STALE y OK)")
	_check(_events_named(ev1, "decision").size() == 2, "C1: dos decisiones registradas")

	# 2. Acción del jugador: sin decision_seq, source player
	var h2: Dictionary = _open_recorder()
	EventBus.emit_signal("combat_action_started", _started("player", 300))
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": "player", "request_id": 300})
	var ev2: Array = _close_recorder(h2)
	var r2: Array = _events_named(ev2, "action_result")
	if r2.size() == 1:
		_check(r2[0].has("decision_seq") and r2[0]["decision_seq"] == null, "C2: el jugador no tiene decision_seq (null)")
		_check(r2[0]["source"] == "player" and r2[0]["status"] == "OK", "C2: source player")
	else:
		_check(false, "C2: un action_result del jugador")

	# 3. Valores no finitos → null
	var h3: Dictionary = _open_recorder()
	EventBus.emit_signal("combat_action_started", _started(ACTOR, 400, {"decision_seq": 1, "attempt": 1}))
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": ACTOR, "request_id": 400, "damage": NAN})
	var ev3: Array = _close_recorder(h3)
	var r3: Array = _events_named(ev3, "action_result")
	_check(r3.size() == 1 and r3[0]["damage"] == null, "C3: NaN → null en el log")

	# 4. ERROR → action_result ERROR + evento error con el mismo request_id
	var h4: Dictionary = _open_recorder()
	EventBus.emit_signal("combat_action_started", _started(ACTOR, 500, {"decision_seq": 2, "attempt": 1}))
	EventBus.emit_signal("combat_action_failed", ACTOR, "SKILL_NOT_FOUND", 500)
	var ev4: Array = _close_recorder(h4)
	var r4: Array = _events_named(ev4, "action_result")
	var e4: Array = _events_named(ev4, "error")
	_check(r4.size() == 1 and r4[0]["status"] == "ERROR" and r4[0]["reason_code"] == "SKILL_NOT_FOUND" and int(r4[0]["request_id"]) == 500, "C4: ERROR con su request_id")
	_check(e4.size() == 1 and int(e4[0]["details"]["request_id"]) == 500, "C4: evento error con el mismo request_id")

	# 5. SKIPPED
	var h5: Dictionary = _open_recorder()
	EventBus.emit_signal("combat_action_completed", {"skipped": true, "success": false, "actor": ACTOR, "request_id": -1, "reason": "no_valid_action", "decision_seq": 7})
	var ev5: Array = _close_recorder(h5)
	var r5: Array = _events_named(ev5, "action_result")
	_check(r5.size() == 1 and r5[0]["status"] == "SKIPPED" and r5[0]["reason_code"] == "no_valid_action" and int(r5[0]["decision_seq"]) == 7, "C5: SKIPPED con motivo y decision_seq (aunque no haya petición)")

	# 6. El cierre de una petición que ya falló no es otro resultado (DISARMED del jugador)
	var h6: Dictionary = _open_recorder()
	EventBus.emit_signal("combat_action_started", _started("player", 600))
	EventBus.emit_signal("combat_action_failed", "player", "DISARMED", 600)
	EventBus.emit_signal("combat_action_completed", {"success": false, "actor": "player", "request_id": 600})
	var ev6: Array = _close_recorder(h6)
	_check(_events_named(ev6, "action_result").size() == 1, "C6: fallo + cierre de la misma petición = un solo action_result")

	# 7. Telemetría desactivada: no crea fichero y los eventos no lanzan
	_fresh_tmp()
	CombatTelemetry.enabled = false
	var t7 := CombatTelemetry.new()
	var opened: bool = t7.begin({})
	var rec7 := CombatTelemetryRecorder.new()
	rec7.setup(t7)
	EventBus.emit_signal("ai_decision_made", {"decision_seq": 0, "actor_id": ACTOR, "kind": "target_picker"})
	EventBus.emit_signal("combat_action_started", _started(ACTOR, 700, {"decision_seq": 0}))
	EventBus.emit_signal("combat_action_failed", ACTOR, "INVALID_TARGET", 700)
	EventBus.emit_signal("combat_action_completed", {"success": true, "actor": ACTOR, "request_id": 700})
	rec7.detach()
	t7.end({})
	_check(not opened and not t7.is_active() and _count_files(TMP_DIR) == 0, "C7: enabled=false → no abre ni crea ningún fichero")
	CombatTelemetry.enabled = true

	# 8. Las decisiones no dependen de la telemetría ni la consumen
	var ctx_on: CombatAIContext = _ctx(77)
	var ctx_off: CombatAIContext = _ctx(77)
	var h8: Dictionary = _open_recorder()
	var three: Dictionary = _snap([_opp("a"), _opp("b"), _opp("c")])
	var with_telemetry: Array = []
	var without_telemetry: Array = []
	for i in 10:
		var d_on: Dictionary = TargetPicker.pick(three, _profile(&"random"), ctx_on, "")
		EventBus.emit_signal("ai_decision_made", {"decision_seq": i, "actor_id": ACTOR, "kind": "target_picker", "rng_state_before": d_on["rng_state_before"], "rng_state_after": d_on["rng_state_after"]})
		with_telemetry.append(d_on["chosen_id"])
		without_telemetry.append(TargetPicker.pick(three, _profile(&"random"), ctx_off, "")["chosen_id"])
	_close_recorder(h8)
	_check(_same_list(with_telemetry, without_telemetry) and ctx_on.rng_state_string() == ctx_off.rng_state_string(), "C8: con y sin telemetría, mismas decisiones y mismo estado del RNG de IA")


# ================================================================ D — contratos de código

const SCANNED_FILES: Array[String] = [
	"res://core/ai/target_picker.gd",
	"res://core/ai/ai_action_requester.gd",
	"res://core/ai/combat_telemetry_recorder.gd",
	"res://core/ai/combat_ai_context.gd",
	"res://core/combat/enemy_ai.gd",
	"res://core/companions/companion_ai.gd",
	"res://core/ai/ai_decision_runner.gd",
	"res://core/ai/combat_orders.gd",
]


func _test_d_contracts() -> void:
	print("-- D: contratos")
	_check(CombatTelemetry.AI_VERSION == "0.5.0", "AI_VERSION es 0.5.0")

	var private_access: RegEx = RegEx.create_from_string("[A-Za-z0-9_\\)\\]]\\._[A-Za-z]")
	var offenders: Array[String] = []
	var no_temporal: bool = true
	var no_color: bool = true
	for path in SCANNED_FILES:
		var text: String = FileAccess.get_file_as_string(path)
		if text.is_empty():
			offenders.append("%s (no legible)" % path)
			continue
		var line_no: int = 0
		for line in text.split("\n"):
			line_no += 1
			var code: String = line.split("#")[0]
			if private_access.search(code) != null:
				offenders.append("%s:%d" % [path.get_file(), line_no])
		if text.contains("TEMPORAL IA-1c"):
			no_temporal = false
		if text.contains("Color("):
			no_color = false
	if not offenders.is_empty():
		print("        acceso a miembros privados: ", offenders)
	_check(offenders.is_empty(), "ningún fichero de IA accede a miembros privados de otro objeto")
	_check(no_temporal, "no queda ningún parche «TEMPORAL IA-1c»")
	_check(no_color, "sin Color(...) suelto en los ficheros de IA")
