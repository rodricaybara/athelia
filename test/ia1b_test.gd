extends Node
## Test IA-1b: CombatTelemetry (envoltura, robustez, hashes, git, rotación, cabecera, contratos, nombre).
## Ejecutar: abrir test/ia1b_test.tscn y pulsar F6. Resultado en Output; sale con código 1 si hay fallos.

const TMP_DIR: String = "user://logs/ia1b_test_tmp"
const TMP_FILE: String = "user://ia1b_test_file.txt"

var _passed: int = 0
var _failed: int = 0

# Estado estático a restaurar
var _saved_enabled: bool
var _saved_log_dir: String
var _saved_git: String


func _ready() -> void:
	_saved_enabled = CombatTelemetry.enabled
	_saved_log_dir = CombatTelemetry.log_dir
	_saved_git = CombatTelemetry.git_command

	print("=== IA-1b TEST ===")
	_test_a_envelope()
	_test_b_robustness()
	_test_c_hashes()
	_test_d_git()
	_test_e_rotation()
	_test_f_header()
	_test_g_contracts()
	_test_h_filename()

	_restore()
	_clean_dir(TMP_DIR)
	print("=== IA-1b: %d OK, %d FALLOS ===" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------- helpers

func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  ", label)
	else:
		_failed += 1
		print("  FAIL  ", label)


func _restore() -> void:
	CombatTelemetry.enabled = _saved_enabled
	CombatTelemetry.log_dir = _saved_log_dir
	CombatTelemetry.git_command = _saved_git
	CombatTelemetry.reset_git_cache()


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


func _read_events(path: String) -> Array:
	var out: Array = []
	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return out
	while not fa.eof_reached():
		var line: String = fa.get_line()
		if line.strip_edges() == "":
			continue
		var parsed: Variant = JSON.parse_string(line)
		out.append(parsed)
	return out


func _count_files(dir_path: String) -> int:
	var d: DirAccess = DirAccess.open(ProjectSettings.globalize_path(dir_path))
	if d == null:
		return 0
	return d.get_files().size()


# ---------------------------------------------------------------- A

func _test_a_envelope() -> void:
	print("-- A: envoltura")
	_fresh_tmp()
	var t := CombatTelemetry.new()
	var ok: bool = t.begin({"marker": "a"})
	_check(ok, "begin() abre el fichero")
	t.set_round(3)
	t.log_error("test_error", {"detail": 1})
	t.end({"outcome": "victory"})
	var path: String = t.current_path()
	var ev: Array = _read_events(path)
	_check(ev.size() == 3, "3 líneas (start, error, end)")
	var json_ok: bool = true
	var seq_ok: bool = true
	var ms_ok: bool = true
	for i in ev.size():
		if typeof(ev[i]) != TYPE_DICTIONARY:
			json_ok = false
			continue
		if int(ev[i].get("event_seq", -1)) != i:
			seq_ok = false
		if not ev[i].has("elapsed_ms"):
			ms_ok = false
	_check(json_ok, "cada línea es JSON válido")
	_check(seq_ok, "event_seq consecutivo desde 0")
	_check(ms_ok, "todas las líneas tienen elapsed_ms")
	if ev.size() == 3 and typeof(ev[1]) == TYPE_DICTIONARY:
		_check(ev[0].get("event") == "combat_start", "primer evento combat_start")
		_check(ev[1].get("event") == "error" and int(ev[1].get("round", -1)) == 3, "error con ronda 3")
		_check(ev[2].get("event") == "combat_end", "último evento combat_end")


# ---------------------------------------------------------------- B

func _test_b_robustness() -> void:
	print("-- B: robustez")
	_fresh_tmp()
	var t := CombatTelemetry.new()
	t.begin({"nan": NAN, "inf": INF, "ninf": -INF, "name": &"sn"})
	t.end({})
	var ev: Array = _read_events(t.current_path())
	if ev.size() > 0 and typeof(ev[0]) == TYPE_DICTIONARY:
		_check(ev[0].get("nan", "x") == null, "NaN → null")
		_check(ev[0].get("inf", "x") == null, "INF → null")
		_check(ev[0].get("ninf", "x") == null, "-INF → null")
		_check(ev[0].get("name") == "sn", "StringName → String")
	else:
		_check(false, "combat_start legible")
	_check(not CombatTelemetry.log_json({"a": INF}).contains("1e99999"), "log_json sin 1e99999")

	# end() idempotente
	_fresh_tmp()
	var t2 := CombatTelemetry.new()
	t2.begin({})
	t2.end({})
	t2.end({})
	var ev2: Array = _read_events(t2.current_path())
	var ends: int = 0
	for e in ev2:
		if typeof(e) == TYPE_DICTIONARY and e.get("event") == "combat_end":
			ends += 1
	_check(ends == 1, "end() idempotente (un solo combat_end)")

	# log_dir inválido: un fichero hace de «carpeta» padre
	var fa: FileAccess = FileAccess.open(TMP_FILE, FileAccess.WRITE)
	if fa != null:
		fa.store_string("x")
		fa.close()
	CombatTelemetry.log_dir = TMP_FILE + "/sub"
	var t3 := CombatTelemetry.new()
	var ok3: bool = t3.begin({})
	_check(not ok3 and not t3.is_active(), "log_dir inválido: begin() false y sin activar")
	t3.log_error("x", {})
	t3.end({})
	_check(true, "log_dir inválido: log_error/end no lanzan")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_FILE))

	# enabled = false
	_fresh_tmp()
	CombatTelemetry.enabled = false
	var t4 := CombatTelemetry.new()
	var ok4: bool = t4.begin({})
	t4.end({})
	_check(not ok4 and _count_files(TMP_DIR) == 0, "enabled=false: no crea fichero")

	# RNG global no consumido
	_fresh_tmp()
	seed(123)
	var expected: int = randi()
	seed(123)
	var t5 := CombatTelemetry.new()
	t5.begin({"x": 1})
	t5.log_error("r", {})
	CombatTelemetry.hash_value({"a": 1})
	t5.end({})
	var got: int = randi()
	_check(expected == got, "RNG global intacto")
	randomize()


# ---------------------------------------------------------------- C

func _test_c_hashes() -> void:
	print("-- C: hashes")
	var h1: String = CombatTelemetry.hash_value({"a": 1, "b": {"x": 1, "y": 2}})
	var h2: String = CombatTelemetry.hash_value({"b": {"y": 2, "x": 1}, "a": 1})
	var rx := RegEx.new()
	rx.compile("^[0-9a-f]{64}$")
	_check(rx.search(h1) != null, "hash de 64 hex")
	_check(h1 == h2, "independiente del orden de claves")
	_check(CombatTelemetry.hash_value({"a": 1}) != CombatTelemetry.hash_value({"a": 2}), "cambiar un valor cambia el hash")
	_check(CombatTelemetry.hash_value({"a": 1}) == CombatTelemetry.hash_value({"a": 1.0}), "1 y 1.0 dan el mismo hash")
	var s: float = 0.1 + 0.2
	_check(CombatTelemetry.hash_value({"a": s}) != CombatTelemetry.hash_value({"a": 0.3}), "0.1+0.2 ≠ 0.3 (full_precision)")
	_check(rx.search(CombatTelemetry.sha256_hex("")) != null, "sha256 de texto vacío sin error")
	_check(CombatTelemetry.sha256_hex("") == CombatTelemetry.EMPTY_SHA256, "sha256 vacío = constante")


# ---------------------------------------------------------------- D

func _test_d_git() -> void:
	print("-- D: git (saldrá un ERROR del motor por el comando inexistente: es esperado)")
	CombatTelemetry.git_command = "git_inexistente_ia1b"
	CombatTelemetry.reset_git_cache()
	var info: Dictionary = CombatTelemetry.get_git_info()
	_check(info.get("available", true) == false, "git inexistente: available=false")
	_check(info.get("git_commit", "x") == null, "git inexistente: git_commit null")
	CombatTelemetry.git_command = _saved_git
	CombatTelemetry.reset_git_cache()


# ---------------------------------------------------------------- E

func _test_e_rotation() -> void:
	print("-- E: rotación")
	_fresh_tmp()
	for i in 55:
		var name: String = "combat_20260101_%06d_%d-0000.jsonl" % [i, i]
		var fa: FileAccess = FileAccess.open(TMP_DIR + "/" + name, FileAccess.WRITE)
		if fa != null:
			fa.store_string("{}\n")
			fa.close()
	_check(_count_files(TMP_DIR) == 55, "55 ficheros creados")
	CombatTelemetry.rotate_logs(TMP_DIR, 50)
	_check(_count_files(TMP_DIR) == 50, "tras rotar quedan 50")
	var abs_dir: String = ProjectSettings.globalize_path(TMP_DIR)
	_check(not FileAccess.file_exists(abs_dir + "/combat_20260101_000000_0-0000.jsonl"), "el más antiguo se borra")
	_check(FileAccess.file_exists(abs_dir + "/combat_20260101_000054_54-0000.jsonl"), "el más reciente se conserva")


# ---------------------------------------------------------------- F

func _test_f_header() -> void:
	print("-- F: cabecera")
	var sides: Dictionary = {"ally": ["player", "companion_mira"], "enemy": ["e1", "e2"]}
	var flat: Array[String] = CombatTelemetryHeader.flatten_ids(sides)
	_check(flat.size() == 4 and flat.has("e2") and flat.has("player"), "flatten_ids junta ambos bandos")
	var live: Dictionary = CombatTelemetryHeader.collect_sides()
	_check(live.has("ally") and live.has("enemy"), "collect_sides devuelve ally/enemy fuera de combate")
	var cfg: Dictionary = CombatTelemetryHeader.build_config()
	_check(cfg.has("ai_scales") and cfg.has("profiles"), "build_config tiene ai_scales y profiles")
	_check(CombatTelemetry.hash_value(cfg) == CombatTelemetry.hash_value(CombatTelemetryHeader.build_config()), "config_hash estable entre dos llamadas")
	# Texto de semillas de 64 bits: sanitize no debe perder precisión
	var big: int = 4676947356266879883
	var s: Variant = CombatTelemetry.sanitize({"seed": str(big)})
	_check(s["seed"] == "4676947356266879883", "semilla como texto intacta")


# ---------------------------------------------------------------- G

func _scan_private_access(path: String) -> Array[String]:
	var hits: Array[String] = []
	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		hits.append("(no se pudo abrir %s)" % path)
		return hits
	var rx := RegEx.new()
	rx.compile("\\b(?!self\\b)[A-Za-z0-9]+\\._[a-z]")
	var n: int = 0
	while not fa.eof_reached():
		n += 1
		var line: String = fa.get_line()
		var code: String = line.split("#")[0]
		if rx.search(code) != null:
			hits.append("%s:%d  %s" % [path.get_file(), n, line.strip_edges()])
	return hits


func _test_g_contracts() -> void:
	print("-- G: contratos")
	var all_hits: Array[String] = []
	for p in ["res://core/ai/combat_telemetry.gd", "res://core/ai/combat_telemetry_header.gd"]:
		all_hits.append_array(_scan_private_access(p))
	for h in all_hits:
		print("      ", h)
	_check(all_hits.is_empty(), "sin acceso a miembros privados ajenos en los ficheros nuevos")
	var fa: FileAccess = FileAccess.open("res://ui/options/options_panel.gd", FileAccess.READ)
	var text: String = fa.get_as_text() if fa != null else "CombatTelemetry"
	_check(not text.contains("CombatTelemetry"), "options_panel.gd no referencia CombatTelemetry")
	_check(not text.contains("Color("), "options_panel.gd sin Color(...) suelto")


# ---------------------------------------------------------------- H

func _test_h_filename() -> void:
	print("-- H: nombre de fichero")
	_fresh_tmp()
	var t := CombatTelemetry.new()
	t.begin({})
	var name: String = t.current_path().get_file()
	t.end({})
	var rx := RegEx.new()
	rx.compile("^combat_\\d{8}_\\d{6}_\\d+-[0-9a-f]{4}\\.jsonl$")
	_check(rx.search(name) != null, "formato combat_AAAAMMDD_HHMMSS_<id>.jsonl (%s)" % name)
	var bad := RegEx.new()
	bad.compile("[<>:\"/\\\\|?*]")
	_check(bad.search(name) == null, "sin caracteres inválidos en Windows")
