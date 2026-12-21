# M-2C.1b: ejecuta la matriz de medicion (E0..E3 y series de armas/kite) con el simulador de combates.
# SOLO PRUEBAS. No toca core/, data/ ni la IA. Todas las series son reanudables.
#
# Uso, desde la raiz del proyecto (el arbol debe estar limpio y comprometido; NO se usa --allow-dirty):
#   .\test\run_m2c1b.ps1 -Godot "C:\ruta\godot.windows.opt.tools.64.exe" -Fase Medir        # A.8: coste y espacio
#   .\test\run_m2c1b.ps1 -Godot "..." -Fase Series                                          # matriz E0..E3 (39 series)
#   .\test\run_m2c1b.ps1 -Godot "..." -Fase Armas                                           # 24 series de armas y kite
#   .\test\run_m2c1b.ps1 -Godot "..." -Fase Comparar                                        # cada etapa/politica frente a su E0
#   .\test\run_m2c1b.ps1 -Godot "..." -Fase Comprimir                                       # solo cuando YA se ha comparado
# Filtros: -Etapas E0,E1a  -Politicas none,hold  -Grupos all,chain,nopot  -N 300  -DryRun
# Salida: <user://>\logs\combat_sim\<etiqueta>\ (runs.jsonl, summary.json, report.*, sampling.jsonl, combat_*.jsonl)
#         <user://>\logs\combat_sim\_m2c1b\ (series.csv, bloqueantes.txt, logs de Godot, comparaciones)
param(
    [string]$Godot = $global:godot,
    [ValidateSet("Medir", "Series", "Armas", "Comparar", "Comprimir")]
    [string]$Fase = "Series",
    [string[]]$Etapas = @("E0", "E1a", "E1b", "E2", "E3"),
    [string[]]$Politicas = @("none", "advance", "hold"),
    [string[]]$Grupos = @("all", "chain", "nopot"),
    [int]$N = 300,
    [int]$SeedBase = 1000,
    [int]$SegundosMaximos = 14400,
    [string]$UserDir = "",
    [switch]$DryRun,
    [switch]$SeguirPeseBloqueante
)

$ErrorActionPreference = "Stop"
if (-not $Godot -or -not (Test-Path -LiteralPath $Godot)) {
    Write-Host "No encuentro el ejecutable de Godot. Pasa la ruta con -Godot." -ForegroundColor Red
    return
}
$proyecto = Split-Path -Parent $PSScriptRoot

# ---------------------------------------------------------------- carpeta user:// del proyecto
function Get-UserDir {
    if ($UserDir) { return $UserDir }
    $texto = Get-Content (Join-Path $proyecto "project.godot") -Raw -Encoding UTF8
    $nombre = ([regex]::Match($texto, 'config/name="([^"]*)"')).Groups[1].Value
    if ($texto -match 'config/use_custom_user_dir=true') {
        $custom = ([regex]::Match($texto, 'config/custom_user_dir_name="([^"]*)"')).Groups[1].Value
        if ($custom) { return (Join-Path $env:APPDATA $custom) }
    }
    return (Join-Path $env:APPDATA "Godot\app_userdata\$nombre")
}
$userDir = Get-UserDir
$simRoot = Join-Path $userDir "logs\combat_sim"
$resRoot = Join-Path $simRoot "_m2c1b"
$logRoot = Join-Path $resRoot "logs"
New-Item -ItemType Directory -Force -Path $simRoot, $resRoot, $logRoot | Out-Null
$csv = Join-Path $resRoot "series.csv"
$bloqueantesTxt = Join-Path $resRoot "bloqueantes.txt"

# ---------------------------------------------------------------- arbol limpio
function Get-TreeState {
    $commit = (& git -C $proyecto rev-parse --short HEAD 2>&1) | Out-String
    $estado = @(& git --no-optional-locks -C $proyecto status --porcelain 2>&1)
    $sucias = @($estado | Where-Object { $_ -and ($_ -notmatch 'Claude outputs/') })
    return @{ Commit = $commit.Trim(); Sucias = $sucias }
}
$arbol = Get-TreeState
if ($Fase -in @("Medir", "Series", "Armas") -and $arbol.Sucias.Count -gt 0) {
    Write-Host "El arbol NO esta limpio: el simulador se negaria a empezar. Compromete o descarta:" -ForegroundColor Red
    $arbol.Sucias | Select-Object -First 15 | ForEach-Object { Write-Host "   $_" }
    return
}
Write-Host "Commit: $($arbol.Commit) | proyecto: $proyecto | user://: $userDir" -ForegroundColor Cyan

# ---------------------------------------------------------------- definicion de la matriz
$etapaDef = @{
    "E0"  = @{ Mov = "";                 Rango = "";                           Pol = @("none");                    Muestreo = "off" }
    "E1a" = @{ Mov = "enemy";            Rango = "";                           Pol = @("none", "advance", "hold"); Muestreo = "on" }
    "E1b" = @{ Mov = "enemy,companion";  Rango = "";                           Pol = @("none", "advance", "hold"); Muestreo = "on" }
    "E2"  = @{ Mov = "enemy,companion";  Rango = "player";                     Pol = @("none", "advance", "hold"); Muestreo = "on" }
    "E3"  = @{ Mov = "enemy,companion";  Rango = "player,enemy,companion";     Pol = @("none", "advance", "hold"); Muestreo = "on" }
}
$grupoDef = @{ "all" = "all"; "chain" = "chain_forest_lair"; "nopot" = "chain_forest_lair_nopot" }
# Armas (spec 5.3): E3 con reglas completas; politicas hold, advance y kite; sin agrupar por alcance
$armaDef = @(
    @{ Alcance = 1; Heroe = "warrior";      Arma = "iron_sword" },
    @{ Alcance = 2; Heroe = "warrior";      Arma = "enchanted_spear" },
    @{ Alcance = 4; Heroe = "herder_throw"; Arma = "javelin" },
    @{ Alcance = 8; Heroe = "hunter";       Arma = "shortbow" }
)
$armaEscenarios = @("wolves_3", "forest_ambush")
$armaPoliticas = @("hold", "advance", "kite")

function New-Serie($etapa, $pol, $grupo, $n, $heroe = "", $arma = "", $escenario = "") {
    $d = $etapaDef[$etapa]
    if ($etapa -eq "W") { $d = $etapaDef["E3"] }
    $args2 = @()
    if ($escenario) { $args2 += "--scenario=$escenario" } else { $args2 += "--scenario=$($grupoDef[$grupo])" }
    $args2 += "--n=$n", "--seed-base=$SeedBase", "--movement-policy=$pol", "--sampling=$($d.Muestreo)"
    if ($d.Rango) { $args2 += "--enforce-range=$($d.Rango)" }
    if ($d.Mov)   { $args2 += "--ai-movement=$($d.Mov)" }
    if ($heroe)   { $args2 += "--hero=$heroe" }
    if ($arma)    { $args2 += "--weapon=$arma" }
    if ($etapa -eq "W") { $label = "m2c1b_W_${pol}_${heroe}_${arma}_${escenario}" }
    else { $label = "m2c1b_${etapa}_${pol}_${grupo}" }
    $args2 += "--label=$label"
    return @{ Label = $label; Etapa = $etapa; Pol = $pol; Grupo = $grupo; N = $n; Args = $args2; Escenario = $escenario; Heroe = $heroe; Arma = $arma }
}

function Get-MatrizSeries {
    $lista = @()
    foreach ($e in $Etapas) {
        foreach ($p in $etapaDef[$e].Pol) {
            if ($Politicas -notcontains $p) { continue }
            foreach ($g in $Grupos) { $lista += , (New-Serie $e $p $g $N) }
        }
    }
    return $lista
}

function Get-ArmaSeries {
    $lista = @()
    foreach ($a in $armaDef) {
        foreach ($p in $armaPoliticas) {
            foreach ($esc in $armaEscenarios) {
                $lista += , (New-Serie "W" $p "" $N $a.Heroe $a.Arma $esc)
            }
        }
    }
    return $lista
}

# ---------------------------------------------------------------- series completas y reanudables
function Read-Json($ruta) {
    if (-not (Test-Path -LiteralPath $ruta)) { return $null }
    try { return (Get-Content -LiteralPath $ruta -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

# Una serie cuenta si tiene summary.json con N por escenario, arbol limpio y sin --allow-dirty.
function Test-SerieCompleta($serie) {
    $dir = Join-Path $simRoot $serie.Label
    $s = Read-Json (Join-Path $dir "summary.json")
    if ($null -eq $s) { return $false }
    if ($null -eq $s.config -or $null -eq $s.config.git) { return $false }
    if ($s.config.git.clean -ne $true -or $s.config.allow_dirty -eq $true) { return $false }
    if ($null -eq $s.scenarios) { return $false }
    foreach ($p in $s.scenarios.PSObject.Properties) {
        if ([int]$p.Value.n -ne [int]$serie.N) { return $false }
    }
    return (@($s.scenarios.PSObject.Properties).Count -ge 1)
}

function Invoke-Godot($argumentos, $logFile, $stdout) {
    Remove-Item $logFile -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $Godot -ArgumentList $argumentos -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput $stdout -RedirectStandardError "$stdout.err"
    $termino = $p.WaitForExit($SegundosMaximos * 1000)
    if (-not $termino) { $p.Kill(); return -999 }
    return $p.ExitCode
}

function Invoke-Serie($serie) {
    $dir = Join-Path $simRoot $serie.Label
    if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }   # una serie a medias no se reaprovecha
    $logFile = Join-Path $logRoot "$($serie.Label).log"
    $stdout = Join-Path $logRoot "$($serie.Label).stdout.txt"
    $argumentos = "--headless --path `"$proyecto`" --log-file `"$logFile`" res://test/tools/combat_sim_runner.tscn -- " + ($serie.Args -join " ")
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $codigo = Invoke-Godot $argumentos $logFile $stdout
    $reloj.Stop()
    return @{ Codigo = $codigo; Segundos = [math]::Round($reloj.Elapsed.TotalSeconds, 1) }
}

# ---------------------------------------------------------------- comprobaciones de la fase D (bloqueantes)
$script:Baseline = @{}   # avisos del E0 de cada grupo: lo que ya salia antes no es nuevo

function Get-Avisos($logFile) {
    if (-not (Test-Path -LiteralPath $logFile)) { return @() }
    $lineas = @(Get-Content -LiteralPath $logFile -Encoding UTF8 -ErrorAction SilentlyContinue)
    return @($lineas | Where-Object { $_ -cmatch '^(WARNING|USER WARNING)' } | ForEach-Object { ($_ -replace '\d+', '#').Trim() } | Sort-Object -Unique)
}

function Get-Verificacion($serie, $ejec) {
    $dir = Join-Path $simRoot $serie.Label
    $logFile = Join-Path $logRoot "$($serie.Label).log"
    $bloq = New-Object System.Collections.Generic.List[string]
    $info = New-Object System.Collections.Generic.List[string]
    $r = [ordered]@{ Label = $serie.Label; Etapa = $serie.Etapa; Politica = $serie.Pol; Grupo = $serie.Grupo; N = $serie.N
        Victorias = 0; Derrotas = 0; Huidas = 0; Cortados = 0; Stuck = 0; Rechazos = 0; SinAtaque = 0; Violaciones = 0
        Eventos = 0; Segundos = $ejec.Segundos; Commit = $arbol.Commit; Estado = "ok"; Bloqueantes = ""; Informativo = "" }
    if ($ejec.Codigo -ne 0) { $bloq.Add("Godot termino con codigo $($ejec.Codigo)") }
    $errores = 0
    if (Test-Path -LiteralPath $logFile) {
        $errores = @(Get-Content -LiteralPath $logFile -Encoding UTF8 | Where-Object { $_ -cmatch 'SCRIPT ERROR|Parse Error' }).Count
    }
    if ($errores -gt 0) {
        $causa = @(Get-Content -LiteralPath $logFile -Encoding UTF8 | Where-Object { $_ -cmatch 'SCRIPT ERROR|Parse Error' } | ForEach-Object { ($_ -replace '\d+', '#').Trim() } | Sort-Object -Unique | Select-Object -First 2)
        $bloq.Add("$errores errores de script: " + ($causa -join " | "))
    }
    $avisos = Get-Avisos $logFile
    $claveBase = if ($serie.Etapa -eq "E0") { $serie.Grupo } else { $serie.Grupo }
    if ($serie.Etapa -eq "E0") { $script:Baseline[$claveBase] = $avisos }
    elseif ($script:Baseline.ContainsKey($claveBase)) {
        $nuevos = @($avisos | Where-Object { $script:Baseline[$claveBase] -notcontains $_ })
        if ($nuevos.Count -gt 0) { $bloq.Add("avisos nuevos: " + (($nuevos | Select-Object -First 3) -join " | ")) }
    }
    if (-not (Test-SerieCompleta $serie)) { $bloq.Add("summary.json ausente o incompleto, arbol sucio o --allow-dirty") }

    # runs.jsonl: un registro por combate/cadena
    $runsPath = Join-Path $dir "runs.jsonl"
    if (Test-Path -LiteralPath $runsPath) {
        foreach ($linea in [System.IO.File]::ReadLines($runsPath)) {
            if (-not $linea.Trim()) { continue }
            $run = $linea | ConvertFrom-Json
            if ($run.outcome -eq "victory" -and -not $run.cut) { $r.Victorias++ }
            elseif ($run.cut) { $r.Cortados++ }
            elseif ($run.outcome -eq "defeat") { $r.Derrotas++ }
            elseif ($run.outcome -eq "escaped") { $r.Huidas++ }
            if ($run.cut -and "$($run.cut_reason)" -like "player_stuck*") { $r.Stuck++ }
            if ($run.player -and $run.player.rejections) { $r.Rechazos += [int]$run.player.rejections }
            if ($run.sampling -and $run.sampling.violation_count) { $r.Violaciones += [int]$run.sampling.violation_count }
        }
    } else { $bloq.Add("sin runs.jsonl") }

    # Eventos totales SIN combat_start (una linea por fichero)
    $ficheros = @(Get-ChildItem -LiteralPath $dir -Filter "combat_*.jsonl" -ErrorAction SilentlyContinue)
    $lineasTotal = 0
    foreach ($f in $ficheros) { foreach ($l in [System.IO.File]::ReadLines($f.FullName)) { $lineasTotal++ } }
    $r.Eventos = $lineasTotal - $ficheros.Count

    # report.json: combates completos sin ningun ataque
    $rep = Read-Json (Join-Path $dir "report.json")
    if ($rep -and $rep.groups) {
        foreach ($g in $rep.groups.PSObject.Properties) {
            if ($g.Value.m2c -and $g.Value.m2c.no_attack_combats) { $r.SinAtaque += [int]$g.Value.m2c.no_attack_combats }
        }
    }

    # Q9: en E2/E3 'none' puede cortarse (control "protagonista ciego al tablero"): se informa aparte
    $ciego = ($serie.Pol -eq "none") -and ($serie.Etapa -in @("E2", "E3"))
    if ($r.Cortados -gt 0) {
        if ($ciego) { $info.Add("none en $($serie.Etapa): $($r.Cortados) cortados ($($r.Stuck) player_stuck) = resultado esperado, no bloqueante") }
        else { $bloq.Add("$($r.Cortados) combates cortados ($($r.Stuck) player_stuck)") }
    }
    if ($r.Violaciones -gt 0) { $bloq.Add("$($r.Violaciones) violaciones de invariantes (shared_cell/no_cell)") }
    if ($r.SinAtaque -gt 0) { $bloq.Add("$($r.SinAtaque) combates completos sin ningun ataque") }
    if ($bloq.Count -gt 0) { $r.Estado = "BLOQUEANTE" }
    $r.Bloqueantes = ($bloq -join " ; ")
    $r.Informativo = ($info -join " ; ")
    return $r
}

function Add-Fila($fila) {
    $objeto = [pscustomobject]$fila
    if (Test-Path -LiteralPath $csv) { $objeto | Export-Csv -Path $csv -Append -NoTypeInformation -Encoding UTF8 -Delimiter ";" }
    else { $objeto | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8 -Delimiter ";" }
    if ($fila.Estado -ne "ok") {
        $texto = "[{0}] {1}: {2} (commit {3})" -f (Get-Date -Format s), $fila.Label, $fila.Bloqueantes, $fila.Commit
        Add-Content -Path $bloqueantesTxt -Value $texto -Encoding UTF8
        Add-Content -Path $bloqueantesTxt -Value ("    reproduccion: godot --headless --path . res://test/tools/combat_sim_runner.tscn -- " + ($script:ArgsDe[$fila.Label] -replace '--n=\d+', '--n=1')) -Encoding UTF8
    }
}
$script:ArgsDe = @{}

# ---------------------------------------------------------------- ejecucion de una lista de series
function Invoke-Lista($lista, $nombre) {
    $total = $lista.Count
    $i = 0
    $bloqueadas = @{}
    $inicio = Get-Date
    foreach ($serie in $lista) {
        $i++
        $script:ArgsDe[$serie.Label] = ($serie.Args -join " ")
        $tag = "[{0}/{1}] {2}" -f $i, $total, $serie.Label
        if ($bloqueadas.ContainsKey($serie.Etapa) -and -not $SeguirPeseBloqueante) {
            Write-Host "$tag  OMITIDA (etapa $($serie.Etapa) con bloqueante; usa -SeguirPeseBloqueante)" -ForegroundColor Yellow
            continue
        }
        if (Test-SerieCompleta $serie) { Write-Host "$tag  ya completa, se salta" -ForegroundColor DarkGray; continue }
        if ($DryRun) { Write-Host "$tag  (DryRun) godot ... -- $($serie.Args -join ' ')"; continue }
        Write-Host "$tag  ejecutando..." -NoNewline
        $ejec = Invoke-Serie $serie
        $fila = Get-Verificacion $serie $ejec
        if ($fila.Estado -ne "ok" -and $fila.Bloqueantes -match 'termino con codigo|summary.json') {
            # fallo de ejecucion o serie incompleta: no cuenta; se repite UNA vez (un error de script es determinista: no se repite)
            Write-Host " fallo, se repite una vez" -NoNewline -ForegroundColor Yellow
            $ejec = Invoke-Serie $serie
            $fila = Get-Verificacion $serie $ejec
        }
        $color = if ($fila.Estado -eq "ok") { "Green" } else { "Red" }
        Write-Host (" {0} s | victorias {1}/{2} combates o cadenas | cortados {3} | eventos {4}" -f $fila.Segundos, $fila.Victorias, ($fila.Victorias + $fila.Derrotas + $fila.Huidas + $fila.Cortados), $fila.Cortados, $fila.Eventos) -ForegroundColor $color
        if ($fila.Informativo) { Write-Host "      $($fila.Informativo)" -ForegroundColor DarkYellow }
        if ($fila.Estado -ne "ok") {
            Write-Host "      BLOQUEANTE: $($fila.Bloqueantes)" -ForegroundColor Red
            $bloqueadas[$serie.Etapa] = $true
        }
        Add-Fila $fila
    }
    Write-Host ("{0}: {1:N1} min" -f $nombre, ((Get-Date) - $inicio).TotalMinutes) -ForegroundColor Cyan
}

# ---------------------------------------------------------------- A.8: coste y espacio de una serie N=50
function Get-TamanoMB($dir) {
    if (-not (Test-Path -LiteralPath $dir)) { return 0 }
    return [math]::Round(((Get-ChildItem -LiteralPath $dir -Recurse -File | Measure-Object Length -Sum).Sum) / 1MB, 2)
}

function Invoke-Medir {
    $pruebas = @(
        @{ Nombre = "all_off";   Grupo = "all";   Muestreo = "off" }, @{ Nombre = "all_on";   Grupo = "all";   Muestreo = "on" },
        @{ Nombre = "chain_off"; Grupo = "chain"; Muestreo = "off" }, @{ Nombre = "chain_on"; Grupo = "chain"; Muestreo = "on" }
    )
    $medidas = @{}
    foreach ($m in $pruebas) {
        $label = "m2c1b_medida_$($m.Nombre)"
        $serie = New-Serie "E3" "advance" $m.Grupo 50
        $serie.Label = $label
        $serie.Args = @($serie.Args | Where-Object { $_ -notlike "--label=*" -and $_ -notlike "--sampling=*" }) + "--label=$label", "--sampling=$($m.Muestreo)"
        if ($DryRun) { Write-Host "(DryRun) $label"; continue }
        Write-Host "Midiendo $label (N=50)..." -NoNewline
        $ejec = Invoke-Serie $serie
        $mb = Get-TamanoMB (Join-Path $simRoot $label)
        $medidas[$m.Nombre] = @{ Seg = $ejec.Segundos; MB = $mb }
        Write-Host (" {0} s, {1} MB (codigo {2})" -f $ejec.Segundos, $mb, $ejec.Codigo)
    }
    if ($DryRun -or $medidas.Count -lt 4) { return }
    # Extrapolacion lineal en N. Matriz: E0 (1 pol, sampling off) + 4 etapas x 3 pol (sampling on), por 3 grupos.
    $f = $N / 50.0
    $matrizSeg = ($medidas["all_off"].Seg + $medidas["chain_off"].Seg * 2) * $f
    $matrizSeg += 4 * 3 * ($medidas["all_on"].Seg + $medidas["chain_on"].Seg * 2) * $f
    $matrizMB = ($medidas["all_off"].MB + $medidas["chain_off"].MB * 2) * $f
    $matrizMB += 4 * 3 * ($medidas["all_on"].MB + $medidas["chain_on"].MB * 2) * $f
    # Armas: 24 series de un escenario suelto N=300; se aproxima con 1/5 del grupo 'all' (5 escenarios)
    $armasSeg = 24 * ($medidas["all_on"].Seg / 5.0) * $f
    $armasMB = 24 * ($medidas["all_on"].MB / 5.0) * $f
    Write-Host ""
    Write-Host ("Matriz (39 series, N={0}): ~{1:N1} h y ~{2:N0} MB" -f $N, ($matrizSeg / 3600), $matrizMB) -ForegroundColor Cyan
    Write-Host ("Series de armas (24, N={0}): ~{1:N1} h y ~{2:N0} MB (aproximado)" -f $N, ($armasSeg / 3600), $armasMB) -ForegroundColor Cyan
    Write-Host "Si el total no cabe en una sesion, reparte con -Etapas (p. ej. E0,E1a / E1b / E2 / E3) y -Fase Armas: cada serie es reanudable."
    Write-Host "Las carpetas m2c1b_medida_* se pueden borrar al terminar."
}

# ---------------------------------------------------------------- comparaciones emparejadas con E0
function Invoke-Comparar {
    $pendientes = @()
    foreach ($e in $Etapas) {
        if ($e -eq "E0") { continue }
        foreach ($p in $etapaDef[$e].Pol) {
            if ($Politicas -notcontains $p) { continue }
            foreach ($g in $Grupos) { $pendientes += , @("m2c1b_E0_none_$g", "m2c1b_${e}_${p}_${g}") }
        }
    }
    # Armas: kite y advance frente a hold con el mismo heroe y escenario
    foreach ($a in $armaDef) {
        foreach ($esc in $armaEscenarios) {
            foreach ($p in @("advance", "kite")) {
                $pendientes += , @("m2c1b_W_hold_$($a.Heroe)_$($a.Arma)_$esc", "m2c1b_W_${p}_$($a.Heroe)_$($a.Arma)_$esc")
            }
        }
    }
    $i = 0
    foreach ($par in $pendientes) {
        $i++
        $a = $par[0]; $b = $par[1]
        $salida = Join-Path $resRoot "comparaciones\${a}__vs__${b}"
        if (-not (Test-Path -LiteralPath (Join-Path $simRoot $a)) -or -not (Test-Path -LiteralPath (Join-Path $simRoot $b))) { continue }
        if (Test-Path -LiteralPath (Join-Path $salida "compare.json")) { continue }
        if ($DryRun) { Write-Host "(DryRun) comparar A=$a B=$b"; continue }
        $log = Join-Path $logRoot "cmp_$i.log"
        $argumentos = "--headless --path `"$proyecto`" --log-file `"$log`" --script res://test/tools/combat_compare_cli.gd -- --a=$a --b=$b --out=`"$salida`""
        $codigo = Invoke-Godot $argumentos $log (Join-Path $logRoot "cmp_$i.stdout.txt")
        $color = if ($codigo -eq 0) { "Green" } else { "Red" }
        Write-Host ("[{0}/{1}] {2} frente a {3}: codigo {4}" -f $i, $pendientes.Count, $b, $a, $codigo) -ForegroundColor $color
    }
    Write-Host "Comparaciones en $resRoot\comparaciones\<A>__vs__<B>\compare.md y compare.json"
}

# ---------------------------------------------------------------- compresion (SOLO despues de comparar)
function Invoke-Comprimir {
    $series = @(Get-ChildItem -LiteralPath $simRoot -Directory | Where-Object { $_.Name -like "m2c1b_*" -and $_.Name -notlike "m2c1b_medida_*" })
    foreach ($d in $series) {
        $zip = Join-Path $d.FullName "combat_logs.zip"
        $logs = @(Get-ChildItem -LiteralPath $d.FullName -Filter "combat_*.jsonl")
        if ($logs.Count -eq 0 -or -not (Test-Path (Join-Path $d.FullName "summary.json"))) { continue }
        if ($DryRun) { Write-Host "(DryRun) comprimir $($d.Name): $($logs.Count) ficheros"; continue }
        Compress-Archive -Path (Join-Path $d.FullName "combat_*.jsonl") -DestinationPath $zip -Force
        $tamZip = (Get-Item $zip).Length
        if ($tamZip -gt 0) {
            $logs | Remove-Item -Force
            Write-Host ("{0}: {1} ficheros -> combat_logs.zip ({2:N1} MB)" -f $d.Name, $logs.Count, ($tamZip / 1MB))
        }
    }
    Write-Host "Para volver a comparar una serie comprimida, descomprime su combat_logs.zip en su carpeta." -ForegroundColor Yellow
}

switch ($Fase) {
    "Medir"     { Invoke-Medir }
    "Series"    { Invoke-Lista (Get-MatrizSeries) "Matriz E0..E3" }
    "Armas"     { Invoke-Lista (Get-ArmaSeries) "Series de armas y kite" }
    "Comparar"  { Invoke-Comparar }
    "Comprimir" { Invoke-Comprimir }
}
if (Test-Path -LiteralPath $csv) { Write-Host "Tabla de series: $csv" }
if (Test-Path -LiteralPath $bloqueantesTxt) { Write-Host "BLOQUEANTES registrados en: $bloqueantesTxt" -ForegroundColor Red }
