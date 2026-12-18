# Athelia — M-2R: protección de continuaciones de turno — informe de cambios y pruebas

Estado: **cerrado. Implementado, aplicado al repositorio y validado en Windows por Fernando el 2026-12-18** (batería `run_ia_tests.ps1`: 34 pruebas, 0 fallos, 0 errores de script, `iam2r_continuations` 32 OK; `iam2a_arena` 20 de 20 con ejecución normal y 5 de 5 con `--fixed-fps 500`, que antes fallaba 6 de 12). El desarrollo se hizo en una copia aislada (base `9cdd551` + ficheros de M-2R) y después se escribió en el repositorio. La documentación del proyecto está actualizada (§6). Parche: `movimiento_m2r_continuaciones_parche.md`.

---

## 1. Qué se ha cambiado

Un único fichero de producción, `core/game_loop_system.gd`: **51 líneas añadidas, 0 quitadas**.

**El contrato.** Un contador entero `_turn_step_id` identifica el paso lógico vigente: una ronda, el turno del jugador, el turno de un compañero, el turno de un enemigo o el cierre de ronda. Una espera captura su valor al crearse y lo comprueba al despertar, antes de tocar nada. Si cambió, otro paso o combate ha tomado el relevo: se descarta sin efectos y se anota con un `print` informativo.

**Dónde sube** (`_begin_turn_step()`):

| Punto | Motivo |
|---|---|
| `start_combat` (tras validar) | una espera de un combate anterior nunca actúa en este |
| `end_combat` (tras validar) | las esperas pendientes del combate que acaba quedan obsoletas |
| `_start_new_round` | paso nuevo |
| `_start_player_turn` | paso nuevo; captura antes del `await process_frame` |
| `_process_next_companion` | paso nuevo (una vez por compañero y también al cerrar su fase) |
| `_process_next_enemy` | paso nuevo (una vez por enemigo y también al cerrar su fase) |
| `_end_round` | paso nuevo; captura antes de emitir `round_ended` |

**Dónde se captura y se comprueba:** las cuatro esperas temporizadas (enemigos L932, compañeros L920 y L946, cierre de ronda L806) y el `await process_frame` de `_start_player_turn`.

**Qué no usa:** ni `current_turn_index`, ni `_companion_turn_index`, ni `round_number`, ni la fase. Los ajustes legítimos de índice (huida, caída, levantamiento, M-2R) no tocan el contador, así que no invalidan la espera en curso.

**Revisión de la secuencia de incrementos y capturas** (la condición que pedía ChatGPT):

- Entre la captura de una espera y su despertar no empieza ningún paso legítimo: el único que viene después es el que la propia espera lanza (`_process_next_*` / `_start_new_round`), que sube el contador **después** de la comprobación.
- Una espera duplicada ve un valor distinto (la primera ya hizo avanzar el paso) y se descarta.
- El contador sube también al entrar por una vía directa (`_skip_downed_player_turn` → `_start_enemy_turns` → `_process_next_enemy`): subidas consecutivas son inofensivas, porque las capturas se hacen después.
- `start_combat` y `end_combat` solo suben el contador si pasan su validación inicial; una llamada rechazada no invalida nada.
- Interfaz nueva (solo lectura, para tests): `get_turn_step_id()` y `stale_continuations_discarded`.

No toca reglas de combate, IA, RNG, costes, movimiento ni presentación, ni `enforced_for` / `ai_movement_for`.

---

## 2. Pruebas nuevas — `test/iam2r_continuations_test.gd`

Usa esperas reales (`SceneTreeTimer`) a propósito. Las secciones B y D comprueban además su propia **validez**: que el combate nuevo llega a su turno antes de que venza la espera (≈ 42 ms frente a 500).

| Prueba | Qué demuestra | Con parche | Sin parche |
|---|---|---|---|
| A (T4, T7) | 3 rondas con 3 enemigos y 2 compañeros: cada uno actúa una vez por ronda; cero descartes | OK | OK |
| **B (T1, T5)** | la espera del combate A vence en el turno de E1 del combate B: un solo `enemy_turn_started`, presupuesto de movimiento sin reasignar, turno abierto | OK | **FAIL** (`[E1, E1]`, movimiento 2 → 3) |
| C (T2) | tras `end_combat` no sale ningún turno ni ronda; la espera se descarta | OK | FAIL (solo la anotación del descarte) |
| D (T3) | las dos rutas de compañero: un solo `companion_turn_started` | OK | **FAIL** en las dos rutas (`[A1, A1]`) |
| E (T6a, T6b, T8) | huida, muerte del que acaba de actuar durante la espera y levantamiento de un compañero: la espera legítima **no** se descarta y el combate no se congela | OK | OK |
| F | cierre duplicado: un solo avance | OK | **FAIL** (`[E3, E3]`) |
| G (T9) | `start_combat` y `end_combat` limpian las retenciones; `wait_presentation` vuelve al soltarse | OK | OK |

Resultado: **32 OK, 0 fallos con el parche; 22 OK, 10 fallos sin él.**

**Limitación honesta de C.** Sin la guarda, C solo falla en la comprobación del contador, no en un efecto visible: una espera obsoleta que cae en un estado sin combate es inofensiva (§1.3 del informe de Fase 0). C documenta el contrato; el detector del defecto real son B, D y F.

---

## 3. Resultados comparativos (mi copia aislada, Godot 4.8 headless, 2 núcleos)

| Comprobación | Sin parche | Con parche |
|---|---|---|
| `iam2a_arena_test` con jitter (`0.05,80`), 20 ejecuciones | **9 FAIL / 11 PASS** | **20 PASS** |
| `iam2a_arena_test` con `--fixed-fps 500`, 3 ejecuciones (línea «mismas casillas») | **3 FAIL** (primera diferencia en 11) | **3 PASS** |
| `iam2a_arena_test` sin perturbar | PASS | PASS (4 descartes de esperas del combate anterior) |
| Resto de la batería `ia*` / `iam*` (46 escenas) | referencia | **mismos OK y mismos fallos** (T11) |
| Errores de script en la batería | 0 | 0 |

**Descartes durante el avance normal (T11): cero** en `ia0c`…`ia5a`, `iam1*` y `iam2b_arena`. Aparecen descartes **solo** en tests que cortan un combate con esperas pendientes: `iam2a_arena_test` (4), `iam2a_combat_test` (12, todos justo después de `COMBAT_ACTIVE → DEFEAT`), `iam2a_test` (1), `iam2b_combat_test` (5) y `iam2r` (6, provocados).

**Dos fallos presentes también sin el parche** en mi copia: `iam1a_combat_test` («el caído conserva su casilla») e `iam2b_combat_test` («sin movimiento de IA, un skipped NO gasta el aturdimiento»). Mi árbol es la base más cinco ficheros de M-2R y puede que le falten datos o ficheros que M-2R también cambió, así que no los atribuyo a nada. Con tu repositorio completo deberían salir 0 fallos: si no, avísame.

---

## 4. Lo que NO está validado

1. ~~Windows.~~ **Validado el 2026-12-18:** `run_ia_tests.ps1` con 34 pruebas en verde y `iam2a_arena_test` 20 de 20 (normal) y 5 de 5 (`--fixed-fps 500`).
2. ~~Un repositorio completo de M-2R.~~ **Resuelto:** en el repositorio completo `iam1a_combat` e `iam2b_combat` pasan; el fallo de mi copia era de árbol incompleto.
3. **Partida real con la vista (sin hacer).** No he jugado un combate con `CombatProductionScene`; el cambio no toca la presentación, pero conviene un combate normal con compañeros y una huida.
4. **Simulador con movimiento de IA activado.** Cubierto por `iam2b_test` (43 OK), no por una pasada larga del simulador con `--ai-movement=enemy`.

---

## 5. Hallazgos al margen (no corregidos; fuera de este bloque)

Aparecieron al escribir el test; ninguno depende del parche.

1. **Doble `+= 1` con cierres duplicados.** Si el mismo turno de enemigo (o compañero) se cierra dos veces mientras la primera espera pende, `current_turn_index` sube dos veces **antes** de la espera y se salta a un enemigo (en F: `[E3]`, sin `E2`). El parche evita el segundo avance del flujo, pero no ese salto. No he visto un camino de producción que cierre dos veces el mismo turno.
2. **Muerte en la ventana de espera.** `_on_character_died` corrige `current_turn_index` suponiendo que la muerte llega **antes** del `+= 1`. Si muere durante la espera el enemigo que **va a actuar a continuación** (posición igual al índice), el índice retrocede de más y actúa otra vez el que acababa de jugar (`[E1, E1]` en una versión previa de T6b). Con muertes del que ya actuó (T6b actual) es correcto. No he encontrado una vía de producción que mate a un enemigo en esa ventana (los ticks se aplican al empezar su turno).
3. **Esperas internas de `EnemyAI` y `CompanionAI`** (decisión: no ampliar ahora). Comprueban `is_in_combat()` pero no la identidad del combate. Riesgo documentado, no reproducido.
4. **`end_combat` forzado.** Hoy solo lo llaman `_check_combat_conditions()` y la escena de pruebas `combat_test.gd`; en juego normal el defecto no tiene una vía demostrada. El parche cierra el contrato igualmente.

---

## 6. Documentación (actualizada el 2026-12-18)

Ya aplicada en el repositorio y en el proyecto de Claude: `athelia_historial_spikes.md`, `athelia_referencia_sistemas.md`, `athelia_lecciones_tecnicas.md`, `estado_actual.md`, `athelia_estructura_carpetas.md` y `movimiento_m2r_informe.md`. Texto original de la propuesta:

**`athelia_historial_spikes.md`** — *M-2R: protección de continuaciones de turno.* El test `iam2a_arena_test` fallaba de forma intermitente por una espera de turno (`enemy_turn_delay`) de un combate anterior que sobrevivía a `end_combat` y actuaba sobre el combate nuevo (segundo `enemy_turn_started`, presupuesto de movimiento reasignado). Corrección en `GameLoopSystem`: contador `_turn_step_id` del paso lógico vigente, capturado por las cuatro esperas temporizadas y por el `process_frame` del turno del jugador y comprobado al despertar; una continuación obsoleta se descarta con un `print` informativo. Sin cambios en reglas, IA ni RNG. Informe: `docs/movimiento_m2r_continuaciones_informe.md`.

**`athelia_referencia_sistemas.md`** (editar en su sitio, en GameLoopSystem) — *Continuaciones de turno:* toda espera que avanza el flujo captura `_turn_step_id` y lo comprueba al despertar; `start_combat`, `end_combat`, `_start_new_round`, `_start_player_turn`, `_process_next_companion`, `_process_next_enemy` y `_end_round` abren un paso con `_begin_turn_step()`. Los índices de turno no identifican una continuación. Para tests: `get_turn_step_id()`, `stale_continuations_discarded`.

**`athelia_lecciones_tecnicas.md`** — *Una espera asíncrona sobrevive a la entidad que la creó.* Un `await create_timer` en un autoload sigue vivo tras acabar el combate y actúa sobre el siguiente; los ajustes legítimos de índice impiden usar «ronda + índice» como identidad. Capturar un contador de paso y comprobarlo al despertar. Los tests con tiempo real exponen estos fallos solo según dónde aterriza la espera: `--fixed-fps 500` o jitter los hacen reproducibles.

**`estado_actual.md`** — añadir M-2R continuaciones (hecho: parche + `iam2r_continuations_test`; pendiente: validación en Windows). Pendientes nuevos: los hallazgos 1 y 2 de §5 y la revisión de `EnemyAI` / `CompanionAI`.

**`docs/run_ia_tests.ps1`**: no necesita cambios; recoge `iam2r_continuations_test.tscn` por el patrón `ia*_test.tscn`.
