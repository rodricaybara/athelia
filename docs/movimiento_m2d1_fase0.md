# M-2D.1 — Fase 0 (solo lectura)

Lectura de código en `50fb4c1`. **No se ha ejecutado Godot ni escrito código.** Lo que sigue es «leído», no «probado».

## Resultado

La observación pasiva es viable. Los hechos de la sección 3 de la spec se confirman. Había **un error de diseño** en §4.1 (qué señal usar para el intento), ya corregido.

## 1. Hechos de la sección 3

Los ocho se confirman. Matiz en «`request_move` solo gasta puntos de movimiento»: además procesa la cola de recuperación (ver punto 3).

## 2. Orden de las señales

| Señal | Orden de los oyentes relevantes | Consecuencia |
|---|---|---|
| `enemy_turn_started` | `Combat` (autoload, al arrancar) → observador (antes de crear la escena) → `EnemyAI` | la captura ve presupuesto, efectos y expiraciones ya aplicados, y el tablero sin mover |
| `combat_action_requested` | `GameLoop` emite dentro de su oyente `execute_combat_action`; `Combat` ejecuta ahí | rechazo o cierre llegan a los oyentes posteriores **antes** que la petición |
| `combat_action_started` | la emite `Combat` al empezar a ejecutar | es la señal correcta; la telemetría ya la usa por esto |
| `combat_action_failed` | observador antes que `AIActionRequester` (se conecta con la escena) | cada rechazo se ve antes del reintento |
| `combat_action_completed` | `Combat` → `GameLoop` → observador | `GameLoop` puede terminar el combate antes de que llegue al observador |

El siguiente turno enemigo empieza tras un temporizador, no dentro del cierre.

## 3. Cambios del tablero entre capturas

El tablero solo cambia al mover, caer, huir, levantarse, colocar al empezar el combate y reintentar al empezar ronda.

- **Entre la captura y el movimiento:** solo pasan un fotograma y `update_morale()`, cuyos oyentes son interfaz y telemetría. En combate la regeneración continua está suspendida y los cooldowns no avanzan por tiempo. No veo nada que cambie el tablero.
- **Justo después de mover:** `request_move` procesa la cola de recuperación y un aliado en cola podría levantarse. Requiere que antes no hubiera casilla libre para él, improbable en 18×10 con estos grupos. La traza marca el turno si cambian los oponentes.
- **Caída por efecto al empezar el turno:** el enemigo cae antes de la captura y el turno puede cerrarse igualmente como `skipped`. Va a X.

## 4. Pureza

- `CombatBoardState.reachable`: solo variables locales; lee la ocupación y no escribe.
- `CombatMovementPlanner.plan`: estática, sin autoloads, RNG ni señales.
- `get_board_snapshot`: copia nueva con las fichas colocadas, suficiente para `reachable`.
- `get_offensive_ranges` y `get_opponent_ids`: en el camino leído no emiten señales, no piden acciones ni usan RNG.

La prueba de identidad de §8 sigue siendo la que lo demuestra.

## 5. Elegibilidad de objetivos

`_is_valid_target`: id no vacío, no huido, con recurso de salud mayor que 0 y dentro de los participantes del combate o aliado. `get_opponent_ids` lo aplica al bando contrario; para un enemigo, protagonista y miembros activos del grupo. El alcance exige además casilla en ambos (`is_in_range`). Un caído no tiene vida ni casilla.

`get_combatant_ids` **no sirve** para esto: incluye caídos.

## 6. Acciones rechazadas

- Antes de cobrar: objetivo inválido, falta de objetivo, desarme, arma, alcance. Aturdido no es un rechazo: se cierra con `staggered`.
- Al cobrar: cooldown o recursos, por `combat_action_failed` desde `_on_skill_failed`.
- Motivos `STALE`: hasta 2 reintentos con candidatas nuevas; después, una reserva, y si no hay o falla, `skipped`. Los errores van directos a la reserva.
- El reintento no vuelve a mover.

Por eso la categoría se decide por turno, con todos sus intentos.

## 7. Rutas con presupuesto ilimitado

`reachable(actor, columnas × filas)` es lo que ya usa `request_move` para calcular el camino: mismas reglas de ocupación y diagonales. La casilla propia no viene en el resultado y hay que añadirla. Definiciones de L1, L2 y L3 fijadas en la spec.

## Hallazgo registrado, sin corregir

El comentario de `reachable` dice que una casilla con un caído está ocupada. Desde M-2R los caídos no ocupan casilla.
