class_name CombatIcons
extends RefCounted

## CombatIcons — Qué icono corresponde a cada habilidad, objeto y estado (Spike 25c)
##
## La asignación vive en data/ui/combat_icons.json: cambiar un icono no toca código.

const DATA_PATH: String = "res://data/ui/combat_icons.json"

static var _data: Dictionary = {}


static func for_skill(skill_id: String) -> Texture2D:
	var skills: Dictionary = _get_data().get("skills", {})
	return _load(String(skills.get(skill_id, _get_data().get("default_skill", ""))))


static func default_item() -> Texture2D:
	return _load(String(_get_data().get("default_item", "")))


## {icon: Texture2D, tone: String, name_key: String} de un estado; genérico si no está en datos.
static func for_status(status_id: String) -> Dictionary:
	var statuses: Dictionary = _get_data().get("statuses", {})
	var entry: Dictionary = statuses.get(status_id, _get_data().get("default_status", {}))
	return {
		"id": status_id,
		"icon": _load(String(entry.get("icon", ""))),
		"tone": String(entry.get("tone", "warn")),
		"name_key": String(entry.get("name_key", "COMBAT_STATUS_OTHER")),
	}


static func _get_data() -> Dictionary:
	if not _data.is_empty():
		return _data
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		_data = parsed
	else:
		push_error("[CombatIcons] No se puede leer %s" % DATA_PATH)
	return _data


static func _load(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
