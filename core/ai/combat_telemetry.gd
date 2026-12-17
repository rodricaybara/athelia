class_name CombatTelemetry
extends RefCounted

## CombatTelemetry — Registro incremental de un combate en disco (IA-1b).
##
## Un fichero `.jsonl` por combate en `user://logs/combat/`: una línea JSON por evento, con
## `flush()` tras cada una para que un fallo del juego no pierda lo ya escrito. Solo OBSERVA:
## no cambia el combate ni toma decisiones. En 1b escribe `combat_start`, `combat_end` y `error`.
##
## Reglas (spec IA-1b §4.1):
##   - Nunca consume el RNG global ni el RNG de IA (el id del combate sale de un RNG propio).
##   - Sin `await`: begin(), end() y la rotación son síncronos.
##   - Nunca lanza: un fallo de escritura desactiva el logger con un aviso y el combate sigue.
##   - `event_seq` lo incrementa solo el logger, desde 0 y sin huecos.
##   - Los hashes son SHA-256 sobre serialización canónica (claves ordenadas, precisión
##     completa, números normalizados a float); nunca `hash()`.
##
## Lo crea CombatProductionScene (uno por combate) y lo cierra antes del queue_free().
## Las utilidades estáticas (sanitize, canonical_json, sha256_hex, git, rotación) las usan
## también CombatTelemetryHeader y la prueba `ia1b_test`.

## 2 desde M-2A: `config.rules` en la cabecera y campo `moves` en `action_result`.
## 3 desde M-2B: evento `move` propio (IA y protagonista) en lugar de `moves`, y
## `version.movement_policy` (política del jugador simulado) en la cabecera.
const SCHEMA_VERSION: int = 3
const AI_VERSION: String = "0.6.0"
const MAX_FILES: int = 50
const DEFAULT_LOG_DIR: String = "user://logs/combat"
const FILE_PREFIX: String = "combat_"
const FILE_EXTENSION: String = "jsonl"

## Rutas del repositorio que cuentan para `git_dirty` y `git_ai_path_commit`.
const GIT_PATHS: Array[String] = ["core/ai", "core/combat", "data/ai", "data/characters", "data/skills"]

## Un entero por encima de 2^53 no sobrevive a float ni a muchos lectores de JSON: sale como texto.
const MAX_SAFE_INT: int = 9007199254740992
const MAX_DEPTH: int = 32
## SHA-256 de la cadena vacía: HashingContext.update() da error con un buffer vacío.
const EMPTY_SHA256: String = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

## Activo por defecto en compilaciones de depuración; las pruebas lo fuerzan y lo restauran.
static var enabled: bool = OS.is_debug_build()

## Puntos de inyección para las pruebas (valores de producción por defecto).
static var log_dir: String = DEFAULT_LOG_DIR
static var git_command: String = "git"

static var _git_cache: Dictionary = {}
static var _id_rng: RandomNumberGenerator = null

var _file: FileAccess = null
var _path: String = ""
var _combat_id: String = ""
var _seq: int = 0
var _start_msec: int = 0
var _round: int = 0
var _active: bool = false
var _ended: bool = false


# ============================================================ ciclo de vida

## Crea el fichero y escribe `combat_start` con `header` (se aplana en el evento).
## false si la telemetría está desactivada o algo falla; nunca lanza.
func begin(header: Dictionary) -> bool:
	if not enabled or _active or _ended:
		return false
	_combat_id = _make_combat_id()
	var dir_error: int = DirAccess.make_dir_recursive_absolute(log_dir)
	if dir_error != OK:
		_disable("no se pudo crear la carpeta %s (error %d)" % [log_dir, dir_error])
		return false
	_path = log_dir.path_join(_make_file_name(_combat_id))
	# WRITE_READ y no WRITE: no pasa por un fichero .tmp que se renombra al cerrar
	# (con WRITE, dentro del editor el fichero no existe hasta close()).
	_file = FileAccess.open(_path, FileAccess.WRITE_READ)
	if _file == null:
		_disable("no se pudo abrir %s (error %d)" % [_path, FileAccess.get_open_error()])
		return false
	_active = true
	_start_msec = Time.get_ticks_msec()
	_round = 0
	var payload: Dictionary = header.duplicate(true)
	payload["combat_id"] = _combat_id
	return _write_event("combat_start", payload)


## Escribe `combat_end` una sola vez, cierra el fichero y aplica la rotación. Idempotente.
func end(result: Dictionary = {}) -> void:
	if _ended:
		return
	_ended = true
	if _active:
		_write_event("combat_end", result)
	_close()
	var keep: int = CombatRunOverrides.max_files   # IA-5a: 0 = la normal, negativo = sin rotación
	if keep >= 0:
		rotate_logs(log_dir, keep if keep > 0 else MAX_FILES)


## Evento `error`. Sin efecto si el logger no está activo.
func log_error(code: String, details: Dictionary = {}) -> void:
	_write_event("error", {"code": code, "details": details})


## IA-1c — Evento genérico (`decision`, `action_result`, ...). Mismo tratamiento que log_error():
## el envoltorio (`event`, `event_seq`, `elapsed_ms`, `round`) lo pone el logger y se sanea al
## serializar. false si el logger no está activo o la escritura falla; nunca lanza.
func log_event(event_name: String, payload: Dictionary = {}) -> bool:
	return _write_event(event_name, payload)


## Ronda en curso para el envoltorio de los eventos siguientes (0 antes de la primera).
func set_round(round_number: int) -> void:
	_round = maxi(0, round_number)


func is_active() -> bool:
	return _active


func current_path() -> String:
	return _path


func combat_id() -> String:
	return _combat_id


# ================================================================ escritura

func _write_event(event_name: String, payload: Dictionary) -> bool:
	if not _active or _file == null:
		return false
	var record: Dictionary = payload.duplicate(true)
	# El envoltorio se escribe después: ningún payload puede pisarlo.
	record["event"] = event_name
	record["event_seq"] = _seq
	record["elapsed_ms"] = Time.get_ticks_msec() - _start_msec
	record["round"] = _round
	var line: String = log_json(record)
	var stored: bool = _file.store_line(line)
	if not stored or _file.get_error() != OK:
		_disable("fallo de escritura en %s" % _path)
		return false
	_file.flush()
	_seq += 1
	return true


func _disable(reason: String) -> void:
	push_warning("[CombatTelemetry] %s: telemetría desactivada para este combate" % reason)
	_close()


func _close() -> void:
	if _file != null:
		_file.close()
		_file = null
	_active = false


# ================================================================ nombres

static func _make_combat_id() -> String:
	if _id_rng == null:
		_id_rng = RandomNumberGenerator.new()
		_id_rng.randomize()
	return "%d-%04x" % [int(Time.get_unix_time_from_system() * 1000.0), _id_rng.randi() & 0xFFFF]


## `combat_<AAAAMMDD_HHMMSS>_<combat_id>.jsonl`. La fecha se formatea a mano: el string de
## Godot lleva ':' y 'T', no válidos en un nombre de fichero de Windows.
static func _make_file_name(combat_id_text: String) -> String:
	var d: Dictionary = Time.get_datetime_dict_from_system()
	return "%s%04d%02d%02d_%02d%02d%02d_%s.%s" % [
		FILE_PREFIX, d["year"], d["month"], d["day"], d["hour"], d["minute"], d["second"],
		combat_id_text, FILE_EXTENSION
	]


# ================================================================ rotación

## Deja como máximo `max_files` ficheros de combate en `dir_path`, borrando los más antiguos
## (el nombre empieza por la fecha, así que ordenar por nombre es ordenar por antigüedad).
## Devuelve cuántos borró.
static func rotate_logs(dir_path: String = "", max_files: int = MAX_FILES) -> int:
	var target: String = dir_path if not dir_path.is_empty() else log_dir
	var dir: DirAccess = DirAccess.open(target)
	if dir == null:
		return 0
	var names: Array[String] = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(FILE_PREFIX) and entry.get_extension() == FILE_EXTENSION:
			names.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	names.sort()
	var removed: int = 0
	var excess: int = names.size() - maxi(1, max_files)
	for i in range(maxi(0, excess)):
		if dir.remove(names[i]) == OK:
			removed += 1
	return removed


## Abre la carpeta de logs en el explorador del sistema. false si no se pudo.
static func open_logs_folder() -> bool:
	DirAccess.make_dir_recursive_absolute(log_dir)
	return OS.shell_open(ProjectSettings.globalize_path(log_dir)) == OK


# ===================================================== serialización y hashes

## Datos simples y deterministas listos para JSON: StringName → String, NaN/INF → null,
## claves a String, enteros de más de 53 bits → texto, objetos → null (un Resource con ruta,
## su ruta). Con `ints_to_float` los enteros pasan a float (hashes: `1` y `1.0` dan lo mismo).
static func sanitize(value: Variant, ints_to_float: bool = false, depth: int = 0) -> Variant:
	if depth > MAX_DEPTH:
		return null
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return value
		TYPE_INT:
			if value > MAX_SAFE_INT or value < -MAX_SAFE_INT:
				return str(value)
			return float(value) if ints_to_float else value
		TYPE_FLOAT:
			if is_nan(value) or is_inf(value):
				return null
			return value
		TYPE_STRING_NAME:
			return String(value)
		TYPE_DICTIONARY:
			var cleaned: Dictionary = {}
			for key in value:
				cleaned[str(key)] = sanitize(value[key], ints_to_float, depth + 1)
			return cleaned
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			var items: Array = []
			for element in value:
				items.append(sanitize(element, ints_to_float, depth + 1))
			return items
		TYPE_OBJECT:
			if value is Resource and not (value as Resource).resource_path.is_empty():
				return (value as Resource).resource_path
			return null
		_:
			return str(value)


## Una línea de log: claves ordenadas, precisión completa, enteros intactos.
static func log_json(value: Variant) -> String:
	return JSON.stringify(sanitize(value, false), "", true, true)


## Serialización canónica para hashes: claves ordenadas, precisión completa y todo número float.
static func canonical_json(value: Variant) -> String:
	return JSON.stringify(sanitize(value, true), "", true, true)


## SHA-256 en hexadecimal (64 caracteres) de un texto UTF-8.
static func sha256_hex(text: String) -> String:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	if bytes.is_empty():
		return EMPTY_SHA256
	var ctx: HashingContext = HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	ctx.update(bytes)
	return ctx.finish().hex_encode()


## SHA-256 de la serialización canónica de un valor.
static func hash_value(value: Variant) -> String:
	return sha256_hex(canonical_json(value))


# ====================================================================== git

## Información de git, consultada una vez por proceso y cacheada (cada comando cuesta
## ≈100–150 ms). Claves: `available`, `git_commit`, `git_dirty`, `git_ai_path_commit`
## (null si no hay git), `error` (motivo si no hay) y `query_ms` (coste de la consulta).
## Cambiar `git_command` invalida la caché.
static func get_git_info() -> Dictionary:
	if _git_cache.is_empty() or _git_cache.get("command", "") != git_command:
		_git_cache = _query_git()
	return _git_cache.duplicate(true)


static func reset_git_cache() -> void:
	_git_cache = {}


static func _query_git() -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var info: Dictionary = {
		"command": git_command,
		"available": false,
		"git_commit": null,
		"git_dirty": null,
		"git_ai_path_commit": null,
		"error": "",
		"query_ms": 0.0,
	}
	if not OS.has_feature("editor"):
		info["error"] = "compilación exportada: no hay carpeta de proyecto en disco"
		return info
	var root: String = ProjectSettings.globalize_path("res://").rstrip("/\\")

	var head: Dictionary = _run_git(["-C", root, "rev-parse", "--short", "HEAD"])
	var head_text: String = String(head["text"])
	if head["code"] != 0 or not _is_hex(head_text):
		info["error"] = "git rev-parse falló (código %d): %s" % [head["code"], head_text.left(120)]
		info["query_ms"] = (Time.get_ticks_usec() - started) / 1000.0
		return info

	var status_args: Array[String] = ["--no-optional-locks", "-C", root, "status", "--porcelain", "--"]
	var log_args: Array[String] = ["-C", root, "log", "-1", "--format=%h", "--"]
	for path in GIT_PATHS:
		status_args.append(path)
		log_args.append(path)
	var status: Dictionary = _run_git(status_args)
	var last_commit: Dictionary = _run_git(log_args)

	info["available"] = true
	info["git_commit"] = head_text
	if status["code"] == 0:
		var dirty: bool = false
		for line in String(status["text"]).split("\n", false):
			if not line.strip_edges().is_empty() and not line.begins_with("warning:"):
				dirty = true
				break
		info["git_dirty"] = dirty
	var last_text: String = String(last_commit["text"])
	if last_commit["code"] == 0 and _is_hex(last_text):
		info["git_ai_path_commit"] = last_text
	info["query_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	return info


static func _run_git(args: Array) -> Dictionary:
	var output: Array = []
	var code: int = OS.execute(git_command, PackedStringArray(args), output, true)
	return {"code": code, "text": "".join(PackedStringArray(output)).strip_edges()}


static func _is_hex(text: String) -> bool:
	if text.length() < 4 or text.length() > 40:
		return false
	for i in text.length():
		if "0123456789abcdef".find(text[i]) < 0:
			return false
	return true
