<#
.SYNOPSIS
  Spike 27d: comprueba y borra las claves de localización que solo usaba la lista antigua.

.DESCRIPTION
  Para cada clave (o familia de claves) de la lista, busca si algún .gd/.tscn/.tres/.json/.cfg del
  repo la sigue citando (literal o como prefijo de una clave dinámica). Solo borra de
  localization/translations.csv las que NO tienen ningún uso. Muestra qué borra y qué conserva.
  Con -DryRun no escribe nada.

  Las claves de skill_tree.csv ya vienen limpias en el parche (localization/skill_tree.csv).

.EXAMPLE
  .\limpiar_claves_27d.ps1 -DryRun
  .\limpiar_claves_27d.ps1
#>
param(
    [string]$Repo = (Get-Location).Path,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
Set-Location $Repo
$csv = Join-Path $Repo "localization/translations.csv"
$utf8 = New-Object System.Text.UTF8Encoding($false)

# Familias que solo usaba la lista (prefijo) — se comprueba cada clave individual de translations.csv.
$prefixes = @("SKILL_FILTER_", "SKILL_META_", "SKILL_TARGET_", "SKILL_RANGE_", "SKILL_EFFECT_", "SKILL_SUBCATEGORY_")

$sources = Get-ChildItem -Path $Repo -Recurse -File -Include *.gd, *.tscn, *.tres, *.json, *.cfg |
    Where-Object { $_.FullName -notmatch "\\(\.godot|\.git|addons)\\" }

$lines = [System.IO.File]::ReadAllText($csv, $utf8) -split "(?<=\n)"
$keep = New-Object System.Collections.Generic.List[string]
$removed = New-Object System.Collections.Generic.List[string]
$kept = New-Object System.Collections.Generic.List[string]

foreach ($line in $lines) {
    $key = ($line -split ",", 2)[0].Trim()
    $family = $prefixes | Where-Object { $key.StartsWith($_) } | Select-Object -First 1
    if (-not $family) { $keep.Add($line); continue }

    # ¿Alguien cita la clave entera o la familia (clave dinámica "PREFIJO_%s")?
    $literal = $sources | Select-String -SimpleMatch $key -List
    $dynamic = $sources | Select-String -SimpleMatch $family -List
    if ($literal -or $dynamic) {
        $keep.Add($line)
        $users = @($literal, $dynamic) | ForEach-Object { $_ } | Where-Object { $_ } |
            ForEach-Object { $_.Path.Replace($Repo, "") } | Sort-Object -Unique
        $kept.Add("$key  (usada en: $($users -join ', '))")
    } else {
        $removed.Add($key)
    }
}

Write-Host "`nSe borrarían / borran ($($removed.Count)):" -ForegroundColor Cyan
$removed | ForEach-Object { Write-Host "  - $_" }
Write-Host "`nSe conservan por seguir en uso ($($kept.Count)):" -ForegroundColor Cyan
$kept | ForEach-Object { Write-Host "  = $_" }

if (-not $DryRun) {
    [System.IO.File]::WriteAllText($csv, ($keep -join ""), $utf8)
    Write-Host "`nlocalization/translations.csv actualizado." -ForegroundColor Green
} else {
    Write-Host "`n(-DryRun: no se ha escrito nada)" -ForegroundColor Yellow
}
