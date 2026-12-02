extends SceneTree

## Informe de métricas desde consola (IA-5a). SOLO PRUEBAS. No necesita autoloads.
##   & $godot --headless --path (Get-Location) --script res://test/tools/combat_report_cli.gd -- --dir=<carpeta> [--include-dirty]
## <carpeta> puede ser una ruta del sistema o user://logs/combat_sim/<label>. Escribe report.md y
## report.json en la misma carpeta y muestra el informe por pantalla.

const Report = preload("res://test/tools/combat_report.gd")


func _init() -> void:
	var dir_path: String = ""
	var include_dirty: bool = false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--dir="):
			dir_path = argument.substr(6)
		elif argument == "--include-dirty":
			include_dirty = true
	if dir_path.is_empty():
		print("Uso: --script res://test/tools/combat_report_cli.gd -- --dir=<carpeta> [--include-dirty]")
		quit(2)
		return
	var report: Dictionary = Report.build_report(dir_path, include_dirty)
	var text: String = Report.render_markdown(report, "Informe de combates — %s" % dir_path.get_file())
	print(text)
	var md: FileAccess = FileAccess.open("%s/report.md" % dir_path, FileAccess.WRITE)
	if md != null:
		md.store_string(text)
		md.close()
	var js: FileAccess = FileAccess.open("%s/report.json" % dir_path, FileAccess.WRITE)
	if js != null:
		js.store_string(JSON.stringify(report, "\t"))
		js.close()
	quit(0)
