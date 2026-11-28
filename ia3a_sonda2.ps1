# TEMPORAL IA-3 - Pone (sin argumentos) o quita (-Quitar) la sonda de ordenes. Ejecutar en la raiz del proyecto.
param([switch]$Quitar)
$ruta = Join-Path (Get-Location) 'scenes\combat\combat_production_scene.gd'
if (-not (Test-Path $ruta)) { Write-Host 'No encuentro la escena de combate: ejecuta esto en la raiz del proyecto.'; exit 1 }
$texto = [IO.File]::ReadAllText($ruta)
$marca = "`n`n# TEMPORAL IA-3"
$pos = $texto.IndexOf($marca.Replace("`n`n", ''))
if ($Quitar) {
    if ($pos -lt 0) { Write-Host 'La sonda no estaba puesta.'; exit 0 }
    [IO.File]::WriteAllText($ruta, $texto.Substring(0, $pos).TrimEnd() + "`n")
    Write-Host 'Sonda retirada.'
} else {
    if ($pos -ge 0) { Write-Host 'La sonda ya estaba puesta.'; exit 0 }
    $codigo = @'
# TEMPORAL IA-3 - Ctrl+1..6 cambia la orden de Mira (solo para validar la 3a).
func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.ctrl_pressed:
		return
	if key.keycode == KEY_9:
		print("[TEMPORAL IA-3] protagonista a 1 PV")
		Resources.set_resource("player", "health", 1.0)
		return
	var index: int = key.keycode - KEY_1
	if index < 0 or index >= CombatOrders.ORDER_IDS.size():
		return
	print("[TEMPORAL IA-3] pido la orden ", CombatOrders.ORDER_IDS[index])
	EventBus.mira_order_requested.emit("companion_mira", CombatOrders.ORDER_IDS[index])
'@
    [IO.File]::WriteAllText($ruta, $texto.TrimEnd() + "`n`n`n" + $codigo.Replace("`r`n", "`n") + "`n")
    Write-Host 'Sonda puesta: Ctrl+1..6 = free, protect, attack_weakest, attack_dangerous, defensive, conserve. Ctrl+9 = protagonista a 1 PV.'
}
