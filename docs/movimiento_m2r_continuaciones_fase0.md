# Athelia — M-2R: corrección del ciclo de vida de las continuaciones de turno (Fase 0)

Solo lectura. No se ha modificado nada de tu repositorio, ni `data/`, ni tests, ni documentación. No hay parche en este informe: hay una propuesta descrita y un plan de pruebas.

Leyenda: **[H]** hecho comprobado (leído o medido) · **[HIP]** hipótesis, no comprobada · **[DEC]** decisión pendiente de Fernando.

---

## 0. Resumen

1. **[H]** El defecto sigue presente en M-2R. Los cinco puntos de espera de `GameLoopSystem` son idénticos a la base `9cdd551`, y `start_combat` / `end_combat` no invalidan ninguno.
2. **[H]** Medido sobre un árbol M-2R aislado (base + tus `game_loop_system.gd` y `combat_system.gd` de M-2R): con jitter, `iam2a_arena_test` falla 4 de 10 (primera diferencia en 4, 8, 8 y 13). Sin perturbar pasa 4 de 4. Es la misma firma que en la base.
3. **[H]** Un prototipo de guarda (contador de «paso de turno» capturado al crear la espera) deja `iam2a_arena_test` en 20/20 con el mismo jitter, y en 3/3 con `--fixed-fps 500` (que sin guarda falla 3/3 en M-2R).
4. **Recomendación: opción B**, en su forma mínima: **un único contador entero**, incrementado al empezar/terminar un combate y al empezar cada paso de turno, capturado en cada espera y comparado al despertar. Sin ronda ni índice, y sin reloj compartido. Detalle en §4.
5. **[H]** `iam2a_arena_test` puede volver a detectar el defecto de forma determinista con `--fixed-fps 500`. Falta además una prueba de regresión específica (§5, T1).
6. **[HIP]** No he demostrado que una partida normal pueda llegar a esta situación. El test la provoca con un `end_combat("defeat")` forzado. El contrato se rompe en código igualmente (§2.3).

---

## 1. Verificación sobre M-2R

### 1.1 Qué se ha comparado

Se ha pedido a tu equipo `core/game_loop_system.gd`, `core/combat/combat_system.gd`, `core/scene_orchestrator.gd`, `core/ai/ai_decision_runner.gd`, `core/combat/enemy_ai.gd` y `test/iam2a_arena_test.gd`, y se han comparado con la base `9cdd551`.

| Fichero | Líneas distintas respecto a la base |
|---|---|
| `scene_orchestrator.gd`, `ai_decision_runner.gd`, `enemy_ai.gd`, `iam2a_arena_test.gd` | **0** |
| `game_loop_system.gd` | 32. Ninguna toca esperas ni temporizadores |
| `combat_system.gd` | 322 (cambios M-2R). Afectan a `resolve_fall`, rescate, etc. |

**[H]** Los 32 cambios de `game_loop_system.gd` son: tres llamadas a `Combat.resolve_fall(...)` en `_on_character_died`; el nuevo `notify_combatant_stood_up` (L1024–1043); y `Combat.rescue_after_victory(PLAYER_ID, 1.0)` en lugar de `Resources.set_resource(...)`.

**[H]** Lo que M-2R sí añade y es relevante para el diseño: `notify_combatant_stood_up` modifica `_companion_turn_index` (incrementa o fija) fuera del flujo normal de avance. Es un tercer ajuste legítimo del índice (ver §2.2).

### 1.2 Inventario de esperas asíncronas (M-2R, idéntico a la base)

| # | Dónde | Espera | Qué hace al despertar | ¿Comprueba pertenencia? |
|---|---|---|---|---|
| 1 | `_on_combat_action_completed` L932 (enemigos) | `enemy_turn_delay` (0,8 s × escala) | `_process_next_enemy()` | **No** |
| 2 | `_on_combat_action_completed` L920 (compañeros) | `companion_turn_delay` (0,5 s × escala) | `_process_next_companion()` | **No** |
| 3 | `_on_companion_action_completed` L946 (compañero directo) | `companion_turn_delay` | `_process_next_companion()` | **No** |
| 4 | `_end_round` L806 | `ROUND_END_PAUSE` (0,3 s × escala) | `_start_new_round()` incondicional | **No** |
| 5 | `_start_player_turn` L690 | `process_frame` | continúa el inicio de turno del jugador | No |
| 6 | `EnemyAI._on_enemy_turn_started` | `decision_delay` | comprueba `is_inside_tree()` y `is_in_combat()` | Parcial (no distingue combates) |
| 7 | `CompanionAI._on_companion_turn_started` | `decision_delay` | igual que 6 | Parcial |
| 8 | `AIDecisionRunner._movement_step` | `wait_presentation()` | comprueba `is_in_combat()` y `is_ai_turn_of()` | Sí (por actor y turno) |
| 9 | `wait_presentation` | temporizador de tope + `process_frame` | se libera por tope o por soltar los holds | Los holds se limpian en `start_combat` y `end_combat` |

**[H]** Ningún hijo de escena posee estas esperas: son `SceneTreeTimer` del árbol. `create_timer` usa `process_always = true` por defecto, así que ni cambiar de escena, ni liberar nodos, ni pausar el árbol los cancelan. GameLoop es un autoload y la espera lo mantiene vivo.

### 1.3 Qué ocurre con ellas en cada evento de ciclo de vida

**[H] `end_combat`** (L341): pone `current_phase = ROUND_START`, `current_turn_index = 0`, `_companion_turn_index = 0`, `round_number = 0`, vacía `participants` y `turn_order`, resetea `_pending_fled` y `_pending_request_id`, y limpia los holds. **No** cancela ni invalida las esperas 1–5.

**[H] `start_combat`** (L277): reinicia los mismos campos. Tampoco invalida nada.

**[H] Qué hace una continuación obsoleta según el momento en que despierte:**
- Despierta tras `end_combat` y **sin** combate nuevo: `_process_next_enemy()` ve `turn_order` vacío y la fase `ROUND_START`; `_end_turn()` se rechaza (`transición a TURN_END rechazada`). Es inofensivo. Aparece como aviso en el log de una ejecución normal.
- Despierta **en un combate nuevo**: actúa sobre el estado del combate nuevo. Es el caso del test. `_process_next_enemy()` vuelve a emitir `enemy_turn_started` para el enemigo en curso; `Combat._begin_ai_turn` reasigna `_movement_left[actor]` (el enemigo se mueve dos veces) o `_end_turn` cierra la ronda antes de tiempo.
- Despierta en la fase `ROUND_END` de un combate nuevo: inofensivo (misma razón de transición rechazada).

**[H] Cambios de escena y reinicios.** `SceneOrchestrator._free_session_scenes()` libera escenas y HUD pero no toca `GameLoop`. `SessionReset.apply()` reinicia diálogo, buffs, party, entidades, narrativa, checkpoints y economía; **no** llama a `end_combat` ni invalida temporizadores de `GameLoop`. No es un camino de combate: se invoca solo si el estado ya es `MENU` o `CHARACTER_CREATION`.

**[H] Cargas rápidas.** `SaveSystem.save_game` rechaza guardar con `GameLoop.is_in_combat()` (D7). `load_game` no comprueba el combate. No he encontrado ningún camino de código que llame a `load_game` con un combate en marcha; sí lo hacen `ExplorationController` (quickload) y `MainMenuViewModel`, ambos fuera de combate.

**[H] Quién llama a `end_combat`:** solo `_check_combat_conditions()` (L1033, 1037, 1040, con huida, victoria y derrota) y `scenes/combat/combat_test.gd:718` (escena de pruebas). `_check_combat_conditions()` se invoca **antes** de crear el temporizador (flujo enemigo: L930 → `return` antes del `+= 1`).

### 1.4 Flujos de enemigos y de compañeros

**[H] Enemigos.** `_on_combat_action_completed` valida `_is_current_request(result)`, la fase y el actor; ejecuta `_retire_fled()`; evalúa `_check_combat_conditions()`; hace `current_turn_index += 1`; espera `enemy_turn_delay`; llama a `_process_next_enemy()`.

**[H] Compañeros.** El mismo patrón con `_companion_turn_index`, por dos rutas: `combat_action_completed` (L920) y `companion_action_completed` (L936–946). Esta segunda señal (`companion_action_completed`) no la emite ningún `.gd` de producción por emisión directa; solo `iam2a_combat_test` la emite explícitamente. **[HIP]** Quién la dispara en producción (p. ej. por `emit_signal` dinámico del runner al saltar turno) no se ha confirmado.

**[H] Un temporizador pendiente en el momento de `end_combat`** solo puede existir si el combate termina **durante** la espera, es decir, por una vía distinta a `_check_combat_conditions()` de ese mismo manejador. Eso es un `end_combat` forzado o una muerte/huida procesada por otra señal (`_on_character_died`, p. ej. un tick de recursos) durante el retardo.

---

## 2. Contrato de pertenencia

### 2.1 Enunciado

> Una continuación de turno solo puede ejecutarse si el combate y el paso de turno que la crearon siguen siendo los actuales. Si no, se descarta sin efectos (sin avanzar índices, sin emitir señales, sin reasignar presupuesto de movimiento).

### 2.2 Por qué no basta «ronda + índice»

**[H]** Hay al menos cuatro cambios legítimos de índice mientras una continuación está pendiente:
- `_retire_fled()` (L964–973) decrementa `current_turn_index` cuando el que huye está en la posición actual o antes de ella. Se ejecuta **antes** del `+= 1`, así que el índice capturado al crear la espera ya incluye el ajuste, pero una huida procesada durante la espera (señal `enemy_fled` que solo anota en `_pending_fled`) no lo cambia hasta el siguiente cierre de acción.
- `_on_character_died` (L978–1017) decrementa `_companion_turn_index` (cae un compañero) y `current_turn_index` (muere un enemigo durante `ENEMY_ACTION_RESOLVE`).
- M-2R `notify_combatant_stood_up` (L1024–1043) incrementa o fija `_companion_turn_index`.

Una guarda que compare el índice **descartaría continuaciones legítimas y congelaría el combate**. Comparar la ronda no distingue dos combates: `end_combat` pone `round_number = 0` y un combate nuevo vuelve a la ronda 1 con los mismos actores y fases. Por eso la identidad debe ser independiente de ronda e índice.

### 2.3 Casos que el contrato debe cubrir

| Caso | Con el código actual | Con contrato |
|---|---|---|
| Fin de combate con temporizador pendiente | Despierta inofensivo si no hay combate nuevo | Se descarta |
| Combate nuevo inmediato | **Actúa sobre el combate nuevo** (el defecto) | Se descarta |
| Cambio de fase o de actor durante la espera | Despierta y avanza el turno equivocado | Se descarta |
| Huida de un enemigo durante la espera | Índice ajustado legítimamente | Se ejecuta (el token no cambia) |
| Caída o levantamiento de un compañero durante la espera | Índice ajustado legítimamente | Se ejecuta |
| Transición de ronda | `_end_round` espera y llama `_start_new_round()` incondicionalmente | Se ejecuta si sigue siendo la misma ronda de ese combate; se descarta si no |
| Continuación duplicada o tardía | Se ejecuta dos veces | La primera consume el token; la segunda se descarta |
| Liberación de esperas de presentación | Los holds se limpian en `start_combat` / `end_combat` | Sin cambios (ya cumplen) |

**[H]** Las esperas de presentación (#8, #9) ya están acotadas: se liberan por tope, por limpieza de holds, y `_movement_step` comprueba `is_ai_turn_of`.

### 2.4 Riesgos residuales fuera de `GameLoop`

**[HIP]** Las esperas #6 y #7 (`decision_delay` en `EnemyAI` y `CompanionAI`) comprueban `is_in_combat()` pero no la identidad del combate. Un combate que termina y otro que empieza dentro de esa ventana (≤ `decision_delay`, mucho menor que 0,8 s) permitiría que la IA decida en un combate que no la creó. No lo he reproducido. Es una ventana más estrecha y las guarda a nivel de `AIDecisionRunner` (`is_ai_turn_of`) la mitigan en el caso del movimiento. **[DEC]** Si se quiere cerrar, la guarda sería la misma comprobación de turno vigente que hace `_movement_step`.

---

## 3. Experimentos realizados en esta Fase 0

Todos sobre un árbol aislado `/tmp/m2r` (la base más tus dos ficheros de M-2R), con Godot 4.8-stable headless, 2 núcleos. No se ha tocado tu repositorio.

| Experimento | Resultado |
|---|---|
| Importación del árbol M-2R | 0 `SCRIPT ERROR` / `Parse Error` |
| `iam2a_arena_test` sin perturbar, 4 ejecuciones | 4/4 PASS |
| Con jitter (`0.05,80`), 10 ejecuciones | **4/10 FAIL**: primera diferencia en 4, 8, 8, 13 |
| Con `--fixed-fps 500`, 3 ejecuciones, sin guarda | **3/3 FAIL**: primera diferencia en 11 |
| Prototipo de guarda (§4), jitter, 20 ejecuciones | **20/20 PASS** |
| Prototipo, sin perturbar, 3 ejecuciones | 3/3 PASS, **2 descartes** en cada una |
| Prototipo, `--fixed-fps 500`, 3 ejecuciones | 3/3 PASS en la línea «mismas casillas» |
| Otros tests con el prototipo: `ia0c`, `ia1c`, `ia2a` | 0 descartes, mismo resultado |
| `iam2a_combat_test` con y sin prototipo | Mismo recuento de FAIL (6, tiradas fallidas de combate) y 12 descartes, todos justo después de `State: COMBAT_ACTIVE → DEFEAT`, es decir, esperas que corresponden a un combate terminado |

**[H]** Importante: incluso en las ejecuciones que **pasan**, hay dos temporizadores obsoletos que despiertan (los 2 descartes sin perturbar). Pasan porque aterrizan en una fase donde su efecto es inofensivo. La aleatoriedad no está en la existencia del temporizador sino en dónde aterriza.

**Limitaciones.** El prototipo solo protege las esperas 1–3 en esta prueba; la 4 (`_end_round`) no estaba guardada en el prototipo (la guarda recomendada sí la incluye, §4). No he probado el paquete de diagnóstico de Windows contra M-2R: el fallo de Windows (6 de 12) no está medido con esta versión.

---

## 4. Comparación de soluciones

### Opción A — Guarda por generación de combate

**Qué es.** Un contador `_combat_epoch`, incrementado en `start_combat` y en `end_combat`, capturado al crear cada espera y comparado al despertar.

- *Archivos/funciones:* solo `game_loop_system.gd`: variable nueva, dos incrementos y cuatro capturas-y-comprobaciones (esperas 1–4).
- *Descartar una legítima:* ninguno. Una espera legítima nunca cruza un `start_combat` / `end_combat`.
- *Permitir una obsoleta:* **sí**. Dentro del mismo combate no detecta una continuación duplicada ni un cambio de actor o de fase. Hoy no he demostrado que exista ese caso **[HIP]**, pero el contrato lo pide expresamente.
- *Huidas y compañeros:* sin efecto (no mira índices).
- *Complejidad y regresión:* mínima.

### Opción B — Generación + validación del paso de turno esperado (recomendada)

**Qué es.** El mismo contador, pero **también** incrementado al empezar cada paso de turno (`_process_next_enemy`, `_process_next_companion`, `_start_new_round`). Cada espera captura el valor al crearse y se compara al despertar. Es lo que he probado como prototipo. Un único entero cubre combate, ronda y paso de turno.

- *Archivos/funciones:* solo `game_loop_system.gd`. Un campo; incrementos en `start_combat`, `end_combat`, `_start_new_round`, `_process_next_companion`, `_process_next_enemy`; captura-y-comprobación en las esperas de L806 (`_end_round`), L920, L932 y L946. Opcionalmente en L690 (`_start_player_turn`).
- *Descartar una legítima:* bajo. El contador solo cambia cuando **empieza** otro paso, no cuando se ajusta un índice. Huidas (`_retire_fled`), caídas y levantamientos de compañeros (M-2R) no lo tocan, y la continuación legítima sigue su curso.
- *Permitir una obsoleta:* no hay hueco conocido. Una continuación duplicada o tardía ve un valor distinto y se descarta, porque la primera ya hizo avanzar el paso.
- *Huidas y compañeros:* cubiertos (§2.3). Los dos flujos de compañeros (L920 y L946) usan la misma comprobación.
- *Complejidad y regresión:* baja. Toca cuatro puntos de espera y cinco incrementos. No cambia ninguna regla, el RNG ni el comportamiento de la IA.

**[H]** Comprobado en el prototipo: el avance normal no se descarta (0 descartes en `ia0c`, `ia1c`, `ia2a`; en `iam2a_combat_test` los 12 descartes ocurren justo tras `COMBAT_ACTIVE → DEFEAT`).

### Opción C — Avance de turno centralizado y cancelable

**Qué es.** Sustituir los `await ...timeout` por una función única `_schedule_advance(delay, kind)` que guarda el temporizador y su `Callable`, y que `end_combat`/`start_combat` cancelan (desconectando `timeout`).

- *Archivos/funciones:* `game_loop_system.gd` más cualquier test que dependa del orden de los `await`. Reescribe las cuatro esperas y los manejadores que las contienen.
- *Descartar una legítima:* depende de la implementación. Una cancelación demasiado amplia puede congelar el combate.
- *Permitir una obsoleta:* ninguna si la cancelación es completa, pero `SceneTreeTimer` no se puede cancelar: solo se desconecta, y todo lo que se haya capturado fuera sigue vivo.
- *Huidas y compañeros:* hay que revisar cada ruta; sin red de seguridad de comparación.
- *Complejidad y regresión:* **alta**. Cambia el modelo de ejecución (de `await` a callbacks), aumenta la superficie y es lo que la tarea pide evitar («sin reescribir innecesariamente»).

### Recomendación

**Opción B, en su forma mínima.** Garantiza el contrato completo (combate y paso de turno) con un único entero y sin depender de ronda ni índice, y toca solo `game_loop_system.gd`. La opción A es un subconjunto de B que no cubre duplicados ni cambios de actor dentro del combate. La opción C no aporta garantías adicionales que justifiquen reescribir el flujo, y B puede evolucionar a C más tarde si hiciera falta.

**Notas de diseño de B [DEC]:**
1. Debe guardar también `_end_round` (L806), cuyo `_start_new_round()` es hoy incondicional. El prototipo no lo protegía, y es el único punto donde una espera obsoleta puede **arrancar una ronda completa** en un combate nuevo.
2. Una continuación descartada debe registrar un `print` identificable (útil para los tests, §5), no un `push_warning`: es un camino esperado, no un error.
3. Valorar si la guarda de L690 (`await process_frame`) compensa. Es una espera de un solo fotograma: la ventana es mínima.
4. Las esperas #6 y #7 (`EnemyAI` / `CompanionAI`) quedan fuera de esta propuesta (§2.4) salvo que decidas lo contrario.

---

## 5. Plan de pruebas

Todas deben poder ejecutarse en headless con `presentation_time_scale` pequeña y sin depender de reloj de pared salvo donde se indica.

| # | Prueba | Cómo | Debe verse |
|---|---|---|---|
| **T1** | **Regresión específica**: temporizador de un combate anterior que vence durante el turno de un enemigo del combate nuevo | Fijar `enemy_turn_delay` en 0,3 s con escala 1. Combate A con un enemigo; dejar que complete una acción (queda pendiente la espera); `end_combat("defeat")`; **de inmediato** `start_combat` con combate B; llevar B hasta el turno de su enemigo y mantenerlo retenido con un hold de presentación; esperar 0,5 s | Exactamente **un** `enemy_turn_started` para ese enemigo en B; `Combat.get_movement_left(enemigo)` no reasignado; `current_phase` y `current_turn_index` sin cambio; un descarte registrado |
| T2 | Una continuación pendiente no actúa tras `end_combat` | Igual que T1 sin combate B | Sin señales nuevas; sin cambios de estado; un descarte |
| T3 | Una antigua no afecta a un combate nuevo (compañero) | T1 con una espera de compañero (`companion_turn_delay`, L920 y L946) | Un solo `companion_turn_started`; sin segundo presupuesto de movimiento |
| T4 | No se duplica `enemy_turn_started` ni `companion_turn_started` | Contar emisiones por actor y ronda en el test de arena y en una simulación | Máximo una por actor y ronda |
| T5 | No se reasigna dos veces el presupuesto de movimiento | Observar `Combat.get_movement_left` y `_begin_ai_turn` durante T1 | Una asignación por turno |
| T6 | Las huidas siguen ajustando el índice | Un enemigo huye durante la espera; combate con tres enemigos | El siguiente enemigo actúa; ninguno se salta; ninguna continuación legítima descartada (cero descartes) |
| T7 | Turnos normales de enemigos y compañeros siguen avanzando | Combate completo con party y 3 enemigos hasta victoria, y otro hasta derrota | Cero descartes en el avance normal; combate termina |
| T8 | Caída y levantamiento de compañero (M-2R) durante la espera | Compañero cae y se levanta con una espera pendiente | El turno avanza una sola vez; sin congelación |
| T9 | Las esperas de presentación siguen liberándose | `wait_presentation` con holds al empezar y terminar un combate | Se liberan; sin tareas colgadas |
| T10 | `iam2a_arena_test` detecta de nuevo el defecto | Ejecutarlo con `--fixed-fps 500` sin la guarda (falla 3/3 en M-2R) y con ella (pasa 3/3). Ejecución adicional con jitter para estrés | FAIL sin guarda; PASS con guarda |
| T11 | Banco de regresión de combate y simulador | `iam2a_combat_test`, `ia0c`, `ia1c`, `ia2a`, y el simulador con `--ai-movement=enemy --enforce-range=enemy` (20 combates) | Resultados idénticos a los previos; 0 descartes en avance normal |

**Detalle de T1 [HIP]:** el temporizador de A debe vencer **dentro** del turno de B. Con retardos de 0,3 s y 0,5 s de espera la ventana es holgada y no depende del rendimiento de la máquina. Conviene confirmar en la implementación que la prueba **falla** sin la guarda antes de darla por buena.

**Nota sobre `--fixed-fps 500`:** hace fallar el test sin guarda porque acelera el simulador y desplaza el aterrizaje del temporizador obsoleto a una fase donde sí hace daño. Es un detector útil pero indirecto; T1 es el detector directo.

---

## 6. Qué cambia respecto a la base

**[H]** Nada en las esperas. Lo único nuevo en M-2R que interactúa con ellas es `notify_combatant_stood_up`, que ajusta `_companion_turn_index` y descarta cualquier guarda basada en índice (§2.2). Ni M-1B, M-2B ni M-2R se reabren: la propuesta no modifica reglas de combate, IA, RNG, `enforced_for` ni `ai_movement_for`.

---

## 7. Decisiones pendientes

1. **[DEC]** ¿Aprobar B tal como se describe (un contador, cuatro puntos de espera, guarda también en `_end_round`)?
2. **[DEC]** ¿Incluir `await process_frame` de `_start_player_turn` (L690)? Ventana mínima.
3. **[DEC]** ¿Extender la comprobación de turno vigente a `EnemyAI` y `CompanionAI` (§2.4)? No reproducido.
4. **[DEC]** Criterio de aceptación de T10: `--fixed-fps 500` como detector, o un test dedicado con espera controlada (T1), o ambos.
5. **[DEC]** El fallo de Windows (6/12) aún no está medido con M-2R. ¿Quieres que adapte el paquete de diagnóstico a esta versión antes de implementar?

## 8. Archivos afectados (si se aprueba B)

- `core/game_loop_system.gd`: campo nuevo, cinco incrementos y cuatro capturas-y-comprobaciones.
- Un test nuevo (T1–T3, T5–T6, T8) y, si se decide, una invariante de «un único `enemy_turn_started` por actor y ronda» en `iam2a_arena_test`.
- Documentación al cierre: un párrafo en `athelia_historial_spikes.md`, estado en `athelia_referencia_sistemas.md` y la lección en `athelia_lecciones_tecnicas.md`.

No se prevén cambios en `combat_system.gd`, `scene_orchestrator.gd`, `enemy_ai.gd`, `ai_decision_runner.gd` ni en `data/`.
