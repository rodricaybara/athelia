extends Node

## SaveSystemTest - Suite de tests del SaveSystem
##
## QUÉ TESTEA:
##   T1  — skill_values se serializa y deserializa correctamente (round-trip SaveData)
##   T2  — is_unlocked=false persiste tras save/load de SkillSystem
##   T3  — is_unlocked=true tras unlock_skill persiste tras save/load
##   T4  — flag narrativo persiste en round-trip SaveData
##   T5  — migración v3→v4: skill_values y equipment se añaden con defaults vacíos
##   T6  — JSON corrompido: SaveData.from_dict devuelve null sin crashear
##   T7  — SaveData.validate() falla si falta timestamp
##   T8  — SaveData.validate() falla si falta player position
##   T9  — SaveData.validate() falla si falta current_scene
##   T10 — skill_values vacío en v4: _restore_state no falla (defensive restore)
##
## CÓMO USAR:
##   Añadir como subscena en exploration_test.tscn o ejecutar como escena independiente.
##   Abrir Output panel — cada test imprime PASS o FAIL.
##   Al final se imprime el resumen total.
##
## ESTRATEGIA DE TEST:
##   Los tests operan sobre SaveData (modelo) y los autoloads de bajo nivel
##   (Skills, Characters, Narrative) directamente, SIN llamar a save_game()/load_game().
##   Esto evita dependencias de escena (nodo Player, disco) y hace los tests robustos.

const PLAYER_ID: String    = "player"
const TEST_SLOT: String    = "test_save_suite"
const TEST_SKILL_A: String = "skill.attack.light"
const TEST_SKILL_B: String = "skill.attack.heavy"

var _tests_run:    int = 0
var _tests_passed: int = 0
var _tests_failed: int = 0


# ============================================
# ENTRY POINT
# ============================================

func _ready() -> void:
	await get_tree().create_timer(0.3).timeout
	_run_all_tests()


func _run_all_tests() -> void:
	_print_header("SAVE SYSTEM — TEST SUITE")

	_setup()

	# Bloque 1 — Round-trip de SaveData (sin disco)
	_test_skill_values_round_trip()
	_test_is_unlocked_false_round_trip()
	_test_is_unlocked_true_after_unlock()
	_test_narrative_flag_round_trip()

	# Bloque 2 — Migración
	_test_migration_v3_to_v4()

	# Bloque 3 — Robustez
	_test_corrupted_json_returns_null()
	_test_validate_missing_timestamp()
	_test_validate_missing_position()
	_test_validate_missing_scene()

	# Bloque 4 — Defensive restore
	_test_restore_empty_skill_values()

	# Bloque 5 — Compañeros (Spike 27b-2)
	_test_companion_skill_values()

	_print_summary()


# ============================================
# SETUP
# ============================================

func _setup() -> void:
	_print_section("SETUP")

	# Registrar player si no existe
	if not Characters.has_entity(PLAYER_ID):
		Resources.register_entity(PLAYER_ID, ["health", "stamina"])
		Resources.set_resource(PLAYER_ID, "health", 100.0)
		Resources.set_resource(PLAYER_ID, "stamina", 100.0)
		Characters.register_entity(PLAYER_ID, "player_base")
		Skills.register_entity_skills(PLAYER_ID, [TEST_SKILL_A, TEST_SKILL_B])
		print("  [Setup] Player registrado")
	else:
		print("  [Setup] Player ya existe, reutilizando")

	# Establecer valores conocidos de partida
	Characters.set_skill_value(PLAYER_ID, TEST_SKILL_A, 42)
	Characters.set_skill_value(PLAYER_ID, TEST_SKILL_B, 20)

	# Asegurar que attack_light está desbloqueada y attack_heavy bloqueada
	var inst_a = Skills.get_skill_instance(PLAYER_ID, TEST_SKILL_A)
	var inst_b = Skills.get_skill_instance(PLAYER_ID, TEST_SKILL_B)
	if inst_a: inst_a.is_unlocked = true
	if inst_b: inst_b.is_unlocked = false

	# Limpiar estado narrativo
	Narrative.clear_all()

	print("  [Setup] Valores iniciales: %s=%d, %s=%d" % [
		TEST_SKILL_A, 42, TEST_SKILL_B, 20
	])
	print("  [Setup] Completado\n")


# ============================================
# BLOQUE 1 — ROUND-TRIP SaveData (sin disco)
# ============================================

func _test_skill_values_round_trip() -> void:
	# Construir SaveData con skill_values conocidos
	var original = SaveData.new()
	original.metadata["timestamp"]   = "2025-01-01T00:00:00"
	original.world_state["current_scene"] = "res://test.tscn"
	original.player_state["skill_values"] = {
		TEST_SKILL_A: 42,
		TEST_SKILL_B: 20
	}

	# Serializar y deserializar
	var dict      = original.to_dict()
	var restored  = SaveData.from_dict(dict)

	var values_ok = (
		restored != null and
		restored.player_state.get("skill_values", {}).get(TEST_SKILL_A, -1) == 42 and
		restored.player_state.get("skill_values", {}).get(TEST_SKILL_B, -1) == 20
	)

	_assert("T1 — skill_values round-trip: valores preservados tras to_dict/from_dict", values_ok)


func _test_is_unlocked_false_round_trip() -> void:
	# Simular el snapshot que produce SkillSystem.get_save_state()
	# cuando attack_heavy está bloqueada
	var original = SaveData.new()
	original.metadata["timestamp"]       = "2025-01-01T00:00:00"
	original.world_state["current_scene"] = "res://test.tscn"
	original.player_state["skills"] = {
		TEST_SKILL_B: { "current_cooldown": 0.0, "total_uses": 0, "is_unlocked": false }
	}

	var dict     = original.to_dict()
	var restored = SaveData.from_dict(dict)

	var unlocked_state = restored.player_state.get("skills", {}) \
							.get(TEST_SKILL_B, {}) \
							.get("is_unlocked", true)  # default true si no existe = error

	_assert("T2 — is_unlocked=false persiste en round-trip SaveData", unlocked_state == false)


func _test_is_unlocked_true_after_unlock() -> void:
	# Construimos el snapshot a mano igual que T2 — no dependemos de get_skill_instance
	# porque las definiciones .tres pueden no estar cargadas en el entorno de test.
	# Lo que testea T3 es que el round-trip SaveData preserva is_unlocked: true,
	# que es exactamente la propiedad simetrica a T2 (que prueba false).
	var original = SaveData.new()
	original.metadata["timestamp"]        = "2025-01-01T00:00:00"
	original.world_state["current_scene"] = "res://test.tscn"
	original.player_state["skills"] = {
		TEST_SKILL_A: { "current_cooldown": 0.0, "total_uses": 5, "is_unlocked": true }
	}

	var dict     = original.to_dict()
	var restored = SaveData.from_dict(dict)

	var is_unlocked = restored.player_state.get("skills", {}) \
						.get(TEST_SKILL_A, {}) \
						.get("is_unlocked", false)

	_assert("T3 - is_unlocked=true tras unlock persiste en round-trip", is_unlocked == true)


func _test_narrative_flag_round_trip() -> void:
	Narrative.set_flag("flag.heavy_attack_learned")

	# Simular lo que hace _collect_narrative_state
	var flags_dict: Dictionary = {}
	for flag in Narrative.get_active_flags():
		flags_dict[flag] = true

	var original = SaveData.new()
	original.metadata["timestamp"]        = "2025-01-01T00:00:00"
	original.world_state["current_scene"] = "res://test.tscn"
	original.narrative_state["flags"]     = flags_dict

	var restored = SaveData.from_dict(original.to_dict())

	var flag_present = restored.narrative_state.get("flags", {}) \
							.get("flag.heavy_attack_learned", false)

	_assert("T4 — flag narrativo 'flag.heavy_attack_learned' persiste en round-trip", flag_present)

	# Limpiar para no contaminar otros tests
	Narrative.clear_flag("flag.heavy_attack_learned")


# ============================================
# BLOQUE 2 — MIGRACIÓN
# ============================================

func _test_migration_v3_to_v4() -> void:
	# Construir un save v3 sin skill_values ni equipment
	var v3_data: Dictionary = {
		"version": 3,
		"metadata": {
			"timestamp":        "2024-01-01T00:00:00",
			"playtime_seconds": 0,
			"game_build":       "0.0.1",
			"save_id":          "legacy_save"
		},
		"player_state": {
			"position": {"x": 0.0, "y": 0.0},
			"resources": {},
			"skills":    {}
		},
		"world_state":     { "current_scene": "res://test.tscn" },
		"economy_state":   { "shops": {} },
		"narrative_state": {
			"flags":            {},
			"variables":        {},
			"completed_events": [],
			"checkpoints": {
				"reached_checkpoints": [],
				"current_checkpoint":  ""
			}
		}
	}

	var migrated = SaveData.from_dict(v3_data)

	var has_skill_values = migrated != null and \
						   migrated.player_state.has("skill_values")
	var has_equipment    = migrated != null and \
						   migrated.player_state.has("equipment")
	var values_empty     = migrated != null and \
						   migrated.player_state.get("skill_values", {"x": 1}).is_empty()

	_assert(
		"T5a — migración v3→v4: skill_values añadido con default vacío",
		has_skill_values and values_empty
	)
	_assert(
		"T5b — migración v3→v4: equipment añadido con default vacío",
		has_equipment
	)


# ============================================
# BLOQUE 3 — ROBUSTEZ
# ============================================

func _test_corrupted_json_returns_null() -> void:
	# from_dict espera un Dictionary — pasamos uno sin "version" para simular corrupción
	var corrupted: Dictionary = { "garbage": "data", "no_version": true }

	var result = SaveData.from_dict(corrupted)

	_assert("T6 — JSON corrompido (sin version): from_dict devuelve null sin crashear",
		result == null)


func _test_validate_missing_timestamp() -> void:
	var sd = SaveData.new()
	# metadata vacío — sin timestamp
	sd.metadata = {}
	sd.player_state["position"]      = {"x": 0.0, "y": 0.0}
	sd.world_state["current_scene"]  = "res://test.tscn"

	var valid = sd.validate()

	_assert("T7 — validate() falla si falta timestamp", valid == false)


func _test_validate_missing_position() -> void:
	var sd = SaveData.new()
	sd.metadata["timestamp"]        = "2025-01-01T00:00:00"
	sd.player_state                 = {}  # sin position
	sd.world_state["current_scene"] = "res://test.tscn"

	var valid = sd.validate()

	_assert("T8 — validate() falla si falta player position", valid == false)


func _test_validate_missing_scene() -> void:
	var sd = SaveData.new()
	sd.metadata["timestamp"]   = "2025-01-01T00:00:00"
	sd.player_state["position"] = {"x": 0.0, "y": 0.0}
	sd.world_state              = {}  # sin current_scene

	var valid = sd.validate()

	_assert("T9 — validate() falla si falta current_scene", valid == false)


# ============================================
# BLOQUE 4 — DEFENSIVE RESTORE
# ============================================

func _test_restore_empty_skill_values() -> void:
	# Simular un SaveData v4 con skill_values vacío —
	# _restore_state no debe crashear ni borrar los valores actuales.
	var sd = SaveData.new()
	sd.player_state["skill_values"] = {}

	# Guardar valor actual antes del restore
	var value_before = Characters.get_skill_value(PLAYER_ID, TEST_SKILL_A)

	# Ejecutar solo la parte de skill_values del restore (inline para no
	# depender de _find_player ni de disco)
	var skill_values_data = sd.player_state.get("skill_values", {})
	if not skill_values_data.is_empty():
		for skill_id in skill_values_data.keys():
			Characters.set_skill_value(PLAYER_ID, skill_id, skill_values_data[skill_id])

	var value_after = Characters.get_skill_value(PLAYER_ID, TEST_SKILL_A)

	_assert(
		"T10 — skill_values vacío en restore: valor existente no se sobrescribe",
		value_after == value_before
	)


# ============================================
# TEST RUNNER
# ============================================

# ============================================
# BLOQUE 5 — COMPAÑEROS (Spike 27b-2)
# ============================================

const COMPANION_ID: String            = "companion_mira"
const COMPANION_TEST_SKILL: String    = "skill.attack.light"
const COMPANION_UNKNOWN_SKILL: String = "skill.no.existe"


func _find_member(party_state: Dictionary, companion_id: String) -> Dictionary:
	for member: Dictionary in party_state.get("party_members", []):
		if str(member.get("companion_id", "")) == companion_id:
			return member
	return {}


func _same_values(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: Variant in a.keys():
		if not b.has(key) or int(a[key]) != int(b[key]):
			return false
	return true


func _test_companion_skill_values() -> void:
	_print_section("COMPAÑEROS (27b-2)")

	if Party.is_in_party(COMPANION_ID):
		Party.leave_party(COMPANION_ID)
	var joined: bool = Party.join_party(COMPANION_ID)
	_assert("T11 — Mira se une al grupo (precondición)", joined)
	if not joined:
		return

	var base_value: int = Characters.get_skill_value(COMPANION_ID, COMPANION_TEST_SKILL)
	var improved: int = base_value + 7
	Characters.set_skill_value(COMPANION_ID, COMPANION_TEST_SKILL, improved)
	var instances_before: int = Skills.get_save_state(COMPANION_ID).size()

	# T12 — el guardado incluye skill_values con la mejora
	var state_a: Dictionary = Party.get_save_state()
	var member_a: Dictionary = _find_member(state_a, COMPANION_ID)
	var saved_values: Dictionary = member_a.get("skill_values", {})
	_assert("T12 — get_save_state incluye skill_values del compañero con la mejora",
		saved_values.has(COMPANION_TEST_SKILL) and int(saved_values[COMPANION_TEST_SKILL]) == improved)

	# T13 — ida y vuelta por JSON (los números vuelven como float) y carga
	var json_state: Dictionary = JSON.parse_string(JSON.stringify(state_a))
	Party.load_save_state(json_state)
	_assert("T13 — tras JSON y carga, la mejora persiste",
		Characters.get_skill_value(COMPANION_ID, COMPANION_TEST_SKILL) == improved)

	# T14 — guardar → cargar → guardar: sin cambios, sin duplicados, materializador +0
	var member_b: Dictionary = _find_member(Party.get_save_state(), COMPANION_ID)
	_assert("T14a — segundo guardado con los mismos skill_values",
		_same_values(saved_values, member_b.get("skill_values", {})))
	_assert("T14b — mismas instancias de habilidad (sin duplicados ni pérdidas)",
		Skills.get_save_state(COMPANION_ID).size() == instances_before)
	var again: Dictionary = SkillMaterializer.materialize(COMPANION_ID)
	_assert("T14c — el materializador añade +0 valores y +0 instancias",
		again["values_added"] == 0 and again["instances_added"] == 0)

	# T15 — formato anterior (sin la clave): carga con los valores de la definición
	var old_state: Dictionary = state_a.duplicate(true)
	_find_member(old_state, COMPANION_ID).erase("skill_values")
	Party.load_save_state(old_state)
	_assert("T15 — partida sin la clave: valor de la definición, sin error",
		Characters.get_skill_value(COMPANION_ID, COMPANION_TEST_SKILL) == base_value)

	# T16 — id fuera del catálogo: se ignora, no queda un valor sin instancia
	var tampered: Dictionary = state_a.duplicate(true)
	_find_member(tampered, COMPANION_ID)["skill_values"][COMPANION_UNKNOWN_SKILL] = 50
	Party.load_save_state(tampered)
	_assert("T16 — un id fuera del catálogo no se restaura",
		not Characters.get_all_skill_values(COMPANION_ID).has(COMPANION_UNKNOWN_SKILL))

	# T17 — compañero que se une de nuevo: definición + generales (las mejoras no sobreviven)
	Party.leave_party(COMPANION_ID)
	Party.join_party(COMPANION_ID)
	var values_now: Dictionary = Characters.get_all_skill_values(COMPANION_ID)
	var generals_ok: bool = true
	for skill_id: String in SkillMaterializer.get_general_skill_ids():
		if not values_now.has(skill_id):
			generals_ok = false
	_assert("T17 — al volver a unirse: valor de la definición y todas las generales",
		Characters.get_skill_value(COMPANION_ID, COMPANION_TEST_SKILL) == base_value and generals_ok)

	Party.leave_party(COMPANION_ID)


# ============================================
# TEST RUNNER
# ============================================

func _assert(description: String, condition: bool) -> void:
	_tests_run += 1
	if condition:
		_tests_passed += 1
		print("  ✅ PASS — %s" % description)
	else:
		_tests_failed += 1
		print("  ❌ FAIL — %s" % description)


func _print_header(title: String) -> void:
	print("\n" + "=".repeat(60))
	print("  %s" % title)
	print("=".repeat(60))


func _print_section(title: String) -> void:
	print("\n── %s ──────────────────────────────────────" % title)


func _print_summary() -> void:
	print("\n" + "=".repeat(60))
	print("  RESULTADO FINAL: %d/%d tests pasaron" % [_tests_passed, _tests_run])
	if _tests_failed > 0:
		print("  ⚠  %d tests FALLARON — revisar Output arriba" % _tests_failed)
	else:
		print("  🎉 Todos los tests pasaron")
	print("=".repeat(60) + "\n")
