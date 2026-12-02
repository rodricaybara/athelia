# Ejecuta todas las pruebas de IA (test\ia*_test.tscn) en modo headless y muestra una linea por prueba.
# Uso, desde la raiz del proyecto:
#   .\test\run_ia_tests.ps1 -Godot "C:\ruta\godot.windows.opt.tools.64.exe"
#   .\test\run_ia_tests.ps1 -Godot "..." -Solo ia5a
# Si $godot ya esta definido en la consola, basta con:  .\test\run_ia_tests.ps1
param(
    [string]$Godot = $global:godot,
    [string]$Solo = "ia*",
    [int]$SegundosMaximos = 180
)

if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    Write-Host "No encuentro el ejecutable de Godot. Pasa la ruta con -Godot." -ForegroundColor Red
    return
}

$proyecto = Split-Path -Parent $PSScriptRoot
$log = Join-Path $env:TEMP "athelia_test.log"
$salida = Join-Path $env:TEMP "athelia_stdout.txt"        # la consola de Godot va aqui, no a la pantalla
$salidaError = Join-Path $env:TEMP "athelia_stderr.txt"
$pruebas = @(Get-ChildItem (Join-Path $PSScriptRoot "${Solo}_test.tscn") | Sort-Object Name)
if ($pruebas.Count -eq 0) {
    Write-Host "No hay pruebas que coincidan con '$Solo'." -ForegroundColor Red
    return
}

foreach ($t in $pruebas) {
    Remove-Item $log -ErrorAction SilentlyContinue
    $argumentos = "--headless --path `"$proyecto`" --log-file `"$log`" res://test/$($t.Name)"
    $p = Start-Process -FilePath $Godot -ArgumentList $argumentos -PassThru -WindowStyle Hidden -RedirectStandardOutput $salida -RedirectStandardError $salidaError
    $terminada = $p.WaitForExit($SegundosMaximos * 1000)
    if (-not $terminada) { $p.Kill() }

    $lineas = @(Get-Content $log -Encoding UTF8 -ErrorAction SilentlyContinue)
    $resumen = $lineas | Where-Object { $_ -match '^=+ IA-.*OK.*fallos' } | Select-Object -Last 1
    if (-not $resumen) { $resumen = "SIN RESUMEN" }
    if (-not $terminada) { $resumen = "NO TERMINA en $SegundosMaximos s" }
    $errores = @($lineas | Where-Object { $_ -cmatch 'SCRIPT ERROR|Parse Error' }).Count

    $bien = ($resumen -match ' 0 fallos') -and ($errores -eq 0)
    $color = if ($bien) { "Green" } else { "Red" }
    $linea = "{0,-6} {1}   (errores de script: {2})" -f $t.BaseName.Replace('_test', ''), $resumen, $errores
    Write-Host $linea -ForegroundColor $color
    $lineas | Where-Object { $_ -cmatch '\[FAIL\]|^\s+FAIL\s' } | ForEach-Object { Write-Host "       $_" }
}
