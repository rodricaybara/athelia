# Athelia — M-2R: parche de protección de continuaciones (opción B)

Fichero único: `core/game_loop_system.gd`. Doce bloques «buscar → sustituir»; cada ancla aparece **una sola vez** en la versión de M-2R que me pasaste (48 645 bytes). El fichero nuevo `test/iam2r_continuations_test.gd` (+ `.tscn`) va **antes**, no declara `class_name`, pero conviene tenerlo ya para ver T1 fallar sin el parche.

Las sangrías son tabuladores. Si algún ancla no se encuentra exactamente una vez, para y avísame: significaría que el fichero ha cambiado desde que lo leí.

Orden: 1 → 12 (no importa para que funcione, es el orden del fichero).

---

## 1. Campos nuevos (junto a `_is_processing`)

**Buscar** (una sola vez):
```gdscript
var _is_processing: bool = false
```

**Sustituir por:**
```gdscript
var _is_processing: bool = false

## M-2R — Identidad del PASO LÓGICO vigente del combate (ronda, turno del jugador, turno de un
## compañero, turno de un enemigo, cierre de ronda). Sube al empezar o terminar un combate y al
## empezar cada paso; NO depende de current_turn_index, _companion_turn_index ni round_number, que
## se ajustan legítimamente (huida, caída, levantamiento). Cada espera captura su valor al crearse y
## lo comprueba al despertar: si cambió, otro paso o combate ha tomado el relevo y se descarta.
var _turn_step_id: int = 0

## M-2R — Cuántas continuaciones obsoletas se han descartado (solo lectura; lo usan los tests).
var stale_continuations_discarded: int = 0
```

## 2. start_combat: invalida las esperas del combate anterior

**Buscar** (una sola vez):
```gdscript
	participants.clear()
	participants.append(PLAYER_ID)
```

**Sustituir por:**
```gdscript
	_begin_turn_step()   # M-2R — ninguna espera de un combate anterior puede actuar sobre este
	participants.clear()
	participants.append(PLAYER_ID)
```

## 3. end_combat: invalida las esperas pendientes

**Buscar** (una sola vez):
```gdscript
	print("[GameLoopSystem] Combat ended: %s" % result)
```

**Sustituir por:**
```gdscript
	print("[GameLoopSystem] Combat ended: %s" % result)
	_begin_turn_step()   # M-2R — las esperas pendientes de este combate quedan obsoletas
```

## 4. Ayudas del contador + inicio de ronda

**Buscar** (una sola vez):
```gdscript
func _start_new_round() -> void:
	round_number += 1
```

**Sustituir por:**
```gdscript
## M-2R — Abre un paso lógico nuevo: toda espera capturada antes queda obsoleta.
func _begin_turn_step() -> int:
	_turn_step_id += 1
	return _turn_step_id


## M-2R — Identidad del paso vigente (para tests y diagnóstico).
func get_turn_step_id() -> int:
	return _turn_step_id


## M-2R — ¿La espera que capturó `captured_step` ya no es la vigente? Si es así la descarta sin
## efectos y lo anota (informativo: es un camino esperado, no un error).
func _is_stale_continuation(captured_step: int, what: String) -> bool:
	if captured_step == _turn_step_id:
		return false
	stale_continuations_discarded += 1
	print("[GameLoopSystem] Continuación obsoleta descartada (%s): paso %d, vigente %d" % [what, captured_step, _turn_step_id])
	return true


func _start_new_round() -> void:
	_begin_turn_step()
	round_number += 1
```

## 5. _start_player_turn: protege el `await process_frame`

**Buscar** (una sola vez):
```gdscript
func _start_player_turn() -> void:
	_transition_to_phase(TurnPhase.PLAYER_TURN_START)
	await get_tree().process_frame
```

**Sustituir por:**
```gdscript
func _start_player_turn() -> void:
	var step_id: int = _begin_turn_step()
	_transition_to_phase(TurnPhase.PLAYER_TURN_START)
	await get_tree().process_frame
	if _is_stale_continuation(step_id, "inicio del turno del jugador"):
		return
```

## 6. _process_next_companion: abre paso

**Buscar** (una sola vez):
```gdscript
func _process_next_companion() -> void:
	var party := get_node_or_null("/root/Party")
```

**Sustituir por:**
```gdscript
func _process_next_companion() -> void:
	_begin_turn_step()
	var party := get_node_or_null("/root/Party")
```

## 7. _process_next_enemy: abre paso

**Buscar** (una sola vez):
```gdscript
func _process_next_enemy() -> void:
	var enemies := get_active_enemies()
```

**Sustituir por:**
```gdscript
func _process_next_enemy() -> void:
	_begin_turn_step()
	var enemies := get_active_enemies()
```

## 8. _end_round: abre paso y protege la pausa de cierre

**Buscar** (una sola vez):
```gdscript
	EventBus.emit_signal("round_ended", round_number)
```

**Sustituir por:**
```gdscript
	var step_id: int = _begin_turn_step()   # M-2R — cierre de ronda: paso propio
	EventBus.emit_signal("round_ended", round_number)
```

## 9. _end_round: comprobación al despertar

**Buscar** (una sola vez):
```gdscript
	await get_tree().create_timer(presentation_delay(ROUND_END_PAUSE)).timeout
	_start_new_round()
```

**Sustituir por:**
```gdscript
	await get_tree().create_timer(presentation_delay(ROUND_END_PAUSE)).timeout
	if _is_stale_continuation(step_id, "cierre de ronda"):
		return
	_start_new_round()
```

## 10. Compañeros (combat_action_completed)

**Buscar** (una sola vez):
```gdscript
		_companion_turn_index += 1
		await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
		_process_next_companion()
```

**Sustituir por:**
```gdscript
		_companion_turn_index += 1
		var step_id: int = _turn_step_id   # M-2R
		await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
		if _is_stale_continuation(step_id, "turno de compañero"):
			return
		_process_next_companion()
```

## 11. Enemigos (combat_action_completed)

**Buscar** (una sola vez):
```gdscript
		current_turn_index += 1
		await get_tree().create_timer(presentation_delay(enemy_turn_delay)).timeout
		_process_next_enemy()
```

**Sustituir por:**
```gdscript
		current_turn_index += 1
		var step_id: int = _turn_step_id   # M-2R
		await get_tree().create_timer(presentation_delay(enemy_turn_delay)).timeout
		if _is_stale_continuation(step_id, "turno de enemigo"):
			return
		_process_next_enemy()
```

## 12. Compañeros (companion_action_completed)

**Buscar** (una sola vez):
```gdscript
	_companion_turn_index += 1
	await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
	_process_next_companion()
```

**Sustituir por:**
```gdscript
	_companion_turn_index += 1
	var step_id: int = _turn_step_id   # M-2R
	await get_tree().create_timer(presentation_delay(companion_turn_delay)).timeout
	if _is_stale_continuation(step_id, "turno de compañero (directo)"):
		return
	_process_next_companion()
```

---

## Cómo validar

```powershell
.\test\run_ia_tests.ps1 -Solo iam2r
.\test\run_ia_tests.ps1 -Solo iam2a_arena
.\test\run_ia_tests.ps1 -Solo ia*          # batería completa
# detector complementario (T10): la comprobación de la arena debe seguir en PASS
& $godot --headless --fixed-fps 500 --path . res://test/iam2a_arena_test.tscn
```

- `iam2r`: `=== IA-M2R (continuaciones): 32 OK, 0 fallos ===`, 0 errores de script.
- Con `--fixed-fps 500`: la línea «mismas casillas y mismos eventos…» debe salir en PASS. Las comprobaciones de la sección F que miden reloj real pueden dar FAIL con ese flag **también sin el parche** (el proceso devuelve código 1): solo cuenta la línea de «mismas casillas».
- En el Output verás líneas `[GameLoopSystem] Continuación obsoleta descartada (...)` en los tests que cortan un combate a propósito (`iam2a_arena_test`, `iam2a_combat_test`, `iam2a_test`, `iam2b_combat_test`, `iam2r`). En una partida normal **no deben aparecer**.
- Depurador → Errores: sin entradas nuevas.

Para comprobar que T1 detecta el defecto: revierte el parche (los bloques solo añaden líneas: 51 añadidas, 0 quitadas) y ejecuta `iam2r`; deben fallar 10 comprobaciones, entre ellas «T1: no se duplica enemy_turn_started» y «T5: el presupuesto de movimiento no se reasigna».
