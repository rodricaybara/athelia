extends Node

## CombatSimRunner — Ejecutor de series de combates sin intervención (IA-5a). SOLO PRUEBAS.
##
## Juega combates REALES (el motor de siempre: GameLoop, Combat, CombatProductionScene, IA y
## telemetría) sin interfaz, con el protagonista llevado por SimPlayer. No hay simulador
## paralelo de reglas. Cada combate parte de un SessionReset y de un reparto reproducible:
## misma semilla ⇒ mismo desenlace (se siembran el RNG de combate, el de IA y el global).
##
## Lanzar (PowerShell, desde la raíz del proyecto; $godot = ruta del ejecutable):
##   & $godot --headless --path (Get-Location) res://test/tools/combat_sim_runner.tscn -- --scenario=lair_alerted --n=300 --label=base
## Argumentos (tras `--`):
##   --scenario=<id|all>   escenario de data/combat_scenarios.json (por defecto: all)
##   --n=<combates>        combates por escenario (por defecto 10)
##   --label=<texto>       etiqueta de la serie → version.run_label y carpeta de logs
##   --order=<orden>       orden de Mira (por defecto la del fichero)
##   --seed-base=<int>     primera semilla (por defecto la del fichero)
##   --hero=<id>           protagonista creado por profesión con CharacterBuilder (Spike 30d, ver
##                         test/tools/data/creation_bank.json); sin él, el héroe de referencia
##   --series=<a|b>        con --hero: a = solo técnicas anteriores a la 29; b = todas las elegidas
##   --movement-policy=<p> (M-2B) política de movimiento del protagonista: none, advance o hold
##                         (por defecto la de sim_player_policy.json: none). Queda en
##                         version.movement_policy de cada log
##   --enforce-range=<r>   (M-2B) roles a los que se exige el alcance SOLO durante esta serie:
##                         lista con comas de player, enemy, companion. Queda en config.rules
##   --ai-movement=<r>     (M-2B) roles de IA que se mueven SOLO durante esta serie: enemy, companion.
##                         Ninguno de los dos argumentos escribe en data/
##   --movement-policy=kite (M-2C.1a) política de PRUEBA de estrés (ver SimPlayer): no es conducta normal
##   --weapon=<item_id>    (M-2C.1a) equipa ese arma al protagonista con Equipment.equip_item, sin tocar
##                         datos. Se rechaza con error claro si el héroe no tiene su habilidad de arma o
##                         si ninguna acción de su orden de ataque puede usarla (WRONG_WEAPON). Queda en
##                         runs.jsonl (`weapon`) y summary.json (`config.weapon`). Sin él, un héroe del
##                         banco puede traer su `weapon` en creation_bank.json
##   --sampling=on|off     (M-2C.1a) muestreo observacional del tablero (BoardSampler). Por defecto off.
##                         No altera los eventos. Escribe sampling.jsonl junto a los logs
##   --plan-tie-reachable=<r> (M-2D.2) roles de IA (enemy, companion) que, SOLO durante esta serie,
##                         desempatan a favor de un oponente alcanzable. Sin él, lo que diga data/
##   --turn-trace=tie      (M-2D.2) guarda solo las intervenciones del desempate, sin categorías; exige el
##                         movimiento de enemy y --plan-tie-reachable con enemy
##   --turn-trace=on|off   (M-2D.1) medición pasiva de los turnos enemigos (CombatTurnTrace). Por defecto
##                         off. Exige --enforce-range con enemy y el movimiento enemigo encendido. No altera
##                         eventos, runs.jsonl ni summary.json: escribe turns.jsonl junto a los logs
##   --allow-dirty         (M-2C.1a) permite empezar con cambios sin comprometer (la serie queda marcada).
##                         Por defecto el ejecutor se NIEGA a empezar si `git status --porcelain` no está vacío
##   --no-report           no generar report.md / report.json al terminar (por defecto sí)
##   --variant=<id>        variante de data/combat_scenarios.json ("variants"): p. ej. armor_0,
##                         armor_6, armor_12 fijan el armor_rating del grupo aliado. Sin variante,
##                         el equipo es el del juego. Usa un --label distinto por variante.
## Salida: user://logs/combat_sim/<label>/ con un .jsonl por combate, runs.jsonl (un registro
## por combate, con el desenlace real aunque se cortase) y summary.json.

const SCENARIOS_PATH: String = "res://test/tools/data/combat_scenarios.json"
const OUTPUT_ROOT: String = "user://logs/combat_sim"
const PLAYER_ID: String = "player"
const SETTLE_FRAMES: int = 10
# preload y no el class_name: en headless la caché de clases globales no incluye ficheros nuevos
const ReportScript = preload("res://test/tools/combat_report.gd")
const ReferenceHeroScript = preload("res://test/tools/reference_hero.gd")
const BankHeroScript = preload("res://test/tools/bank_hero.gd")
const SamplerScript = preload("res://test/tools/board_sampler.gd")
const TurnTraceScript = preload("res://test/tools/combat_turn_trace.gd")
## git status ignora estas rutas (no son del repositorio: salidas de trabajo de Claude)
const STATUS_IGNORED_PREFIXES: Array[String] = ["Claude outputs/"]
const WEAPON_SLOT: String = "weapon"

var _data: Dictionary = {}
var _label: String = "sim"
var _combat_scene: Node = null
var _combat_done: bool = false
var _outcome: String = ""
var _rounds_seen: int = 0
var _round_limit: int = 60
var _cut_reason: String = ""
var _sim_player: SimPlayer = null
var _runs_file: FileAccess = null
var _out_dir: String = ""
var _variant_id: String = ""
var _write_report: bool = true
var _armor_override: Variant = null   # null = equipo del juego
var _bank_plan: Dictionary = {}   # héroe creado por profesión (--hero); vacío = héroe de referencia
var _skip_reset: bool = false   # cadenas: no reiniciar la sesión entre combates
var _movement_policy: String = ""   # M-2B: vacío = la de sim_player_policy.json
var _range_roles: Variant = null    # M-2B: null = los de data/
var _ai_movement_roles: Variant = null
var _weapon_id: String = ""         # M-2C.1a: arma pedida (argumento o banco)
var _weapon_info: Dictionary = {}   # lo que quedó equipado y qué acciones la usan
var _fatal: String = ""             # error que impide seguir (arma incompatible…)
var _sampling_on: bool = false
var _sampler: RefCounted = null
var _sampling_file: FileAccess = null
var _turn_trace_on: bool = false
var _turn_trace_tie: bool = false
var _tie_roles: Variant = null
var _turn_trace: RefCounted = null
var _turn_trace_file: FileAccess = null
var _allow_dirty: bool = false
var _git_report: Dictionary = {}
var _hero_id: String = ""
var _hero_series: String = ""


func _ready() -> void:
	if has_meta("manual"):
		return   # M-2C.1a: las pruebas configuran el ejecutor a mano y llaman a _run_series ellas mismas
	var args: Dictionary = _parse_args(OS.get_cmdline_user_args())
	_data = _load_json(SCENARIOS_PATH)
	if _data.is_empty():
		push_error("[CombatSimRunner] Escenarios ilegibles: %s" % SCENARIOS_PATH)
		get_tree().quit(2)
		return

	var defaults: Dictionary = _data.get("defaults", {})
	_label = String(args.get("label", "sim"))
	var count: int = int(args.get("n", 10))
	var seed_base: int = int(args.get("seed-base", defaults.get("seed_base", 1000)))
	var order: String = String(args.get("order", defaults.get("mira_order", "free")))
	var wanted: String = String(args.get("scenario", "all"))
	_variant_id = String(args.get("variant", ""))
	_write_report = not args.has("no-report")
	_allow_dirty = args.has("allow-dirty")
	var sampling_arg: String = String(args.get("sampling", "off"))
	if not ["on", "off"].has(sampling_arg):
		push_error("[CombatSimRunner] --sampling debe ser on u off")
		get_tree().quit(2)
		return
	_sampling_on = sampling_arg == "on"
	if not _parse_movement_args(args):
		get_tree().quit(2)
		return
	var trace_arg: String = String(args.get("turn-trace", "off"))
	if not ["on", "off", "tie"].has(trace_arg):
		push_error("[CombatSimRunner] --turn-trace debe ser on, off o tie")
		get_tree().quit(2)
		return
	_turn_trace_tie = trace_arg == "tie"
	_turn_trace_on = trace_arg == "on" or _turn_trace_tie
	if _turn_trace_tie:
		var tied: Array = _tie_roles if _tie_roles != null else Combat.tie_reachable_roles
		var mobile: Array = _ai_movement_roles if _ai_movement_roles != null else Combat.ai_movement_roles
		if not tied.has("enemy") or not mobile.has("enemy"):
			push_error("[CombatSimRunner] --turn-trace=tie exige el movimiento y el desempate de enemy")
			get_tree().quit(2)
			return
	elif _turn_trace_on:
		var enforced: Array = _range_roles if _range_roles != null else Combat.range_enforced_roles
		var moving: Array = _ai_movement_roles if _ai_movement_roles != null else Combat.ai_movement_roles
		if not enforced.has("enemy") or not moving.has("enemy"):
			push_error("[CombatSimRunner] --turn-trace=on exige el alcance y el movimiento de enemy")
			get_tree().quit(2)
			return
	if not _check_tree():
		get_tree().quit(4)
		return
	if args.has("hero"):
		_hero_id = String(args["hero"])
		_hero_series = String(args.get("series", "b"))
		_bank_plan = BankHeroScript.plan(String(args["hero"]), String(args.get("series", "b")))
		if _bank_plan.is_empty():
			push_error("[CombatSimRunner] Héroe desconocido: %s" % String(args["hero"]))
			get_tree().quit(2)
			return
		_weapon_id = String(_bank_plan.get("weapon", ""))
	if args.has("weapon"):
		_weapon_id = String(args["weapon"])
	if not _variant_id.is_empty():
		var variants: Dictionary = _data.get("variants", {})
		if not variants.has(_variant_id):
			push_error("[CombatSimRunner] Variante desconocida: %s" % _variant_id)
			get_tree().quit(2)
			return
		var variant: Dictionary = variants[_variant_id]
		if variant.has("armor_rating"):
			_armor_override = float(variant["armor_rating"])

	var scenario_ids: Array[String] = []
	var all_ids: Array = (_data.get("scenarios", {}) as Dictionary).keys()
	all_ids.sort()
	for scenario_id in all_ids:
		if (wanted == "all" and not _is_chain(String(scenario_id))) or wanted == String(scenario_id):
			scenario_ids.append(String(scenario_id))
	if scenario_ids.is_empty():
		push_error("[CombatSimRunner] Escenario desconocido: %s" % wanted)
		get_tree().quit(2)
		return

	var summary: Dictionary = await _run_series(scenario_ids, count, seed_base, order)
	if not _fatal.is_empty():
		push_error("[CombatSimRunner] Serie abortada: %s" % _fatal)
		print("SERIE ABORTADA: %s" % _fatal)
		get_tree().quit(3)
		return
	print("=== COMBAT SIM: %s%s ===" % [_label, (" · variante " + _variant_id) if not _variant_id.is_empty() else ""])
	for scenario_id in scenario_ids:
		var s: Dictionary = summary["scenarios"][scenario_id]
		print("%-16s n=%d  victoria=%d derrota=%d huida=%d cortados=%d  rondas medias=%.1f  %.1f s (%.0f ms/combate)" % [
			scenario_id, s["n"], s["victory"], s["defeat"], s["escaped"], s["cut"], s["rounds_mean"],
			s["seconds"], s["ms_per_combat"]])
	print("Total: %.1f s · logs en %s" % [summary["seconds"], ProjectSettings.globalize_path(_out_dir)])
	get_tree().quit(0)


## M-2B — --movement-policy, --enforce-range y --ai-movement. false si algún valor no vale.
func _parse_movement_args(args: Dictionary) -> bool:
	if args.has("movement-policy"):
		_movement_policy = String(args["movement-policy"])
		if not SimPlayer.MOVEMENT_POLICIES.has(_movement_policy):
			push_error("[CombatSimRunner] --movement-policy desconocida: %s" % _movement_policy)
			return false
	var allowed: Dictionary = {
		"enforce-range": ["player", "enemy", "companion"],
		"ai-movement": ["enemy", "companion"],
		"plan-tie-reachable": ["enemy", "companion"],
	}
	for key: String in allowed:
		if not args.has(key):
			continue
		var roles: Array[String] = []
		roles.assign(String(args[key]).split(",", false))
		for role in roles:
			if not (allowed[key] as Array).has(role):
				push_error("[CombatSimRunner] --%s: rol desconocido: %s" % [key, role])
				return false
		if key == "enforce-range":
			_range_roles = roles
		elif key == "ai-movement":
			_ai_movement_roles = roles
		else:
			_tie_roles = roles
	return true


# ================================================================ serie

func _run_series(scenario_ids: Array[String], count: int, seed_base: int, order: String) -> Dictionary:
	var defaults: Dictionary = _data.get("defaults", {})
	_round_limit = int(defaults.get("round_limit", 60))
	var frame_limit: int = int(defaults.get("frame_limit", 40000))

	# Estado que se restaura al terminar
	var saved_enabled: bool = CombatTelemetry.enabled
	var saved_log_dir: String = CombatTelemetry.log_dir
	var saved_scale: float = GameLoop.presentation_time_scale
	var saved_verbose: bool = CombatAI.verbose
	var saved_range_roles: Array[String] = Combat.range_enforced_roles.duplicate()
	var saved_ai_movement_roles: Array[String] = Combat.ai_movement_roles.duplicate()
	if _range_roles != null:
		Combat.range_enforced_roles = (_range_roles as Array[String]).duplicate()
	if _ai_movement_roles != null:
		Combat.ai_movement_roles = (_ai_movement_roles as Array[String]).duplicate()
	var saved_tie_roles: Array[String] = Combat.tie_reachable_roles.duplicate()
	if _tie_roles != null:
		Combat.tie_reachable_roles = (_tie_roles as Array[String]).duplicate()
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	var on_ended := Callable(SceneOrchestrator, "_on_combat_ended")
	var state_was_connected: bool = EventBus.game_state_changed.is_connected(on_state)
	var ended_was_connected: bool = EventBus.combat_ended.is_connected(on_ended)
	if state_was_connected:
		EventBus.game_state_changed.disconnect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.disconnect(on_ended)

	_out_dir = "%s/%s" % [OUTPUT_ROOT, _label]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_runs_file = FileAccess.open("%s/runs.jsonl" % _out_dir, FileAccess.WRITE)

	CombatTelemetry.enabled = true
	CombatTelemetry.log_dir = _out_dir
	CombatAI.verbose = false
	GameLoop.presentation_time_scale = float(defaults.get("presentation_time_scale", 0.0))
	CombatRunOverrides.run_label = _label
	CombatRunOverrides.max_files = -1   # sin rotación: la serie entera se conserva

	EventBus.game_state_changed.connect(_on_state_changed)
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.round_started.connect(_on_round_started)

	var series_start: int = Time.get_ticks_msec()
	var summary: Dictionary = {"label": _label, "variant": _variant_id, "n": count, "seed_base": seed_base, "order": order, "scenarios": {},
		"config": _series_config()}
	if _sampling_on:
		_sampling_file = FileAccess.open("%s/sampling.jsonl" % _out_dir, FileAccess.WRITE)
	if _turn_trace_on:
		_turn_trace_file = FileAccess.open("%s/turns.jsonl" % _out_dir, FileAccess.WRITE)
	Engine.print_to_stdout = false

	for scenario_id in scenario_ids:
		var tally: Dictionary = {"n": 0, "victory": 0, "defeat": 0, "escaped": 0, "cut": 0, "rounds_total": 0}
		var scenario_start: int = Time.get_ticks_msec()
		for i in count:
			var run_seed: int = seed_base + i
			var record: Dictionary
			if _is_chain(scenario_id):
				record = await _run_chain(scenario_id, i, run_seed, order, frame_limit)
			else:
				record = await _run_one(scenario_id, i, run_seed, order, frame_limit)
			tally["n"] += 1
			var key: String = String(record["outcome"])
			if tally.has(key) and key != "cut":
				tally[key] += 1
			if bool(record["cut"]):
				tally["cut"] += 1
			tally["rounds_total"] += int(record["rounds"])
			_runs_file.store_line(JSON.stringify(record))
			_runs_file.flush()
			if not _fatal.is_empty():
				break   # arma incompatible u otro error de preparación: no se sigue
		if not _fatal.is_empty():
			summary["scenarios"][scenario_id] = tally
			break
		var elapsed: float = (Time.get_ticks_msec() - scenario_start) / 1000.0
		tally["seconds"] = elapsed
		tally["rounds_mean"] = float(tally["rounds_total"]) / maxf(1.0, float(tally["n"]))
		tally["ms_per_combat"] = elapsed * 1000.0 / maxf(1.0, float(tally["n"]))
		summary["scenarios"][scenario_id] = tally

	Engine.print_to_stdout = true
	summary["seconds"] = (Time.get_ticks_msec() - series_start) / 1000.0

	# Limpieza
	EventBus.game_state_changed.disconnect(_on_state_changed)
	EventBus.combat_ended.disconnect(_on_combat_ended)
	EventBus.round_started.disconnect(_on_round_started)
	_runs_file.close()
	_runs_file = null
	if _sampling_file != null:
		_sampling_file.close()
		_sampling_file = null
	if _turn_trace_file != null:
		_turn_trace_file.close()
		_turn_trace_file = null
	var summary_file: FileAccess = FileAccess.open("%s/summary.json" % _out_dir, FileAccess.WRITE)
	summary_file.store_string(JSON.stringify(summary, "\t"))
	summary_file.close()
	if _write_report:
		_write_report_files()
	await _reset_session()
	SkillRoller.reset_rng()
	CombatRunOverrides.clear()
	Combat.range_enforced_roles = saved_range_roles
	Combat.ai_movement_roles = saved_ai_movement_roles
	Combat.tie_reachable_roles = saved_tie_roles
	CombatTelemetry.enabled = saved_enabled
	CombatTelemetry.log_dir = saved_log_dir
	CombatAI.verbose = saved_verbose
	GameLoop.presentation_time_scale = saved_scale
	if state_was_connected:
		EventBus.game_state_changed.connect(on_state)
	if ended_was_connected:
		EventBus.combat_ended.connect(on_ended)
	return summary


## Un combate completo. Devuelve el registro de runs.jsonl.
func _run_one(scenario_id: String, index: int, run_seed: int, order: String, frame_limit: int) -> Dictionary:
	await _reset_session()
	var scenario: Dictionary = _resolve_scenario(scenario_id)
	if not _skip_reset:
		_create_player()
		if not _fatal.is_empty():   # arma incompatible: no se juega ningún combate
			return {"scenario": scenario_id, "variant": _variant_id, "index": index, "seed": run_seed,
				"outcome": "cut", "engine_outcome": "", "cut": true, "cut_reason": _fatal, "rounds": 0,
				"player_requests": 0, "player": {}, "log_files": [], "weapon": _weapon_info}
	_register_enemies(scenario["enemies"])
	if Party.get_party_members().has("companion_mira"):
		Party.set_default_order("companion_mira", StringName(order))

	# Los tres RNG, reproducibles por semilla
	SkillRoller.set_seed(run_seed)
	seed(run_seed)
	CombatRunOverrides.combat_seed = run_seed
	CombatRunOverrides.ai_seed = ("ai:%d" % run_seed).hash()

	_sim_player = SimPlayer.new()
	add_child(_sim_player)
	var policy: Dictionary = (scenario.get("player_policy", {}) as Dictionary).duplicate()
	policy.merge(_bank_plan.get("policy", {}), true)
	if not _movement_policy.is_empty():
		policy["movement_policy"] = _movement_policy
	_sim_player.setup(policy)
	CombatRunOverrides.movement_policy = _sim_player.movement_policy()
	_sim_player.stuck.connect(_on_player_stuck)

	_sampler = null
	if _sampling_on:
		_sampler = SamplerScript.new()
		_sampler.attach()
		_sampler.begin()
	_turn_trace = null
	if _turn_trace_on:
		_turn_trace = TurnTraceScript.new()
		_turn_trace.attach()   # antes de que exista la escena: se adelanta a los nodos de IA
		_turn_trace.begin(_turn_trace_tie)
	var before: Array[String] = _log_files()
	_combat_done = false
	_outcome = ""
	_rounds_seen = 0
	_cut_reason = ""
	_combat_scene = null

	var enemy_ids: Array[String] = []
	for entry in scenario["enemies"]:
		enemy_ids.append(String(entry["id"]))
	var encounter: CombatEncounterDefinition = null
	var encounter_data: Dictionary = scenario["encounter"]
	if not encounter_data.is_empty():
		encounter = CombatEncounterDefinition.from_dict(encounter_data)
	GameLoop.start_combat(enemy_ids, encounter, "")

	var frames: int = 0
	while not _combat_done and frames < frame_limit:
		await get_tree().process_frame
		frames += 1
	if not _combat_done:
		_cut_reason = "frame_limit"
		_cut_combat()

	for i in SETTLE_FRAMES:   # cierre diferido de la telemetría y baja de los enemigos
		await get_tree().process_frame

	var requests: int = _sim_player.requests.size()
	_sim_player.finalize()
	var player_stats: Dictionary = {
		"actions": _sim_player.actions_by_skill.duplicate(),
		"retries": _sim_player.retries,
		"potions_in_turn": _sim_player.potions_drunk,
		"fallbacks": _sim_player.fallbacks_used,
	}
	if _sim_player.movement_policy() != SimPlayer.MOVE_NONE:
		player_stats["moves"] = _sim_player.moves_made
		player_stats["waits"] = _sim_player.waits
	# M-2C.1a: rechazos y PV perdidos (solo con política espacial o si hubo rechazos: la rama none sin
	# exigir alcance conserva exactamente sus campos de siempre)
	if _sim_player.movement_policy() != SimPlayer.MOVE_NONE or _sim_player.rejections > 0:
		player_stats["rejections"] = _sim_player.rejections
		player_stats["hp_lost"] = snappedf(_sim_player.hp_lost, 0.01)
	if _sim_player.movement_policy() == SimPlayer.MOVE_KITE:
		player_stats["kite_retreat_attack"] = _sim_player.kite_retreat_attack
		player_stats["kite_retreat_no_attack"] = _sim_player.kite_retreat_no_attack
		player_stats["kite_damage_after_retreat"] = snappedf(_sim_player.kite_damage_after_retreat, 0.01)
	_sim_player.detach()
	_sim_player.queue_free()
	_sim_player = null
	if is_instance_valid(_combat_scene):
		_combat_scene.queue_free()
	_combat_scene = null

	var outcome: String = _outcome if _cut_reason.is_empty() else "cut"
	var new_files: Array[String] = []
	for file_name in _log_files():
		if not before.has(file_name):
			new_files.append(file_name)
	var record: Dictionary = {
		"scenario": scenario_id,
		"variant": _variant_id,
		"index": index,
		"seed": run_seed,
		"outcome": outcome,
		"engine_outcome": _outcome,
		"cut": not _cut_reason.is_empty(),
		"cut_reason": _cut_reason,
		"rounds": _rounds_seen,
		"player_requests": requests,
		"player": player_stats,
		"log_files": new_files,
	}
	if not _weapon_info.is_empty():
		record["weapon"] = _weapon_info
	if _sampler != null:
		_sampler.detach()
		var sample: Dictionary = _sampler.finish()
		record["sampling"] = SamplerScript.compact(sample)
		if _sampling_file != null:
			_sampling_file.store_line(JSON.stringify({"scenario": scenario_id, "index": index, "seed": run_seed,
				"log_files": new_files, "sample": sample}))
			_sampling_file.flush()
		_sampler = null
	if _turn_trace != null:
		_turn_trace.detach()
		var trace: Dictionary = _turn_trace.finish()
		if _turn_trace_file != null:
			trace.merge({"scenario": scenario_id, "index": index, "seed": run_seed, "log_files": new_files})
			_turn_trace_file.store_line(JSON.stringify(trace))
			_turn_trace_file.flush()
		_turn_trace = null
	return record


# ================================================================ señales

const POTION_ID: String = "health_potion"


func _is_chain(scenario_id: String) -> bool:
	var scenario: Dictionary = (_data.get("scenarios", {}) as Dictionary).get(scenario_id, {})
	return String(scenario.get("kind", "")) == "chain"


func _ally_ids() -> Array[String]:
	var allies: Array[String] = [PLAYER_ID]
	for member_id in Party.get_party_members():
		if not allies.has(String(member_id)):
			allies.append(String(member_id))
	return allies


func _ally_health_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for entity_id in _ally_ids():
		snapshot[entity_id] = snappedf(Combat.get_hp_ratio(entity_id), 0.01)
	return snapshot


## Cadena de combates SIN reinicio de sesión entre ellos (IA-5b): la salud se arrastra y Mira
## reaparece con 1 PV (lo hace PartyManager al ganar). Entre combates: estamina al máximo (en
## partida real pasan escenas narrativas) y poción a quien esté por debajo de `potion_below`.
## Las pociones del jugador se usan ENTRE combates (no en turno): es una aproximación prudente.
func _run_chain(chain_id: String, index: int, run_seed: int, order: String, frame_limit: int) -> Dictionary:
	var chain: Dictionary = (_data["scenarios"] as Dictionary)[chain_id]
	var steps: Array = chain.get("steps", [])
	var step_records: Array = []
	var log_files: Array = []
	var total_rounds: int = 0
	var last: Dictionary = {}
	for step_index in steps.size():
		var hp_start: Dictionary = {}
		var potions_used: Array = []
		if step_index > 0:
			_skip_reset = true
			potions_used = await _between_combats(chain)
			hp_start = _ally_health_snapshot()
		last = await _run_one(String(steps[step_index]), index, run_seed + step_index * 100000, order, frame_limit)
		total_rounds += int(last["rounds"])
		log_files.append_array(last["log_files"])
		step_records.append({
			"scenario": String(steps[step_index]), "outcome": String(last["outcome"]),
			"rounds": int(last["rounds"]), "hp_start": hp_start, "potions_used": potions_used})
		if step_index == 0:
			var items: Dictionary = chain.get("start_items", {})
			for entity_id in items:
				for item_id in items[entity_id]:
					Inventory.add_item(String(entity_id), String(item_id), int(items[entity_id][item_id]))
		if String(last["outcome"]) != "victory" or bool(last["cut"]):
			break
	_skip_reset = false
	var record: Dictionary = last.duplicate()
	record["scenario"] = chain_id
	record["rounds"] = total_rounds
	record["log_files"] = log_files
	record["chain_steps"] = step_records
	return record


## Lo mismo que hace SceneOrchestrator tras ganar: volver a EXPLORATION. Devuelve quién gastó poción.
func _between_combats(chain: Dictionary) -> Array:
	GameLoop.enter_exploration()
	for i in 3:
		await get_tree().process_frame
	var threshold: float = float((chain.get("between", {}) as Dictionary).get("potion_below", 0.5))
	var used: Array = []
	for entity_id in _ally_ids():
		Resources.restore_resource(entity_id, "stamina")
		if _needs_potion(entity_id, threshold) and Inventory.has_item(entity_id, POTION_ID):
			Inventory.request_use_item(entity_id, POTION_ID)
			used.append(entity_id)
	return used


## IA-5c: con `potion_below_hp` en la política del jugador automático (PV absolutos) se bebe por
## debajo de ese valor; sin él, por la proporción `potion_below` de la cadena (comportamiento de 5b).
func _needs_potion(entity_id: String, ratio_threshold: float) -> bool:
	var below_hp: float = float(SimPlayer.load_policy().get("potion_below_hp", 0.0))
	if below_hp > 0.0:
		return Resources.get_resource_amount(entity_id, "health") < below_hp
	return Combat.get_hp_ratio(entity_id) < ratio_threshold


func _on_state_changed(new_state: int) -> void:
	# Lo que haría SceneOrchestrator: la escena de combate existe antes de combat_started.
	if new_state == GameLoopSystem.GameState.COMBAT_ACTIVE and _combat_scene == null:
		var packed: PackedScene = load(SceneOrchestrator.SCENE_COMBAT) as PackedScene
		_combat_scene = packed.instantiate()
		_combat_scene.name = "CombatScene"
		get_tree().root.add_child(_combat_scene)


func _on_combat_ended(result: String) -> void:
	_combat_done = true
	_outcome = result


func _on_round_started(round_number: int) -> void:
	_rounds_seen = round_number
	if round_number > _round_limit and _cut_reason.is_empty():
		_cut_reason = "round_limit"
		_cut_combat.call_deferred()


func _on_player_stuck(reason: String) -> void:
	if _cut_reason.is_empty():
		_cut_reason = "player_stuck: %s" % reason
		_cut_combat.call_deferred()


## Corta el combate en curso (límite de rondas, atasco). Queda anotado como `cut`.
func _cut_combat() -> void:
	if GameLoop.is_in_combat():
		GameLoop.end_combat("defeat")


# ================================================================ preparación

func _reset_session() -> void:
	if _skip_reset:
		return
	SessionReset.apply()
	GameLoop.current_game_state = GameLoopSystem.GameState.MENU
	for i in 3:
		await get_tree().process_frame


## El protagonista de referencia de los datos (ver ReferenceHero) y la aventura por defecto,
## que une a Mira. No depende de la creación de personaje.
func _create_player() -> void:
	var adventure: String = String((_data.get("defaults", {}) as Dictionary).get("adventure", "telmori"))
	if _bank_plan.is_empty():
		ReferenceHeroScript.create(PLAYER_ID, _data.get("reference_player", {}), adventure)
	elif not BankHeroScript.create(PLAYER_ID, _bank_plan, adventure):
		push_error("[CombatSimRunner] No se pudo crear el héroe del banco")
	_apply_armor_override()
	_equip_weapon()


## Informe de la serie (report.md y report.json junto a los logs). Incluye los combates con
## git_dirty: son de esta misma serie y de una sola copia del árbol de trabajo.
func _write_report_files() -> void:
	var report: Dictionary = ReportScript.build_report(_out_dir, true)
	var title: String = "Informe de combates — %s" % _label
	if not _variant_id.is_empty():
		title += " (variante %s)" % _variant_id
	var text: String = ReportScript.render_markdown(report, title)
	var md: FileAccess = FileAccess.open("%s/report.md" % _out_dir, FileAccess.WRITE)
	if md != null:
		md.store_string(text)
		md.close()
	var js: FileAccess = FileAccess.open("%s/report.json" % _out_dir, FileAccess.WRITE)
	if js != null:
		js.store_string(JSON.stringify(report, "\t"))
		js.close()


## Variante de armadura (solo pruebas): fija el armor_rating de TODO el grupo aliado con un
## modificador "override" de equipo, sin tocar objetos ni código de combate. Debe llamarse con el
## grupo ya formado (Mira se une en AdventureStarter.apply).
func _apply_armor_override() -> void:
	if _armor_override == null:
		return
	var allies: Array = [PLAYER_ID]
	for member_id in Party.get_party_members():
		if not allies.has(String(member_id)):
			allies.append(String(member_id))
	for entity_id in allies:
		var modifier := ModifierDefinition.new()
		modifier.target = "attribute.armor_rating"
		modifier.operation = "override"
		modifier.value = float(_armor_override)
		modifier.condition = "equipped"
		Characters.add_equipped_modifier(String(entity_id), modifier)


## Réplica de NarrativeSceneViewModel._register_combat_enemies().
func _register_enemies(enemies: Array) -> void:
	for entry in enemies:
		var enemy_id: String = String(entry["id"])
		var definition_id: String = String(entry["definition"])
		if not Characters.has_definition(definition_id):
			push_warning("[CombatSimRunner] definición '%s' inexistente para %s: enemy_base" % [definition_id, enemy_id])
			definition_id = "enemy_base"
		if not Characters.has_entity(enemy_id):
			Characters.register_entity(enemy_id, definition_id)
		Resources.register_entity(enemy_id)
		Resources.restore_resource(enemy_id, "health")


## Escenario del fichero → {enemies: [{id, definition}], encounter: Dictionary}.
func _resolve_scenario(scenario_id: String) -> Dictionary:
	var scenario: Dictionary = (_data["scenarios"] as Dictionary)[scenario_id]
	var enemies: Array = []
	var encounter: Dictionary = {}
	if String(scenario.get("kind", "")) == "real":
		var source: Dictionary = scenario["source"]
		var scene_data: Dictionary = _load_json("res://data/narrative_scenes/%s.json" % String(source["scene"]))
		var options: Array = scene_data.get("options", [])
		var outcome: Dictionary = (options[int(source.get("option", 0))] as Dictionary).get(String(source["outcome"]), {})
		var definitions: Dictionary = outcome.get("combat_enemy_definitions", {})
		for enemy_id in outcome.get("combat_enemy_ids", []):
			enemies.append({"id": String(enemy_id), "definition": String(definitions.get(enemy_id, "enemy_base"))})
		encounter = outcome.get("combat_encounter", {})
	else:
		for group in scenario.get("groups", []):
			for i in int(group["count"]):
				enemies.append({"id": "%s_%d" % [String(group["prefix"]), i + 1], "definition": String(group["definition"])})
		encounter = scenario.get("encounter", {})
	return {
		"enemies": enemies,
		"encounter": encounter,
		"player_policy": scenario.get("player_policy", {}),
	}


# ================================================================ utilidades

func _log_files() -> Array[String]:
	var names: Array[String] = []
	var dir: DirAccess = DirAccess.open(_out_dir)
	if dir == null:
		return names
	for file_name in dir.get_files():
		if file_name.begins_with(CombatTelemetry.FILE_PREFIX) and file_name.get_extension() == CombatTelemetry.FILE_EXTENSION:
			names.append(file_name)
	names.sort()
	return names


static func _load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


static func _parse_args(user_args: PackedStringArray) -> Dictionary:
	var result: Dictionary = {}
	for argument in user_args:
		if not argument.begins_with("--"):
			continue
		var body: String = argument.substr(2)
		var split: int = body.find("=")
		if split < 0:
			result[body] = true
		else:
			result[body.substr(0, split)] = body.substr(split + 1)
	return result


# ================================================================ M-2C.1a: arma, árbol y configuración

## Orden de ataque que usará el protagonista (política de datos + escenario + banco).
func _attack_order() -> Array:
	var policy: Dictionary = SimPlayer.load_policy().duplicate()
	policy.merge((_bank_plan.get("policy", {}) as Dictionary), true)
	return (policy.get("attack_order", []) as Array).duplicate()


## Equipa `_weapon_id` con Equipment.equip_item (solo estado de sesión: no toca datos). No fuerza nada:
##   1. el objeto existe, es EQUIPMENT y declara weapon_skill_id;
##   2. el héroe TIENE esa habilidad de arma (si no, el arma no es suya);
##   3. tras equiparla, al menos una acción de su orden de ataque la admite
##      (Combat.get_weapon_block_reason == "", es decir, no da WRONG_WEAPON) y tiene alcance.
## Si algo falla se deshace lo equipado y se anota `_fatal` con un mensaje claro (la serie se aborta).
## `_weapon_info` queda con el alcance de cada acción y las que dan WRONG_WEAPON.
func _equip_weapon() -> void:
	_weapon_info = {}
	if _weapon_id.is_empty():
		return
	var item_def: ItemDefinition = Items.get_item(_weapon_id)
	if item_def == null:
		_fatal = "weapon_error: objeto desconocido '%s'" % _weapon_id
		return
	if item_def.item_type != "EQUIPMENT" or item_def.weapon_skill_id.is_empty():
		_fatal = "weapon_error: '%s' no es un arma (sin weapon_skill_id)" % _weapon_id
		return
	if not Skills.has_skill(PLAYER_ID, item_def.weapon_skill_id):
		_fatal = "weapon_error: WRONG_WEAPON: el héroe no tiene la habilidad %s de '%s'" % [item_def.weapon_skill_id, _weapon_id]
		return
	var previous: String = Equipment.get_equipped_item(PLAYER_ID, WEAPON_SLOT)
	if not Equipment.equip_item(PLAYER_ID, _weapon_id):
		_fatal = "weapon_error: Equipment.equip_item rechazó '%s'" % _weapon_id
		return
	var ranges: Dictionary = {}
	var blocked: Array[String] = []
	for raw in _attack_order():
		var skill_id: String = String(raw)
		if not Skills.has_skill(PLAYER_ID, skill_id):
			continue
		if Combat.get_weapon_block_reason(PLAYER_ID, skill_id) != "":
			blocked.append(skill_id)
			continue
		var reach: int = Combat.get_attack_range(PLAYER_ID, skill_id)
		if reach > 0:
			ranges[skill_id] = reach
	if ranges.is_empty():
		Equipment.unequip_item(PLAYER_ID, _weapon_id)
		if not previous.is_empty():
			Equipment.equip_item(PLAYER_ID, previous)
		_fatal = "weapon_error: WRONG_WEAPON: ninguna acción de %s admite '%s'" % [str(_attack_order()), _weapon_id]
		return
	_weapon_info = {"id": _weapon_id, "weapon_skill_id": item_def.weapon_skill_id,
		"weapon_range": item_def.weapon_range, "range_by_skill": ranges, "wrong_weapon_skills": blocked,
		"hero": _hero_id}


## Lo que identifica a la serie, junto al arma (el header de los eventos no admite campos nuevos
## sin tocar core/): va en summary.json → config.
func _series_config() -> Dictionary:
	var config: Dictionary = {
		"hero": _hero_id, "hero_series": _hero_series, "weapon": _weapon_id,
		"movement_policy": _movement_policy if not _movement_policy.is_empty() else String(SimPlayer.load_policy().get("movement_policy", "none")),
		"enforce_range": _range_roles if _range_roles != null else [],
		"ai_movement": _ai_movement_roles if _ai_movement_roles != null else [],
		"sampling": _sampling_on, "allow_dirty": _allow_dirty, "git": _git_report,
	}
	if _tie_roles != null:
		config["plan_tie_reachable"] = _tie_roles
	return config


## `git status --porcelain` COMPLETO (no solo core/ai y data/…: eso es lo que mira `git_dirty`) y el
## commit. Si hay cambios sin comprometer, o git no responde, el ejecutor se niega a empezar salvo
## --allow-dirty (la serie queda marcada en summary.json). Ignora STATUS_IGNORED_PREFIXES.
func _check_tree() -> bool:
	_git_report = {"checked": false, "commit": "", "clean": false, "status_lines": [], "ignored_lines": []}
	if not OS.has_feature("editor"):
		_git_report["error"] = "compilación exportada: no hay carpeta de proyecto"
	else:
		var root: String = ProjectSettings.globalize_path("res://").rstrip("/\\")
		var head: Dictionary = _run_git(["-C", root, "rev-parse", "--short", "HEAD"])
		var status: Dictionary = _run_git(["--no-optional-locks", "-C", root, "status", "--porcelain"])
		if int(head["code"]) == 0 and int(status["code"]) == 0:
			_git_report["checked"] = true
			_git_report["commit"] = String(head["text"])
			for line in String(status["text"]).split("\n", false):
				# _run_git recorta los espacios del texto entero: la primera línea pierde su sangría (" M ruta")
				var trimmed: String = line.strip_edges()
				var path: String = trimmed.substr(trimmed.find(" ") + 1).strip_edges().trim_prefix("\"").trim_suffix("\"")
				var ignored: bool = false
				for prefix in STATUS_IGNORED_PREFIXES:
					if path.begins_with(prefix):
						ignored = true
				(_git_report["ignored_lines" if ignored else "status_lines"] as Array).append(line)
			_git_report["clean"] = (_git_report["status_lines"] as Array).is_empty()
		else:
			_git_report["error"] = "git no respondió (rev-parse %d, status %d)" % [head["code"], status["code"]]
	if bool(_git_report["clean"]):
		print("[CombatSimRunner] Árbol limpio en %s" % String(_git_report["commit"]))
		return true
	var why: String = "git status --porcelain no está vacío: %s" % str((_git_report["status_lines"] as Array).slice(0, 8)) \
			if bool(_git_report["checked"]) else "no se pudo comprobar el árbol: %s" % String(_git_report.get("error", "?"))
	if _allow_dirty:
		push_warning("[CombatSimRunner] --allow-dirty: se empieza igualmente (%s)" % why)
		print("[CombatSimRunner] AVISO --allow-dirty: %s" % why)
		return true
	push_error("[CombatSimRunner] Serie NO iniciada: %s. Comprométela o usa --allow-dirty." % why)
	print("SERIE NO INICIADA: %s" % why)
	return false


static func _run_git(args: Array) -> Dictionary:
	var output: Array = []
	var code: int = OS.execute(CombatTelemetry.git_command, PackedStringArray(args), output, true)
	return {"code": code, "text": "".join(PackedStringArray(output)).strip_edges()}
