extends SceneTree

## CombatExtractCli — Extracción de M-2C.2a sobre series YA ejecutadas. SOLO PRUEBAS. No juega combates.
##
##   godot --headless --path . --script res://test/tools/combat_extract_cli.gd -- [opciones]
##     --root=<carpeta combat_sim>   por defecto user://logs/combat_sim (solo lectura)
##     --out=<carpeta>               por defecto <root>/_m2c2a
##     --series=<a,b,...>            por defecto, las 24 series de interés
##     --phase=extract|report|all    extract escribe una caché por serie; report escribe las tablas
##     --force                       ignora la caché
##
## Lee combat_logs.zip (sin descomprimir a disco) o, si no está, los combat_*.jsonl sueltos.
## Reanudable: una serie ya extraída con la misma firma (runs.jsonl + logs) no se vuelve a leer.

const Extract = preload("res://test/tools/combat_extract.gd")
const Tables = preload("res://test/tools/combat_extract_tables.gd")
const CACHE_VERSION: int = 4
const CONFIGS: Array[String] = ["E0_none", "E1a_advance", "E1b_advance", "E1b_hold", "E2_advance",
	"E3_advance", "E3_hold", "E3_none"]
const GROUPS: Array[String] = ["all", "chain", "nopot"]


static func default_series() -> Array[String]:
	var out: Array[String] = []
	for config in CONFIGS:
		for group in GROUPS:
			out.append("m2c1b_%s_%s" % [config, group])
	return out


func _initialize() -> void:
	var root: String = "user://logs/combat_sim"
	var out_dir: String = ""
	var labels: Array[String] = default_series()
	var phase: String = "all"
	var force: bool = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--root="):
			root = argument.substr(7).replace("\\", "/").trim_suffix("/")
		elif argument.begins_with("--out="):
			out_dir = argument.substr(6).replace("\\", "/").trim_suffix("/")
		elif argument.begins_with("--series="):
			labels.assign(argument.substr(9).split(",", false))
		elif argument.begins_with("--phase="):
			phase = argument.substr(8)
		elif argument == "--force":
			force = true
		else:
			print("Argumento desconocido: %s" % argument)
			quit(2)
			return
	if out_dir.is_empty():
		out_dir = "%s/_m2c2a" % root
	DirAccess.make_dir_recursive_absolute("%s/cache" % out_dir)

	var missing: Array[String] = []
	if phase == "extract" or phase == "all":
		for label in labels:
			if not extract_series("%s/%s" % [root, label], "%s/cache/%s.json" % [out_dir, label], force):
				missing.append(label)
	if phase == "report" or phase == "all":
		var series: Dictionary = {}
		for label in labels:
			var cached: Variant = _read_json("%s/cache/%s.json" % [out_dir, label])
			if cached is Dictionary:
				series[label] = cached
			elif not missing.has(label):
				missing.append(label)
		var result: Dictionary = Tables.build(series, root)
		_write("%s/tablas.md" % out_dir, result["markdown"])
		_write("%s/metricas.json" % out_dir, JSON.stringify(result["data"], "\t"))
		print("Tablas en %s/tablas.md y metricas.json (%d series)" % [out_dir, series.size()])
	if not missing.is_empty():
		print("FALTAN series: %s" % ", ".join(missing))
		quit(3)
		return
	quit(0)


## Lee una serie y escribe su caché. false si no se puede leer.
static func extract_series(dir_path: String, cache_path: String, force: bool) -> bool:
	var runs_text: String = FileAccess.get_file_as_string("%s/runs.jsonl" % dir_path)
	var summary: Variant = _read_json("%s/summary.json" % dir_path)
	if runs_text.is_empty() or not (summary is Dictionary):
		print("Sin runs.jsonl o summary.json: %s" % dir_path)
		return false
	var zip_path: String = "%s/combat_logs.zip" % dir_path
	var zip: ZIPReader = null
	var source_size: int = 0
	if FileAccess.file_exists(zip_path):
		zip = ZIPReader.new()
		if zip.open(zip_path) != OK:
			print("Zip ilegible: %s" % zip_path)
			return false
		var handle: FileAccess = FileAccess.open(zip_path, FileAccess.READ)
		source_size = handle.get_length()
		handle.close()

	var runs: Array = []
	var files: Array[String] = []
	for line in runs_text.split("\n", false):
		var parsed: Variant = JSON.parse_string(line)
		if typeof(parsed) == TYPE_DICTIONARY:
			runs.append(parsed)
			for file_name in parsed.get("log_files", []):
				files.append(String(file_name))
	var signature: String = "%d|%s|%d|%d" % [CACHE_VERSION, runs_text.md5_text(), source_size, files.size()]
	if not force:
		var old: Variant = _read_json(cache_path)
		if old is Dictionary and String(old.get("signature", "")) == signature:
			print("Ya extraída: %s" % dir_path.get_file())
			return true

	var samples: Dictionary = {}
	var sampling: FileAccess = FileAccess.open("%s/sampling.jsonl" % dir_path, FileAccess.READ)
	while sampling != null and not sampling.eof_reached():
		var line: String = sampling.get_line()
		if line.is_empty():
			continue
		var parsed: Variant = JSON.parse_string(line)
		if typeof(parsed) == TYPE_DICTIONARY:
			for file_name in parsed.get("log_files", []):
				samples[String(file_name)] = parsed.get("sample", {})

	var config: Dictionary = (summary as Dictionary).get("config", {})
	var records: Dictionary = {}
	var started: int = Time.get_ticks_msec()
	for file_name in files:
		var text: String = ""
		if zip != null:
			text = zip.read_file(file_name).get_string_from_utf8()
		else:
			text = FileAccess.get_file_as_string("%s/%s" % [dir_path, file_name])
		if text.is_empty():
			print("Log ausente: %s/%s" % [dir_path.get_file(), file_name])
			return false
		records[file_name] = Extract.extract(text.split("\n"), samples.get(file_name, {}), config)
	if zip != null:
		zip.close()
	_write(cache_path, JSON.stringify({"signature": signature, "config": config, "runs": runs, "records": records}))
	print("Extraída %s: %d combates en %d s" % [dir_path.get_file(), records.size(), (Time.get_ticks_msec() - started) / 1000])
	return true


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("No se puede escribir %s" % path)
		return
	file.store_string(text)
	file.close()
