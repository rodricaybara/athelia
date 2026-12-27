extends RefCounted
## Lector de las reglas de movimiento de IA (M-2A): data/combat/movement_rules.json.
##
## Puro: sin autoloads ni estado. Lo usan CombatSystem (ai_movement_for), GameLoopSystem
## (presentation_hold_max_seconds) y test_movement_rules.
## Sin class_name a propósito, como combat_range_rules.gd: se carga con preload().

const PATH: String = "res://data/combat/movement_rules.json"
const SCHEMA_VERSION: int = 1
## El protagonista se mueve por entrada del jugador: no es un rol de este interruptor.
const ROLES: Array[String] = ["companion", "enemy"]
const DEFAULT_HOLD_MAX_SECONDS: float = 3.0


## Valores que usa el juego si el fichero falta o no es válido.
static func defaults() -> Dictionary:
	var none: Array[String] = []
	var no_tie: Array[String] = []
	return {"ai_movement_for": none, "presentation_hold_max_seconds": DEFAULT_HOLD_MAX_SECONDS,
		"tie_reachable_for": no_tie}


## { ok = true, data = {ai_movement_for, presentation_hold_max_seconds, tie_reachable_for} }
## o { ok = false, error }. `tie_reachable_for` (M-2D.2) es opcional: ausente = [].
static func load_file(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("no existe")
	return parse(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func parse(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return _fail("no es un objeto JSON")
	var source: Dictionary = raw
	var version: Variant = source.get("schema_version")
	if not (version is int or version is float) or float(version) != float(SCHEMA_VERSION):
		return _fail("schema_version debe ser %d" % SCHEMA_VERSION)
	var movement: Dictionary = _parse_roles(source.get("ai_movement_for"), "ai_movement_for")
	if not movement.ok:
		return movement
	var tie: Dictionary = _parse_roles(source.get("tie_reachable_for", []), "tie_reachable_for")
	if not tie.ok:
		return tie
	var cap: Variant = source.get("presentation_hold_max_seconds")
	if not (cap is int or cap is float) or not is_finite(float(cap)) or float(cap) <= 0.0:
		return _fail("presentation_hold_max_seconds debe ser un número > 0")
	return {"ok": true, "data": {"ai_movement_for": movement.roles, "presentation_hold_max_seconds": float(cap),
		"tie_reachable_for": tie.roles}}


## {ok, roles} o {ok = false, error}.
static func _parse_roles(raw: Variant, key: String) -> Dictionary:
	if not raw is Array:
		return _fail("%s debe ser una lista" % key)
	var roles: Array[String] = []
	for entry: Variant in raw:
		if not entry is String or not ROLES.has(entry):
			return _fail("rol no válido en %s: %s" % [key, str(entry)])
		if roles.has(entry):
			return _fail("rol repetido en %s: %s" % [key, str(entry)])
		roles.append(entry)
	return {"ok": true, "roles": roles}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message}
