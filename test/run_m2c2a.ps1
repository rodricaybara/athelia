# M-2C.2a: extrae las metricas de las series YA ejecutadas. SOLO PRUEBAS. No juega combates ni escribe en
# las series: solo en <combat_sim>\_m2c2a\ (cache\, tablas.md, metricas.json). Reanudable.
#
# Uso, desde la raiz del proyecto:
#   .\test\run_m2c2a.ps1 -Godot "C:\ruta\godot.windows.opt.tools.64.exe"
#   .\test\run_m2c2a.ps1 -Godot "..." -Fase report      # solo regenera las tablas desde la cache
#   .\test\run_m2c2a.ps1 -Godot "..." -Forzar           # ignora la cache
# Lee combat_logs.zip sin descomprimirlo (o los combat_*.jsonl sueltos). Tarda varios minutos.
param(
    [string]$Godot = $global:godot,
    [ValidateSet("all", "extract", "report")]
    [string]$Fase = "all",
    [string]$Raiz = "",
    [switch]$Forzar
)

if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    Write-Host "No encuentro el ejecutable de Godot. Pasa la ruta con -Godot." -ForegroundColor Red
    return
}

$proyecto = Split-Path -Parent $PSScriptRoot
$argumentos = @("--headless", "--path", $proyecto, "--script", "res://test/tools/combat_extract_cli.gd", "--", "--phase=$Fase")
if ($Raiz) { $argumentos += "--root=$Raiz" }
if ($Forzar) { $argumentos += "--force" }
& $Godot @argumentos | Where-Object { $_ -match '^(Extra|Ya extra|Tablas|FALTAN|Sin |Zip |Log ausente|Argumento)' }
