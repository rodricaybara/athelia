extends SceneTree

## Comparación emparejada de dos series desde consola (M-2C.1b). SOLO PRUEBAS. No necesita autoloads.
##   & $godot --headless --path (Get-Location) --script res://test/tools/combat_compare_cli.gd -- --a=<A> --b=<B> [--threshold=7] [--out=<carpeta>]
## <A> y <B>: etiqueta de serie (user://logs/combat_sim/<etiqueta>) o ruta de carpeta. A es la referencia
## (p. ej. E0). Escribe compare.md y compare.json en --out (por defecto user://logs/combat_sim/_compare/<A>__vs__<B>).

const Compare = preload("res://test/tools/combat_compare.gd")


func _init() -> void:
	var arg_a: String = ""
	var arg_b: String = ""
	var out_dir: String = ""
	var threshold: float = Compare.PRACTICAL_POINTS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--a="):
			arg_a = argument.substr(4)
		elif argument.begins_with("--b="):
			arg_b = argument.substr(4)
		elif argument.begins_with("--out="):
			out_dir = argument.substr(6)
		elif argument.begins_with("--threshold="):
			threshold = float(argument.substr(12))
	if arg_a.is_empty() or arg_b.is_empty():
		print("Uso: --script res://test/tools/combat_compare_cli.gd -- --a=<A> --b=<B> [--threshold=7] [--out=<carpeta>]")
		quit(2)
		return
	var dir_a: String = Compare.resolve_dir(arg_a)
	var dir_b: String = Compare.resolve_dir(arg_b)
	var series_a: Dictionary = Compare.load_series(dir_a)
	var series_b: Dictionary = Compare.load_series(dir_b)
	if (series_a["runs"] as Dictionary).is_empty() or (series_b["runs"] as Dictionary).is_empty():
		print("Serie sin runs.jsonl legible: A=%d registros, B=%d registros" % [(series_a["runs"] as Dictionary).size(), (series_b["runs"] as Dictionary).size()])
		quit(3)
		return
	var result: Dictionary = Compare.compare(series_a, series_b, threshold)
	var text: String = Compare.render_markdown(result, "Comparación emparejada — B = %s frente a A = %s" % [dir_b.get_file(), dir_a.get_file()])
	print(text)
	if out_dir.is_empty():
		out_dir = "%s/_compare/%s__vs__%s" % [Compare.OUTPUT_ROOT, dir_a.get_file(), dir_b.get_file()]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var md: FileAccess = FileAccess.open("%s/compare.md" % out_dir, FileAccess.WRITE)
	if md != null:
		md.store_string(text)
		md.close()
	var js: FileAccess = FileAccess.open("%s/compare.json" % out_dir, FileAccess.WRITE)
	if js != null:
		js.store_string(JSON.stringify(result, "\t"))
		js.close()
	quit(0)
