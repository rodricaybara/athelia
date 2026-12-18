# Athelia — M-2R, Parte 2: informe (caídos y aturdimiento)

Fecha: 2026-12-18. Base: `9cdd551`. Spec: `docs/movimiento_m2r_parte2_spec.md` (v3); auditoría: `docs/movimiento_m2r_auditoria.md`. **Estado: cerrada. Verificada en la nube (Godot 4.8 stable, headless) y validada por Fernando en Windows el 2026-12-18.** No se ha encendido nada: `enforced_for` y `ai_movement_for` siguen vacíos y no se ha tocado nada de M-2C.

## 1. Resultado

Dos reglas nuevas, decididas antes de empezar y no reabiertas:

- **Un caído libera su casilla** (regla A). Deja de ocupar el tablero, se puede cruzar y pisar, y se levanta en una casilla libre (la de caída si está libre; si no, la más cercana). Esto elimina el bloqueo que cortaba combates con movimiento encendido.
- **El aturdimiento se gasta una sola vez y en todos los finales del turno** (R-2). Defender y Huir lo gastan (regla b); un turno saltado también; una IA aturdida no se mueve.

| Bloque | Contenido | Estado |
|---|---|---|
| 1 — aturdimiento | `Combat._check_stagger()` única; marcador `_stagger_spent`; Defender/Huir por `_special_action_staggered()` | validado |
| 2 — caídos, lógica | `_fallen`, cola de recuperación, `resolve_fall`, `request_stand_up`/`commit_stand_up`, veto de `ResourceSystem`, `GameLoop` | validado |
| 3 — caídos, arena | cadáveres V1–V5 en el ViewModel; ficha que deja pasar el ratón en modo movimiento | validado |
| 4 — cierre | bancos, compuerta §5.3, validación en Windows, esta documentación | hecho |

Los bloques 2 y 3 se entregaron por separado pero llegan juntos a partida real.

## 2. Qué cambia, por sistema

### 2.1 Aturdimiento (`core/combat/combat_system.gd`)

- `_check_stagger(actor)` devuelve `StaggerCheck {FREE, CANCEL, ALREADY_SPENT}`: es el único sitio donde se decide. `_stagger_spent` se marca al consumirlo y se borra al empezar el turno del actor (`player_turn_started` / `_begin_ai_turn`) y en `combat_preparing` / `combat_ended`.
- `ALREADY_SPENT` (segundo intento en el mismo turno): `push_warning` «ya perdió esta oportunidad por aturdimiento» y no gasta otra oportunidad.
- `_special_action_staggered()` cubre Defender y Huir: emite `combat_action_completed {request_id: -1, success: false, staggered: true}` y cierra el turno con `GameLoop.end_player_turn_from_special_action()`.
- `_on_ai_turn_closed` con `skipped` pasa por `_check_stagger`, con o sin movimiento de IA encendido (antes solo con él).
- `_can_act_now(actor)`: HP > 0 y no huido.

### 2.2 Caídos, lógica

- Estado: `_fallen {id → {cell, seq, recoverable}}` y `_recovery_queue` (FIFO de `{id, hp}`) con `_queue_busy` / `_queue_again` (sin reentrada) y `_hp_authorized`.
- `resolve_fall(id)` (idempotente) libera la casilla y registra la caída. `GameLoop._on_character_died` lo llama explícitamente en sus tres ramas antes de `_check_combat_conditions()` (secuencia Q8).
- `request_stand_up(id, hp, cost: Callable)` reserva la casilla con `_board.place` antes de ejecutar el coste (sin la reserva, un oyente de `item_removed` podía robarla); `commit_stand_up` devuelve `stood_up`, `queued` o `discarded`. `_pick_stand_cell` aplica C3 (casilla de caída si está libre; si no, la más cercana por Chebyshev, luego y, luego x).
- Cola de recuperación: se procesa antes de `retry_pending()` en `_on_round_started`, y tras `_apply_flee` y tras un `request_move` correcto. `rescue_after_victory` sustituye a la recuperación directa de `_rescue_player_if_down`.
- Ayudas de lectura: `is_fallen`, `blocks_item_use`, `get_fall_cell`, `get_fallen_in_cell(cell)` (del más antiguo al más reciente) y `get_recovery_queue`.
- `ResourceSystem.raise_guard`: Callable de veto sobre subir un recurso desde 0. `Combat` lo registra en `_ready`; en combate solo se permite subir la vida de un caído con `_hp_authorized`.
- `ItemCharacterBridge`: un consumible sobre un caído en combate se rechaza (`item_use_failed` «Fallen combatant»); decisión nueva, ver §4.
- `GameLoop.notify_combatant_stood_up`: el protagonista rearma `_player_downed_announced` y limpia `flag.player_downed`; un compañero en `COMPANION_ACTION_RESOLVE` ajusta `_companion_turn_index` según `_current_acting_entity` (una inversión ingenua hacía actuar dos veces a un compañero).
- `EventBus`: señales `combatant_fell(id, cell)` y `combatant_stood_up(id, cell, hp)`.
- Quien empieza el combate incapacitado se registra como caído en `_on_combat_preparing` (sin casilla de tablero).

### 2.3 Caídos, arena (V1–V5)

- V1: no se dibuja un cadáver bajo un vivo, y una ficha oculta no recibe ratón. V2: en una casilla vacía solo se ve el último caído que sigue en ella (pila). V3 (levantarse): se dibuja en la casilla nueva (C3). V4: la visibilidad se deriva en el ViewModel (`_refresh_corpses()`) y llega por `changed(reason)`. V5: la vista y la ficha no consultan a `Combat` (lo comprueba `iam2r_arena`).
- Ficheros: `CombatTokenData.is_hidden_corpse`, `CombatFigure.set_data`, `CombatArenaViewModel` (conexión a las dos señales, `_build_token` con `get_fall_cell`, `_on_combatant_fell`, `_on_combatant_stood_up`), `CombatOrderViewModel` (refresca el bloqueo al levantarse alguien).
- **Hallazgo de la validación en Windows:** pisar un cadáver con el ratón no acababa el movimiento, aunque con el teclado sí. La ficha del caído capturaba el clic y abría su panel. Arreglo: `CombatFigure.set_click_through()` (llamado por `CombatBoardView` al activar el modo movimiento y en cada `sync`) hace que un caído deje pasar el ratón con el modo abierto y lo recupere al salir o al levantarse. Lo cubre el caso G de `iam2r_arena`.

## 3. Verificación

### Probado en la nube

- `test/ia*_test.tscn` (33 escenas) y las 3 de integridad: **36 de 36 en verde, 0 errores de script.** Recuentos nuevos: `iam2r_stagger` 23, `iam2r_fall` 107, `iam2r_arena` 39; `iam1a_combat` pasa de 57 a 58.
- Los únicos `ERROR` del log son los 4 de siempre por faltar `res://localization/narrative_scenes.*.translation` (ajenos a M-2R).
- Probes de la Fase 0b: dos `apply_buff staggered` dejan dos entradas; con el tablero lleno el movimiento falla en 0 de 180 intentos; un oyente de `item_removed` podía robar la casilla reservada (de ahí la reserva en el paso 3); dos buffs `bleeding` provocan doble `character_died`.

### Validado en el equipo de Fernando (2026-12-18)

- `.\test\run_ia_tests.ps1`: todo en verde salvo, en algunas ejecuciones, `iam2a_arena` (deuda previa, §5; resuelta después: `docs/movimiento_m2r_continuaciones_informe.md`).
- Cruzar y pisar un cadáver con el ratón y con el teclado: la ficha se oculta bajo el protagonista y reaparece al salir.
- Atacar desde una casilla con un caído, sin errores.
- Emboscada con el grupo aturdido: Defender gasta el turno («staggered — opportunity lost»), Mira también pierde el suyo y en la ronda 2 el protagonista actúa.
- **No probado a mano:** Huir aturdido (cubierto en `iam2r_stagger`) y un enemigo sobre un cadáver (no puede ocurrir hasta que los enemigos se muevan, M-2C; cubierto con tableros montados en `iam2r_fall`).

## 4. Cambios de regla deliberados

- **Los cadáveres ya no obstruyen** (M-1A los dejaba en su casilla como obstáculo). La nota está en `docs/movimiento_m1a_informe.md`.
- **No se puede usar un consumible sobre un caído en combate** (`blocks_item_use`). Se levanta con los mecanismos de `request_stand_up`, no con un objeto.
- **Un compañero que empieza incapacitado nace caído y sin casilla**; se le asigna una al levantarse.
- Con el vivo que se va de una casilla, el cadáver de debajo reaparece al instante, aunque su ficha aún se esté animando. Detalle menor; se puede retrasar si se prefiere.

## 5. Compuerta (§5.3)

### Banco `none` con interruptores vacíos

Mismos argumentos y semilla (1000), comparando todos los `.jsonl` de la base `9cdd551` y de la versión con M-2R, sin tiempos, `combat_id` ni versión de la cabecera.

| Serie | Combates | Eventos comparados | Resultados distintos | Combates con algún evento distinto |
|---|---|---|---|---|
| `--scenario=all --n=50` | 250 | 28.397 | **0** | **0** |
| `--scenario=chain_forest_lair --n=60` | 60 | 17.374 | **0** | **0** |

Cadena: 25 victorias y 35 derrotas, sin cortados, igual que antes.

### Bancos con movimiento encendido

`--movement-policy={advance|hold} --enforce-range=player,enemy,companion --ai-movement=enemy,companion`, n = 12 por escenario, semilla por defecto.

| Escenario | `advance` base → M-2R (cortados) | `hold` base → M-2R (cortados) |
|---|---|---|
| `forest_ambush` | 12 → **0** | 1 → **0** |
| `lair_alerted` | 0 → 0 | 0 → 0 |
| `lair_stealth` | 2 → **0** | 1 → **0** |
| `weak_warriors_3` | 0 → 0 | 0 → 0 |
| `wolves_3` | 0 → 0 | 0 → 0 |

Victorias con M-2R (de 12): `advance` 12 / 10 / 11 / 12 / 12; `hold` 2 / 4 / 1 / 12 / 12. Con `advance` la base no cortaba más que `forest_ambush` y `lair_stealth`; los combates que ahora terminan en `forest_ambush` son victorias del protagonista.

## 6. Deuda previa y hallazgos

- **`iam2a_arena` es intermitente, también sin M-2R.** Falla de vez en cuando con «mismas casillas y mismos eventos, sin vista y con arena (30 líneas)» (primera diferencia en el evento 7, decisión frente a movimiento). Fernando lo ejecutó 12 veces en un worktree de la base `9cdd551` y 12 en el repo parcheado: **6 de 12 fallos en cada uno.** Depende del tiempo real entre fotogramas. No se ha modificado (fuera de la spec §5.2). **Resuelto después:** no era el test, sino una espera de turno de un combate anterior que actuaba sobre el siguiente; corregido en `GameLoopSystem` (`docs/movimiento_m2r_continuaciones_informe.md`).
- La spec §5.2 solo permitía tocar `iam1a_combat_test` («el caído conserva su casilla», que ahora afirma lo contrario) y el caso F de `iam2b_combat_test` (un `skipped` gasta ahora `staggered` también sin movimiento de IA). No se ha tocado ninguna otra prueba existente.

## 7. Para M-2C

- El bloqueo por caídos está resuelto; el planificador no ha cambiado.
- Falta encender de verdad movimiento y alcance. La regla «enemigo sobre un cadáver» pasa a ser posible entonces, y su comprobación manual con ella.
- Queda por decidir si un enemigo con la moral rota debe acercarse antes de huir (informe M-2B §5).
