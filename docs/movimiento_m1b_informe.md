# Athelia — M-1B: movimiento del protagonista en combate (informe de cierre)

Cerrado el 2026-12-15. Spec: `docs/movimiento_m1b_spec.md`; Fase 0: `docs/movimiento_m1b_fase0.md`. Solo se mueve el protagonista; Mira, Piku y los enemigos siguen quietos. Sin cambios de reglas, IA, costes ni resultados del simulador.

## Qué se hizo

| Fase | Contenido | Estado |
|---|---|---|
| B1 Núcleo | `CombatBoardState.reachable/path_to/move` (BFS de 8 vecinos; el origen del que se mueve no cuenta como ocupado; una diagonal solo se bloquea si **ambas** ortogonales están ocupadas). `Combat`: presupuesto por turno, `request_move(entity_id, cell)` → `{ok, reason, path, cost, remaining}` y lecturas `get_movement_points/get_movement_left/get_reachable_cells`. Señal `EventBus.combatant_moved(entity_id, from, to, path, cost, remaining)`. Derivado `movement_points` = 1 + DES × 0,1667 (D2), redondeado con una única épsilon (`MOVEMENT_ROUND_EPSILON`). | cerrada y validada en partida |
| B2 Arena | Controlador (`request_move`, `can_request_move`, bloqueo temporizado), ViewModel (modo movimiento, casillas, cursor, razones `"moved"` y `"move_mode"`), `CombatBoardView` (capa de casillas, clic, animación, recolocación de fichas), teclado, indicador «Movimiento n/m», `CombatMovementTiming`. | cerrada y validada en partida |
| B3 Cierre | Banco, informe y documentación. | cerrada |

Razones de rechazo de `request_move`: `NOT_PLAYER`, `WRONG_PHASE`, `NO_CELL`, `OUT_OF_BOARD`, `OCCUPIED`, `UNREACHABLE`, `NO_BUDGET`. El presupuesto se fija al empezar el turno del protagonista, se conserva en `PLAYER_ACTION_SELECT` y `PLAYER_ACTION_RESOLVE` y vale 0 en cualquier otra fase. Mover es una acción libre: no cierra el turno, y atacar (acción principal) sí lo cierra. DES 3 / 9 / 15 → 2 / 3 / 4 puntos; DES 1 → 1.

## Arena (B2)

- **Teclas** (`project.godot`): `combat_move_mode` = M, `combat_move_left/right/up/down` = A/D/W/S y flechas, `combat_move_confirm` = Intro/Espacio. Cancelar usa `ui_cancel`, que el panel solo consume con el modo abierto. Ninguna choca con otra acción de juego (lo comprueba la prueba).
- **Ratón:** con el modo abierto, las casillas alcanzables se resaltan y un clic mueve. Las fichas quedan por encima de la capa de casillas: un clic en una ficha sigue eligiendo objetivo.
- **Animación:** `move_step_seconds` 0,12 y `move_max_seconds` 0,6 en `data/ui/combat_board.json`; escalada por `GameLoop.presentation_delay` (0 en el simulador y las pruebas).
- **Bloqueo de entrada:** mientras dura la animación, el controlador ignora movimiento, ataques, consumibles, objetivo y teclas. Se libera con su propio temporizador (con un número de serie, para que uno viejo no libere uno nuevo), al cambiar de fase y al empezar o acabar el combate: no depende de que la vista avise.
- **Vista:** una animación interrumpida (cambio de tamaño, `clear()`) deja la ficha en su casilla final, nunca a medias. Mientras anima, el ancla de efectos sale de la casilla destino. `sync()` recoloca ahora una ficha cuya casilla cambia (hallazgo H18).
- **Indicador:** línea «Movimiento [M] n/m» en la ficha del protagonista (solo en su turno).
- **Tokens nuevos** (`UITokens`): `COLOR_MOVE_REACHABLE`, `COLOR_MOVE_REACHABLE_EDGE`, `COLOR_MOVE_CURSOR`, `COLOR_MOVE_CURSOR_BLOCKED`.

## Decisiones tomadas durante la validación

- **Sin botón «Mover».** Se probó uno en la barra de acciones, pero en 1152×648 empujaba la barra sobre la ficha del personaje. Se retiró y el modo se abre solo con M (la tecla se ve en la ficha). Con el botón fuera la barra vuelve a su ancho anterior; **sigue solapando un poco la ficha en 1152×648** y Fernando decidió dejarlo así. Consecuencia: un jugador solo con ratón no puede abrir el modo (opción: hacer clicable la línea «Movimiento» de la ficha).
- `iam1a_combat_test` tenía dos aserciones de M-1A que chocaban con B2: la vista no puede contener `_cell_at(` (mi función se renombró a `_cell_under_point`) y `combat_board.json` solo podía tener `cell_size` (ahora admite además claves `move_*`).

## Verificación

- **Pruebas** (`run_ia_tests.ps1`, ahora 21): `iam1b_test` 55 (núcleo puro), `iam1b_combat_test` 75 (`Combat` y controlador reales) e `iam1b_arena_test` 72 (arena, teclado, animación y bloqueo). Las 18 anteriores iguales. 0 errores de script.
- **Banco** (semilla 1000, nube, comparado con una copia limpia del commit `d03bd4f`): `--scenario=all --n=50` idéntico en los cinco escenarios (250 combates, 28.647 líneas de eventos); `chain_forest_lair` N = 60 idéntico (17.551 líneas, 25 victorias de 60, 25,9 rondas de media). Se ignoraron los campos volátiles (`*_ms`, `combat_id`, `run_label`, `git_dirty`, nombres de log). El simulador no mueve al protagonista, así que esto demuestra que el movimiento no altera nada cuando no se usa. **No se ejecutó N = 300.**
- **Partida real (Fernando):** checklist de B2 completa sin errores en 1152×648 y a pantalla completa.

## Limitaciones y para M-1C

- El bloqueo de entrada solo se probó con presentación activa en la nube (cálculo de tiempos y estado); el aspecto de la animación lo validó Fernando a ojo.
- En el entorno de pruebas, tras un ataque del jugador el combate se queda en el turno enemigo (también en el commit anterior, con o sin arena); por eso `iam1b_arena_test` no comprueba el turno siguiente con una partida completa (lo cubre `iam1b_combat_test` emitiendo `player_turn_started`).
- Una entidad pendiente sin casilla: para el protagonista `request_move` devuelve `NO_CELL`; el resto no se mueve, así que sigue sin definirse qué hace una entidad pendiente en el orden de turnos.
- El alcance de las armas (M-1C), el movimiento de Mira, Piku y los enemigos y el uso de posiciones por la IA siguen fuera.
- El atajo F3 y `companion_piku.tres` siguen en el repo (retirarlos al acabar el movimiento).
