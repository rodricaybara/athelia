extends RefCounted
## Lector de las reglas de alcance de combate (M-1C): data/combat/range_rules.json.
##
## Puro: sin autoloads ni estado. Lo usan CombatSystem al arrancar y test_range_integrity.
## Sin class_name a propósito: se carga con preload().

const PATH: String = "res://data/combat/range_rules.json"
const SCHEMA_VERSION: int = 1
const ROLES: Array[String] = ["player", "companion", "enemy"]
const DEFAULT_UNARMED_RANGE: int = 1


## { ok, error, enforced_for, unarmed_range }. Con ok = false, enforced_for queda vacío
## (no se exige el alcance a nadie) y unarmed_range en su valor por defecto.
static func load_file(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("no existe")
	return parse(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func parse(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return _fail("no es un objeto JSON")
	var data: Dictionary = raw
	if not _is_integer(data.get("schema_version")) or int(data["schema_version"]) != SCHEMA_VERSION:
		return _fail("schema_version debe ser %d" % SCHEMA_VERSION)
	if not data.get("enforced_for") is Array:
		return _fail("enforced_for debe ser una lista")
	var roles: Array[String] = []
	for entry: Variant in data["enforced_for"]:
		if not entry is String or not ROLES.has(entry) or roles.has(entry):
			return _fail("rol no válido o repetido en enforced_for: %s" % str(entry))
		roles.append(entry)
	if not _is_integer(data.get("unarmed_range")) or int(data["unarmed_range"]) < 1:
		return _fail("unarmed_range debe ser un entero >= 1")
	return {"ok": true, "error": "", "enforced_for": roles, "unarmed_range": int(data["unarmed_range"])}


## JSON no distingue enteros de decimales: vale 1 o 1.0, no 1.5.
static func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and float(value) == floorf(float(value))


static func _fail(message: String) -> Dictionary:
	var none: Array[String] = []
	return {"ok": false, "error": message, "enforced_for": none, "unarmed_range": DEFAULT_UNARMED_RANGE}
