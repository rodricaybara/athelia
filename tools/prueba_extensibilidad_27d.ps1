<#
.SYNOPSIS
  Prueba de extensibilidad en vivo (Spike 27d): añade datos temporales (sin tocar código),
  comprueba que aparecen en la ventana de habilidades y devuelve el repo a su estado anterior.

.DESCRIPTION
  1. Crea «Tocar instrumento» (skill.general.play_instrument): .tres + claves en skills.csv +
     una línea en data/ui/skill_areas.json (área Manipulación), con base_success_rate = 0 (existe al 0 %, desbloqueada, pero sin progresión: solo mejora por libro o entrenador).
  2. Crea una habilidad sin área (skill.exploration.ext_test_orphan): .tres + claves, y NINGUNA
     línea en el JSON → debe salir en «Otras habilidades».
  3. Ejecuta una escena de prueba temporal (test/ext_test_27d) en modo headless.
  4. Restaura skills.csv y skill_areas.json byte a byte (copia previa en memoria, NO usa git
     checkout: no pisa cambios sin confirmar) y borra todo lo que creó.
  5. Imprime los ficheros que el repo tiene distintos antes/después (efectos del propio Godot).

  NO ejecutar la prueba de integridad del catálogo con estos datos: la general de prueba hace
  que haya 28 generales y la regla exige exactamente 27 (es lo esperado para la prueba).

.EXAMPLE
  # En la raíz del repo (donde está .git). Cierra el editor de Godot antes.
  .\prueba_extensibilidad_27d.ps1 -Godot "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
#>
param(
    [Parameter(Mandatory = $true)][string]$Godot,
    [string]$Repo = (Get-Location).Path
)

$ErrorActionPreference = "Stop"
Set-Location $Repo
if (-not (Test-Path ".git") -or -not (Test-Path "project.godot")) {
    throw "Ejecuta el script en la raíz del repo (donde están .git y project.godot)."
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
function Write-Text([string]$Path, [string]$Text) {
    $full = Join-Path $Repo $Path
    [System.IO.File]::WriteAllText($full, $Text, $utf8)
}

# --- Ficheros que se modifican (copia byte a byte) y que se crean ---
$csvPath  = Join-Path $Repo "localization/skills.csv"
$jsonPath = Join-Path $Repo "data/ui/skill_areas.json"
$csvOriginal  = [System.IO.File]::ReadAllBytes($csvPath)
$jsonOriginal = [System.IO.File]::ReadAllBytes($jsonPath)

$created = @(
    "data/skills/general/manipulation/play_instrument.tres",
    "data/skills/exploration/ext_test_orphan.tres",
    "test/ext_test_27d.gd",
    "test/ext_test_27d.gd.uid",
    "test/ext_test_27d.tscn"
)
foreach ($file in $created) {
    if ((Test-Path (Join-Path $Repo $file)) -and ($file -notlike "*.uid")) { throw "Ya existe ${file}: bórralo antes de ejecutar." }
}

$statusBefore = @(git status --porcelain)

# --- Datos temporales ---
$playInstrument = @'
[gd_resource type="Resource" script_class="SkillDefinition" format=3]

[ext_resource type="Script" uid="uid://jr1m7twgsql0" path="res://core/skills/skill_definition.gd" id="1_skill_def"]

[resource]
script = ExtResource("1_skill_def")
id = "skill.general.play_instrument"
name_key = "SKILL_GENERAL_PLAY_INSTRUMENT_NAME"
description_key = "SKILL_GENERAL_PLAY_INSTRUMENT_DESC"
costs = {
"stamina": 0.0
}
tags = Array[String](["general", "manipulation"])
base_success_rate = 0
attribute_weights = {
"dexterity": 0.6,
"charisma": 0.4
}
'@

$orphan = @'
[gd_resource type="Resource" script_class="SkillDefinition" format=3]

[ext_resource type="Script" uid="uid://jr1m7twgsql0" path="res://core/skills/skill_definition.gd" id="1_skill_def"]

[resource]
script = ExtResource("1_skill_def")
id = "skill.exploration.ext_test_orphan"
name_key = "SKILL_EXT_TEST_ORPHAN_NAME"
description_key = "SKILL_EXT_TEST_ORPHAN_DESC"
subcategory = "EXPLORATION"
costs = {
"stamina": 0
}
tags = Array[String](["exploration", "ext_test"])
base_success_rate = 10
attribute_weights = {
"dexterity": 1
}
'@

$runnerScript = @'
extends Node

## Escena TEMPORAL de la prueba de extensibilidad (27d). La crea y la borra el script de PowerShell.

const PLAYER: String = "player"
const INSTRUMENT: String = "skill.general.play_instrument"
const ORPHAN: String = "skill.exploration.ext_test_orphan"

var _failed: int = 0
var _vm: SkillTreeViewModel = null


func _check(condition: bool, text: String) -> void:
	if condition:
		print("  ✓ %s" % text)
	else:
		_failed += 1
		print("  ✗ %s" % text)
		push_error("[ExtTest27d] %s" % text)


func _ids(block_id: String) -> Array[String]:
	var ids: Array[String] = []
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.block_id == block_id:
			for cell: SkillTreeViewModel.GridCell in block.cells:
				ids.append(cell.skill_id)
	return ids


func _ready() -> void:
	print("\n=== Extensibilidad en vivo (27d) ===")
	await get_tree().process_frame
	var on_state := Callable(SceneOrchestrator, "_on_game_state_changed")
	if EventBus.game_state_changed.is_connected(on_state):
		EventBus.game_state_changed.disconnect(on_state)
	SessionReset.apply()

	Characters.register_entity(PLAYER, "player_new")
	var definition: Variant = Characters.get_character_definition(PLAYER)
	Skills.register_entity_skills(PLAYER, definition.skills)
	SkillMaterializer.load_areas(true)
	SkillMaterializer.materialize(PLAYER)

	var catalog: Array = Skills.list_skills()
	_check(catalog.has(INSTRUMENT) and catalog.has(ORPHAN), "El catálogo carga las dos habilidades nuevas desde sus .tres")

	_vm = SkillTreeViewModel.new()
	add_child(_vm)
	_vm.open(PLAYER)

	_check(INSTRUMENT in _ids("manipulation"), "«Tocar instrumento» aparece en Manipulación (solo con la línea del JSON)")
	var cell: SkillTreeViewModel.GridCell = _vm.grid_cell(INSTRUMENT)
	_check(cell != null and cell.value == 0 and not cell.locked, "Sale al 0 % y desbloqueada (existe, pero no se ha aprendido)")
	_vm.request_select_grid_skill(INSTRUMENT)
	var detail: SkillTreeViewModel.SkillDetail = _vm.selected_detail()
	_check(detail != null and not detail.can_train and not detail.attribute_ids.is_empty(),
		"Su detalle trae atributos %s y Entrenar queda desactivado (motivo: %s)" % [str(detail.attribute_ids) if detail != null else "?", detail.reason_key if detail != null else "?"])
	for i: int in 5:
		_vm.request_train_selected_skill()
	_check(Characters.get_skill_value(PLAYER, INSTRUMENT) == 0, "Pedir entrenar no la mejora: sigue al 0 % hasta tener libro o entrenador")

	Skills.ensure_skill_instance(PLAYER, ORPHAN)
	Characters.set_skill_value(PLAYER, ORPHAN, 10)
	EventBus.skill_unlocked.emit(PLAYER, ORPHAN)
	_check(ORPHAN in _ids("other"), "Una habilidad sin área aparece en «Otras habilidades»")
	var elsewhere: bool = false
	for block: SkillTreeViewModel.GridBlock in _vm.grid_blocks:
		if block.block_id != "other":
			for grid_cell in block.cells:
				if grid_cell.skill_id == ORPHAN:
					elsewhere = true
	_check(not elsewhere, "…y solo ahí")

	print("\n=== %s ===" % ("CORRECTO" if _failed == 0 else "%d FALLO(S)" % _failed))
	SessionReset.apply()
	get_tree().quit(1 if _failed > 0 else 0)
'@

$runnerScene = @'
[gd_scene format=3]

[ext_resource type="Script" path="res://test/ext_test_27d.gd" id="1_test"]

[node name="ExtTest27d" type="Node"]
script = ExtResource("1_test")
'@

$exitCode = 1
try {
    Write-Text "data/skills/general/manipulation/play_instrument.tres" $playInstrument
    Write-Text "data/skills/exploration/ext_test_orphan.tres" $orphan
    Write-Text "test/ext_test_27d.gd" $runnerScript
    Write-Text "test/ext_test_27d.tscn" $runnerScene

    # Claves de texto (al final de skills.csv, que ya termina en salto de línea).
    $csvText = $utf8.GetString($csvOriginal)
    if (-not $csvText.EndsWith("`n")) { $csvText += "`n" }
    $csvText += "SKILL_GENERAL_PLAY_INSTRUMENT_NAME,Play instrument,Tocar instrumento`n"
    $csvText += "SKILL_GENERAL_PLAY_INSTRUMENT_DESC,Play a musical instrument.,Tocar un instrumento musical.`n"
    $csvText += "SKILL_EXT_TEST_ORPHAN_NAME,Extensibility test,Prueba de extensibilidad`n"
    $csvText += "SKILL_EXT_TEST_ORPHAN_DESC,Temporary skill with no area.,Habilidad temporal sin área.`n"
    [System.IO.File]::WriteAllText($csvPath, $csvText, $utf8)

    # Una línea en el JSON de áreas (Manipulación), tras la última habilidad del área.
    $anchor = '{ "skill_id": "skill.general.sleight_of_hand" }'
    $jsonText = $utf8.GetString($jsonOriginal)
    if (([regex]::Matches($jsonText, [regex]::Escape($anchor))).Count -ne 1) {
        throw "No encuentro (o está repetida) la línea de sleight_of_hand en skill_areas.json."
    }
    $jsonText = $jsonText.Replace($anchor, $anchor + ",`n`t`t`t`t" + '{ "skill_id": "skill.general.play_instrument" }')
    [System.IO.File]::WriteAllText($jsonPath, $jsonText, $utf8)

    Write-Host "`n>>> Ejecutando la escena de prueba (headless)..." -ForegroundColor Cyan
    # Godot escribe los _check fallidos en stderr: con "Stop" PowerShell abortaria el script.
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    & $Godot --headless --path $Repo "res://test/ext_test_27d.tscn" 2>&1 | ForEach-Object { Write-Host "$_" }
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $previousPreference
}
finally {
    # Restaurar byte a byte y borrar lo creado, pase lo que pase.
    [System.IO.File]::WriteAllBytes($csvPath, $csvOriginal)
    [System.IO.File]::WriteAllBytes($jsonPath, $jsonOriginal)
    foreach ($file in $created) {
        $full = Join-Path $Repo $file
        if (Test-Path $full) { Remove-Item $full -Force }
    }
}

Write-Host "`n>>> Ficheros distintos respecto a antes de la prueba (efectos del propio Godot, si los hay):" -ForegroundColor Cyan
$statusAfter = @(git status --porcelain)
# Marca fija al principio para que Compare-Object no falle con listas vacías.
$diff = Compare-Object -ReferenceObject (@("# estado") + $statusBefore) -DifferenceObject (@("# estado") + $statusAfter)
if ($diff) { $diff | ForEach-Object { Write-Host ("  {0} {1}" -f $_.SideIndicator, $_.InputObject) } } else { Write-Host "  (ninguno: el repo quedó igual)" }
Write-Host "`nSalida de la prueba: $exitCode (0 = correcta)"
exit $exitCode
