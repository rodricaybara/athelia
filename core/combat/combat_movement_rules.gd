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
	return {"ai_movement_for": none, "presentation_hold_max_seconds": DEFAULT_HOLD_MAX_SECONDS}


## { ok = true, data = {ai_movement_for, presentation_hold_max_seconds} } o { ok = false, error }.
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
	if not source.get("ai_movement_for") is Array:
		return _fail("ai_movement_for debe ser una lista")
	var roles: Array[String] = []
	for entry: Variant in source["ai_movement_for"]:
		if not entry is String or not ROLES.has(entry):
			return _fail("rol no válido en ai_movement_for: %s" % str(entry))
		if roles.has(entry):
			return _fail("rol repetido en ai_movement_for: %s" % str(entry))
		roles.append(entry)
	var cap: Variant = source.get("presentation_hold_max_seconds")
	if not (cap is int or cap is float) or not is_finite(float(cap)) or float(cap) <= 0.0:
		return _fail("presentation_hold_max_seconds debe ser un número > 0")
	return {"ok": true, "data": {"ai_movement_for": roles, "presentation_hold_max_seconds": float(cap)}}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message}
