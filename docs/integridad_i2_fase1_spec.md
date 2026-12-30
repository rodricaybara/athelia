# I-2, Fase 1 — Spec: un actor no apto no ejecuta acciones de combate

**Versión:** 2 (aprobada e implementada; informe: `docs/integridad_i2_informe.md`)
**Fecha:** 2026-12-29
**Base:** `docs/integridad_i2_fase0_informe.md`
**Autorización:** ninguna modificación de código hasta que se apruebe esta spec.

## 1. Objetivo

En combate, `CombatSystem` rechaza toda acción pedida por `execute_combat_action`, incluidas las `SELF`, cuando el actor está sin vida, caído o huido. La regla no depende de `range_rules.json`.

## 2. Actor no apto

Con combate activo y actor registrado en `Resources` con recurso `health`, se cumple alguna:

- PV ≤ 0;
- está en `_fallen`;
- está en `_fled`.

No cambia:
- **Fuera de combate:** no se comprueba.
- **Actor sin registrar o vacío:** se mantiene el rechazo actual (`INVALID_TARGET` o `SKILL_NOT_FOUND`).
- **Recuperado:** quien se levanta (PV > 0 y fuera de `_fallen`) vuelve a ser apto. `request_stand_up` y `commit_stand_up` no son acciones del caído.
- **Registrado sin recurso `health`:** queda fuera de esta regla.
- **Pertenencia a `participants` o `Party`:** no se toca (I-1).

La aptitud depende solo de PV, `_fallen` y `_fled`. No depende del alcance, de la casilla ni del turno.

## 3. Decisiones

| Id | Cuestión | Propuesta |
|---|---|---|
| D1 | Orden respecto a aturdimiento y desarme | **Antes de ambos.** El no apto no gasta `staggered` ni emite `character_disarmed`. Coincide con M-2R: quien está caído o huido no ha tenido una oportunidad real |
| D2 | Motivo de rechazo | Uno solo y nuevo: `ACTOR_CANNOT_ACT` |
| D3 | Mensaje en pantalla | Ninguno. No hay vía normal que lo produzca. Si apareciera, habría que añadir clave en `localization/combat.csv` y entrada en `FAILURE_LOG_KEYS` |

**D1, regla completa:** la aptitud del actor se comprueba antes de cualquier procesamiento de la acción, incluidos aturdimiento y desarme. No depende de que su rol esté en `enforced_for`. Un actor no apto:
- no consume `staggered`;
- no pasa por el desarme ni emite `character_disarmed`;
- no llega a validar objetivo, arma o alcance;
- no consume recursos ni produce efectos.

## 4. Comportamiento del rechazo

Secuencia por cada petición `execute_combat_action`:

1. Un `combat_action_started` (ya se emite al entrar en `_on_execute_combat_action`; no se añade otro).
2. Un único `combat_action_failed(actor, "ACTOR_CANNOT_ACT", request_id)`.
3. Ningún `combat_action_completed` desde `CombatSystem`.

El `return` va antes de cualquier otra emisión de fallo y de `Skills.request_use`, así que no puede haber un segundo fallo para la misma petición.

- Sin coste, cooldown, efectos, buffs consumidos o modificados, progresión ni consumo de RNG.
- **Jugador:** `GameLoop` devuelve la fase a `PLAYER_ACTION_SELECT` (comportamiento actual ante un fallo).
- **IA, al decidir:** `get_candidates` devuelve vacío sin vida o huido; cierra con `skipped` sin pedir nada, así que **no hay `ACTOR_CANNOT_ACT`**.
- **IA, con una petición ya formada:** `AIActionRequester` trata el motivo desconocido como error, no encuentra reserva y cierra con `skipped`. Sin reintentos.

No requiere cambios en la IA.

## 5. Cambio previsto

Solo `core/combat/combat_system.gd`.

- Ampliar `_can_act_now` para que incluya `_fallen`, y reutilizarlo en el rechazo. Así hay una sola definición.

**Usos de `_can_act_now` (inventariados en `ed5c1a9`):**

| Uso | Hoy | Con el cambio |
|---|---|---|
| `_on_ai_turn_closed` (l. 502), único que existe | Un turno `skipped` gasta `staggered` solo si tiene PV > 0 y no ha huido | Además exige no estar en `_fallen`. Por la vía normal un caído ya tiene 0 PV, así que no cambia |

`AIDecisionRunner._can_act` y `_is_standing` de `EnemyAI` son métodos propios y no se tocan. Si al implementar aparece otro uso de `_can_act_now` con distinto significado, se mantiene una comprobación específica.

- Añadir el rechazo en `_on_execute_combat_action`, después de leer `actor` y antes de `_check_stagger`:

```gdscript
# I-2 — en combate, quien está sin vida, caído o huido no ejecuta nada (tampoco SELF).
if GameLoop.is_in_combat() and Resources.has_entity(actor) \
		and Resources.has_resource(actor, "health") and not _can_act_now(actor):
	var failed_request_id: int = _current_request_id
	EventBus.emit_signal("combat_action_failed", actor, "ACTOR_CANNOT_ACT", failed_request_id)
	return
```

Diferencia observable: un actor no apto que hoy recibe `NO_ATTACKER_CELL` o `INVALID_TARGET` pasará a recibir `ACTOR_CANNOT_ACT`.

## 6. Fuera de alcance

- Defender y Huir (entran por señales propias, no por `execute_combat_action`).
- Movimiento: un actor con 0 PV puestos a mano, sin caída, conserva la casilla y puede moverse.
- Objetos.
- Pertenencia del actor en acciones `SELF`.
- Comprobación de turno, C-04 y D-03.

## 7. Implementación

**Antes de cambiar nada:** repetir el inventario de `_can_act_now` sobre el commit de partida, y buscar en `test/` pruebas que ejecuten una acción con un actor sin vida, caído o huido y esperen éxito u otro motivo. Si alguna existe, parar e informar.

## 8. Pruebas

Nueva `test/ia_i2_test.gd` con su escena `ia_i2_test.tscn`, con la línea de resumen que lee `run_ia_tests.ps1`.

| # | Caso | Esperado |
|---|---|---|
| 1 | Actor apto: ataque y `SELF` | Se ejecutan |
| 2 | Protagonista, compañera y enemigo caídos: ataque y `SELF` | `ACTOR_CANNOT_ACT` |
| 3 | 0 PV puestos a mano, sin caída | `ACTOR_CANNOT_ACT` |
| 4 | Huido, antes y después de retirarlo de `participants` | `ACTOR_CANNOT_ACT` |
| 5 | Casos 2 a 4 con el alcance sin exigir a ningún rol | `ACTOR_CANNOT_ACT` |
| 6 | No apto aturdido o desarmado | Conserva el buff; sin `character_disarmed` |
| 7 | En los rechazos | Un `started`, un `failed` con su `request_id`, ningún `completed`. Estamina, cooldown y buffs (también los de un solo uso) intactos |
| 8a | Turno de IA no apta | Sin petición ofensiva; un solo cierre `skipped`; no gasta `staggered` |
| 8b | IA no apta con una petición forzada en `AIActionRequester` | Un `ACTOR_CANNOT_ACT`, sin reintentos ni reserva; un solo cierre `skipped` |
| 9a | Caído recuperado con `request_stand_up` (resultado `ok`) | PV > 0, fuera de `_fallen`; ejecuta |
| 9b | Caído recuperado con `commit_stand_up` (resultado `stood_up`) | PV > 0, fuera de `_fallen`; ejecuta |
| 9c | `commit_stand_up` que queda en cola (`queued`) | Sigue caído: `ACTOR_CANNOT_ACT` |
| 10a | Fuera de combate | La comprobación no interviene |
| 10b | En combate, actor sin registrar o id vacío | Rechazo actual |

Cada caso de rechazo parte de un objetivo adversario legal y de recursos suficientes, para que el actor sea la única causa.

`request_stand_up` y `commit_stand_up` son dos vías alternativas, no dos pasos: la primera cobra el coste y levanta; la segunda recibe el coste ya resuelto. Llamar a las dos seguidas daría `discarded` en la segunda.

## 9. Criterio de aceptación

- `ia_i2` en verde y el resto de `.\test\run_ia_tests.ps1` sin fallos ni errores de script.
- En una partida corta: ninguna línea con `ACTOR_CANNOT_ACT` en Output y nada nuevo en Depurador → Errores.
- Cierre en `docs/integridad_i2_informe.md`.
