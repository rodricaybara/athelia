# Athelia — IA-1c: decisión de objetivo y gestión de fallos de acción (informe de cierre)

**Fecha de cierre:** 2026-11-25 · **Spec:** `docs/ia_combate_ia1c_spec.md` · **Base:** `docs/ia_combate_ia1_spec.md` (§1c), `docs/ia_combate_spec_v1_7_1.md` (§5.3, §6, §11)
**Estado:** cerrada; **con ella se cierra IA-1**. `ia1c_test` 71 OK / 0 fallos, Depurador sin errores, combates reales validados (normal, con fallos forzados y con telemetría desactivada). Es la primera subfase que **cambia el combate jugable**.

## 1. Qué se hizo

Cada enemigo elige a quién ataca según el `target_preference` de su perfil (sigue pidiendo `basic_attack`: la elección de skill es IA-2), y los fallos de acción de `EnemyAI` y `CompanionAI` pasan a tener un único gestor. La telemetría de 1b registra ahora cada decisión y cada resultado.

| Fichero | Contenido |
|---|---|
| `core/ai/target_picker.gd` (nuevo, estático) | `pick(snapshot, profile, context, attack_action_id := "")` → `{preference, preferred_id, chosen_id, valid_targets, tie, rng_state_before, rng_state_after}`. Puro; solo usa el RNG de IA en empates reales. Los válidos salen de las candidatas ofensivas (0 PV y `FLED` quedan fuera). |
| `core/ai/ai_action_requester.gd` (nuevo, `RefCounted`) | Pide la acción, filtra respuestas por `request_id`, reintenta `STALE` (nuevo `request_id`, mismo `decision_seq`, máximo 2 reintentos), una reserva (defensa, luego recuperar) y `skipped`. Puntos de inyección: `emitter`, `redecider`, `reserve_provider`, `require_combat`. |
| `core/ai/combat_telemetry_recorder.gd` (nuevo) | Traduce `ai_decision_made`, `combat_action_started/failed/completed` a eventos `decision`, `action_result` y `error`; `finish()` estático, diferido. |
| `core/ai/combat_telemetry.gd` | `AI_VERSION = "0.2.0"` y `log_event()` genérico. |
| `core/ai/combat_ai_context.gd` | Contador `decision_seq`. |
| `core/event_bus.gd` | Señales `ai_decision_made` y `combat_action_started`. |
| `core/combat/combat_system.gd` | Ver §3. |
| `core/combat/enemy_ai.gd`, `core/companions/companion_ai.gd` | Usan el `AIActionRequester`; enemigos eligen con `TargetPicker`; Mira conserva su selector heredado y emite `decision` con `kind: "legacy_selector"`. |
| `scenes/combat/combat_production_scene.gd` | Crea y libera el registrador tras abrir la telemetría. |
| `test/ia1c_test.gd` + `.tscn` (nuevos) | 71 comprobaciones, bloques A-D. |
| `docs/ai_changelog.md` | Entrada 0.2.0. |

## 2. Decisiones

Las ocho decisiones de la spec se implementaron con la recomendación: 1-A (`INVALID_TARGET` solo emite el fallo y la IA cierra el turno), 2-A (sin preferido, uno válido con el RNG de IA), 3-A (`decision` reducido), 4-A (Mira emite `legacy_selector`), 5-A (reserva defensa → recuperar → `skipped`), 6-A (0.2.0), 7-A (registrador aparte) y 8-A (`log_event()` genérico).

## 3. Cambios en `Combat` (todos de contrato)

- `INVALID_TARGET` solo emite `combat_action_failed` y vuelve; ya no cierra el turno por su cuenta (un solo gestor, la IA).
- El `completed` del fallo `DISARMED` solo se emite si el actor es el jugador.
- `_current_request_id = -1` pasa a `_on_combat_started`.
- `combat_action_started` se emite justo después de fijar `_current_request_id`.
- En los cuatro puntos que emiten `combat_action_failed` (DISARMED, NO_TARGET, INVALID_TARGET y `_on_skill_failed`), el id se copia a una variable local antes de emitir (ver §5).

## 4. Validación

- **`ia1c_test`: 71 OK, 0 fallos.** A (TargetPicker, 19): cada preferencia, sin RNG con un solo candidato, reproducibilidad con semilla, candidatas barajadas, snapshot intacto, reparto de `random` en 600 sorteos (218/175/207). B (Requester, 33): reintento STALE, reserva tras 3 intentos, ERROR sin reintento, reserva fallida, ajenas ignoradas, `shutdown()`, siempre un cierre. C (telemetría, 16): ids correlacionados, `event_seq` sin huecos, jugador con `decision_seq` null, NaN → null, `enabled=false` sin fichero y mismas decisiones. D (contratos, 4): versión, sin accesos privados, sin `TEMPORAL IA-1c`, sin `Color(`. Las líneas `pasa el turno (...)` del Output están provocadas por el test.
- **Combate normal (seis enemigos con Mira):** sin errores ni avisos; log de 115 eventos con `event_seq` 0-114 sin huecos y 51 decisiones con su `action_result` OK correlacionado por `decision_seq`.
- **Fallos forzados** (parche `TEMPORAL IA-1c`, ya retirado): se vieron reintento con `request_id` nuevo, reserva y `skipped`; el turno avanzó. Los 12 `push_warning` eran de la skill inexistente provocada.
- **Telemetría desactivada:** no se crea fichero y el combate se juega igual.
- `Select-String 'TEMPORAL IA-1c'` vacío.

No cubierto: integración con `GameLoop` en el test (queda a la partida real) y un actor sin estamina pasando turno en partida (sigue sin ejercitarse: ninguna skill pedida por la IA cuesta estamina).

## 5. Hallazgo principal: argumento de señal pasado por referencia

El log atribuía los resultados ERROR/STALE al `request_id` y datos de la petición **siguiente**. Causa: `Combat` emitía `emit_signal("combat_action_failed", actor, reason, _current_request_id)`; Godot pasa por referencia el miembro usado como argumento, y como las señales son síncronas el reintento anidado de la IA lo cambiaba antes de que lo leyeran los oyentes siguientes (el registrador). Arreglo: copiar a una local antes de emitir. Verificado con dos combates reales.

## 6. Propiedades conocidas y pendientes

- **Orden del log:** como la IA reacciona dentro de la misma emisión, el OK de un reintento recuperado tiene `event_seq` menor que el STALE que lo causó. Se correlaciona por `decision_seq`/`request_id`. Arreglo opcional, no hecho: crear el registrador antes que las IA en `combat_production_scene.gd`.
- `heavy_attack`, `defend` y `recover` de enemigos siguen sin pedirse (IA-2).
- La spec v1.7.1 §11.3 describe un `decision` más rico que el reducido de 1c (se ampliará con el evaluador en IA-2); §6 es coherente con lo implementado.
- Heredados de 1a/1b sin tocar: unificar `get_combatant_ids()` con `_get_opponents()`, `statuses` sin «muerto», `combat_rng_seed` null.

## 7. Lecciones nuevas

- Godot pasa por referencia el miembro que se usa como argumento de `emit_signal`/`emit`: con señales síncronas, un oyente que lo muta (reintento anidado) altera lo que leen los siguientes. Copiar a una local antes de emitir.
- Con la caché de staging/outputs, tras `device_commit_files` conviene re-stagear y comparar el tamaño en bytes antes de dar un fichero por entregado.
