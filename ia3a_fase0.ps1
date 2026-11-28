# Athelia - Fase 0 de IA-3a. Solo LEE el proyecto; escribe en %TEMP% y deja un zip en el Escritorio.
# Ejecutar desde la carpeta que contiene project.godot.
$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path
if (-not (Test-Path -LiteralPath (Join-Path $root 'project.godot'))) {
    throw 'Ejecuta el script desde la carpeta que contiene project.godot'
}

# Fuera del proyecto: una copia de un .gd con class_name dentro duplicaria la clase global.
$outDir = Join-Path $env:TEMP 'athelia_fase0_ia3a'
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
New-Item -ItemType Directory -Path $outDir | Out-Null
$zip = Join-Path ([Environment]::GetFolderPath('Desktop')) 'ia3a_fase0.zip'
$report = Join-Path $outDir 'busquedas.txt'

$all = Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.FullName.Substring($root.Length) -notmatch '^\\(\.godot|\.git|addons)\\' }

# --- Ficheros ---
$names = @(
    'companion_ai.gd', 'enemy_ai.gd', 'ai_action_requester.gd',
    'combat_ai.gd', 'combat_ai_state.gd', 'combat_ai_context.gd', 'combat_snapshot.gd',
    'behavior_profile.gd', 'behavior_profile_registry.gd', 'target_picker.gd',
    'ai_scales.gd', 'ai_scales.json', 'combat_tags.gd', 'combat_system.gd',
    'combat_telemetry.gd', 'combat_telemetry_recorder.gd', 'combat_telemetry_header.gd',
    'combat_production_scene.gd', 'event_bus.gd', 'game_loop_system.gd',
    'party_manager.gd', 'party_event_handler.gd', 'character_definition.gd',
    'companion_mira.tres', 'companion_base.tres'
)
$selected = @()
$missing = @()
foreach ($n in $names) {
    $hits = @($all | Where-Object { $_.Name -eq $n })
    if ($hits.Count -eq 0) { $missing += $n } else { $selected += $hits }
}
$selected += @($all | Where-Object { $_.FullName -like '*\data\ai\profiles\*.tres' })
$selected += @($all | Where-Object { $_.FullName -like '*\test\*' -and $_.Name -match '^ia\w+_test\.(gd|tscn)$' })
$selected += @($all | Where-Object { $_.FullName -like '*\data\skills\*' -and $_.Extension -eq '.tres' } |
    Where-Object { Select-String -LiteralPath $_.FullName -Pattern 'skill\.attack\.light|skill\.combat\.dodge|skill\.companion\.' -Quiet })

foreach ($f in ($selected | Sort-Object FullName -Unique)) {
    $rel = $f.FullName.Substring($root.Length + 1)
    $dest = Join-Path $outDir $rel
    New-Item -ItemType Directory -Path (Split-Path $dest -Parent) -Force | Out-Null
    Copy-Item -LiteralPath $f.FullName -Destination $dest
}

# --- Busquedas ---
function Add-Search($title, $files, $pattern) {
    $lines = @('', "===== $title :: $pattern =====")
    $found = @($files | Select-String -CaseSensitive -Pattern $pattern -Encoding UTF8)
    if ($found.Count -eq 0) { $lines += '(sin coincidencias)' }
    foreach ($m in $found) {
        $lines += ('{0}:{1}: {2}' -f $m.Path.Substring($root.Length + 1), $m.LineNumber, $m.Line.Trim())
    }
    Add-Content -LiteralPath $report -Value $lines -Encoding UTF8
}

$gd = @($all | Where-Object { $_.Extension -eq '.gd' })
$tres = @($all | Where-Object { $_.Extension -eq '.tres' })
$data = @($all | Where-Object { $_.Extension -in '.tres', '.tscn', '.json', '.csv' })

Add-Search '1 estrategias' $gd 'CompanionStrategy|AGGRESSIVE|DEFENSIVE|AREA_FOCUS|BERSERKER'
Add-Search '2 ordenes' $gd 'active_order|order_bonus|legacy_selector|mira_order'
Add-Search '3 fase' $gd 'func get_current_phase|PLAYER_ACTION_SELECT|func is_player_turn|current_phase'
Add-Search '4 strategy' $gd 'default_order|strategy|get_strategy|set_strategy'
Add-Search '5 perfiles' $tres 'behavior_profile_id|threat_hint|obedience'
Add-Search '6 evaluador' $gd 'func decide|func evaluate|func format_decision|previous_preferred_id'
Add-Search '7 llamadas al evaluador' $gd 'CombatAI\.(decide|evaluate|pick|format_decision)'
Add-Search '8 pruebas afectadas' $gd 'AI_VERSION|0\.3\.0|soldier|legacy_selector|companion_base'
Add-Search '9 strategy en datos' $data 'strategy|Strategy|STRATEGY'
Add-Search '10 uso de CompanionAI' @($gd + $data) 'companion_ai|CompanionAI'

$extra = @('', '===== ficheros no encontrados =====', ($missing -join ', '))
if (Get-Command git -ErrorAction SilentlyContinue) {
    $extra += @('', '===== git =====')
    $extra += @(git log -1 --oneline)
    $extra += @(git status --short)
}
Add-Content -LiteralPath $report -Value $extra -Encoding UTF8

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $outDir '*') -DestinationPath $zip
Write-Host ('Zip creado: ' + $zip)
Write-Host ('Ficheros copiados: ' + @($selected | Sort-Object FullName -Unique).Count)
Write-Host ('No encontrados: ' + $(if ($missing.Count) { $missing -join ', ' } else { 'ninguno' }))
