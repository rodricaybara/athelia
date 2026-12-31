# I-3, Fase 1 — Informe: reproducciones de continuaciones y cierres de turno

**Fecha:** 2026-12-31 · **Spec:** `docs/integridad_i3_fase1_spec.md` (v3) · Solo pruebas: no se ha modificado `core/`, `ui/`, `data/` ni `scenes/`, no se ha corregido nada, no hay series de combates ni `push`.

**Commit de los ficheros de la Fase 1:** `afee8e9` (sustituye, por `--amend`, a `02646f8`).

**Resumen:** ningún resultado esperado ha sido contradicho. H1–H4 quedan confirmadas ejecutando (H1 solo con un nodo superviviente). No se ha encontrado una vía de producción para H1. Un punto del criterio de aceptación no se cumple: `test_item_integration` falla (fallo ya conocido, §5).

## 1. Partida, estado inicial e inventario

- **Commit:** `HEAD` = `origin/main` (referencia local) = `4be0ed1171d0592e5edff6e08ec41f631536db25`. Desde el commit de la Fase 0 (`e7b4565`) solo cambian cuatro ficheros de `docs/`.
- **Estado inicial, con limitación:** no había consola en el PC, así que **no se obtuvo `git status` del equipo de Fernando**. Se comparó una copia de `.git/index` con `HEAD` (sin diferencias preparadas) y se listaron `core`, `test`, `data`, `scenes`, `ui`, `docs`, `localization`, `debug`, `tools`, la raíz y `Claude outputs`: ningún fichero con fecha posterior al índice. No se comprobaron borrados ni contenido byte a byte, ni `assets/`. Las pruebas se ejecutaron sobre un clon del repositorio público en ese mismo commit.
- **Relectura:** los puntos citados de la Fase 0 coinciden con el código.
- **Inventario** (`git status --porcelain --untracked-files=all` en el clon; `git diff --stat` vacío): 0 rastreados modificados; 0 ficheros fuera de `test/` y `docs/`; nuevos:
  - `test/ia_i3_test.gd`
  - `test/ia_i3_test.gd.uid`
  - `test/ia_i3_test.tscn`
  - `docs/integridad_i3_fase1_informe.md`
- **Commit:** hecho por Fernando en `main` (`02646f8` antes de anotar la validación de Windows): 4 ficheros nuevos, sin `push`. Antes del commit, `git status --porcelain` en su equipo mostraba solo esos cuatro.
- Sin `class_name` nuevo. `run_ia_tests.ps1` no se toca: recoge `ia*_test.tscn`.

## 2. Resultados por caso

V = validez; O = observado (afirmado como caracterización). Versión final: **V 42/0, O 19/0**.

| Caso | V | Observado | Esperado | Coincide |
|---|---|---|---|---|
| F-H1a, nodo antiguo desconectado | OK | La continuación de A ejecuta en B (`heavy_attack`) y cierra; el nodo nuevo ejecuta una segunda (`basic_attack`). Índice 0→2. Turnos: E1, E3 | Dos acciones, +2 | Sí |
| F-H1a, conectado | OK | 3 peticiones, 3 ejecuciones, índice 0→3. E2 y E3 pierden el turno (pasa a ronda 2). La tercera acierta (PV del jugador 50→44,54) | Solo registrar | — |
| F-H1b (1), nodo ya liberado | OK | Ninguna petición | Ninguna | Sí |
| F-H1b (2a), liberación pendiente, sin combate nuevo | OK | La corrutina **se reanuda**; `is_in_combat()` falso: 0 peticiones | Deducido | — |
| F-H1b (2b), pendiente y combate B en el mismo fotograma | OK | **1 petición**, rechazada por fase (`PLAYER_TURN_START`): 0 ejecuciones | Deducido | — |
| F-H1b (2c), **forzado**: B ya en el turno de E1 | OK | 1 petición, **ejecutada**, índice 0→1 | Deducido; no es orden de producción | — |
| F-H1c, `CompanionAI` | OK | A de A1 ejecuta `attack.light` en B; el nodo nuevo, `companion.defend`. `_companion_turn_index` 0→2. Turnos: A1, A3 | Igual que F-H1a | Sí |
| F-H2 | OK | E1 ejecuta en el turno de E2: estamina 45→30, cooldown 0→3, PV del jugador 50→39,08. Índice y paso sin cambios; el cierre se ignora con aviso | Ejecuta, paga, daña | Sí |
| F-H3a | OK | Índice 0→1→2. Turnos: E1, E3 | Sigue E3 | Sí |
| F-H3d | OK | Dos ejecuciones de E1 en el mismo turno; índice 0→2. Turnos: E1, E3 | Segunda ejecución y salto de E2 | Sí |
| F-H4, enemigos | OK | Índice 0→1→0. Turnos: E1, E1 | Repite E1 | Sí |
| F-H4, compañeros | OK | Turnos: A1, A1 | Repite A1 | Sí |

El registro completo de cada caso (paso, peticiones, ejecuciones, completadas, PV/estamina/cooldown antes y después, índices, secuencia y actor en turno) sale en las líneas `OBS` de la prueba. El «después» se anota al terminar la cadena síncrona de cada ejecución.

**Condiciones de las reproducciones** (para leerlas bien):
- `presentation_time_scale` se mantiene en 1 durante los casos (la spec §3 decía 0 tras capturar): la espera de `GameLoop` nace dentro de la reanudación de la IA y la prueba no puede intervenir entre ambas. El orden lo fijan temporizadores «marcador» de la misma duración que cada espera de IA.
- Movimiento y alcance desactivados en todos los casos; telemetría apagada; `SceneOrchestrator` desconectado. Todo se restaura al final.
- F-H2 usa el buff `guaranteed_hit` para que el daño no dependa de la tirada.
- F-H3 y F-H4 envían los cierres y peticiones desde la prueba.

## 3. Veredicto por hipótesis

- **H1 — confirmada ejecutando, condicionada a un nodo superviviente.** Las esperas de IA no distinguen el combate (F-H1a, F-H1c): dos o tres acciones en un turno y actores saltados. F-H1b (1) confirma lo que la Fase 0 deducía: un nodo ya liberado no pide nada.
  - **F-H1b (2):** una corrutina de un nodo con `queue_free()` pendiente **sí se reanuda**. Sin combate nuevo la corta `is_in_combat()`. Con B arrancado en el mismo fotograma llega a pedir, y `GameLoop` la rechaza por fase. Solo ejecuta en el orden forzado (2c).
  - **Vía real: no encontrada.** Exigiría que el combate nuevo arrancase y llegase al turno de ese bando en el mismo fotograma del fin del anterior. **Deducido:** el turno del jugador espera un frame y lo impide.
- **H2 — confirmada ejecutando.** Coste, cooldown y daño fuera de turno, sin cambio de índice. Vía de producción: no encontrada (Fase 0, por lectura).
- **H3 — confirmada ejecutando.** Doble cierre: se salta a E2 (F-H3a). Segunda petición en el mismo paso: segunda acción y salto (F-H3d). Vía de producción: no encontrada (lectura).
- **H4 — confirmada ejecutando** en enemigos y compañeros. Vía de producción: no encontrada (lectura).
- **H5 — cierta solo en parte.** Ver §4.

## 4. H5, camino de decisión y atribución

| Caso | ¿Actor que pide = `_current_acting_entity`? |
|---|---|
| F-H2 | **No** (pide E1, turno de E2) |
| F-H1a (ambas variantes), F-H1c, F-H1b 2c, F-H3d | Sí |

Comprobar solo el actor detendría F-H2 y ninguno de los demás.

**Camino en F-H2:** `decide_and_act` sin `_movement_step` → `_decide` → `AIActionRequester.begin`. V confirma que E1 no cambió de casilla. El camino con movimiento no se ha medido.

**Atribución en F-H1a conectado: fiable.** Cada espera fija su retardo al crearse y lleva su marcador; además, `decision_seq` distingue los nodos (i = 100, ii = 101, iii = 200). Orden observado: (i), (ii), (iii).

## 5. Ejecuciones

Godot 4.8 estable, Linux, sin interfaz.

| Ejecución | Resultado |
|---|---|
| `ia_i3`, una vez | V 42/0, O 19/0, 0 errores de script |
| `ia_i3`, retardos aleatorios (`-- --jitter=0.05,80`) | **20/20**, cada una V 42/0, O 19/0 |
| `ia_i3`, `--fixed-fps 500` | **3/3**, cada una V 42/0, O 19/0 |
| 2a / 2b / 2c (peticiones/ejecuciones) en las 24 | 0/0 · 1/0 · 1/1, sin variación |
| Batería `ia*` | **46/46**, 0 fallos, 0 errores de script |
| `test_range_integrity` | 10/0 |
| `test_skill_catalog_integrity` | 22/0 (17 informativos) |
| `test_item_integration` | **Falla el Test 6** y la escena no termina sola (corte a 240 s) |
| `test_spike28_armas` / `test_spike29_tecnicas` | 146/0 · 112/0 |

El fallo del Test 6 ya constaba como conocido (`spike_28.md`, `spike_29.md`, `spike_30.md`); los ficheros nuevos no lo tocan. La batería se pasó antes de un último cambio de registro en `ia_i3_test.gd` (cuándo se anota el «después»); las 24 ejecuciones de la tabla son con la versión final.

**Salida esperada en Windows** (`.\test\run_ia_tests.ps1` y, repetida, `.\test\run_ia_tests.ps1 -Solo ia_i3`): `V: 42 OK, 0 fallos | O: 19 OK, 0 fallos` e `=== IA-I3: 61 OK, 0 fallos ===`. En Depurador → Errores son **esperados** dos avisos: `combat_action_completed ignorado: actor 'iai3_e1'…` (F-H2) y `Enemy action ignored: wrong phase (PLAYER_TURN_START)` (2b). No debe haber `SCRIPT ERROR`.

**Validado por Fernando en Windows (2026-12-31):** `.\test\run_ia_tests.ps1` con las 46 escenas en 0 fallos y 0 errores de script; `ia_i3` 61/0 en la batería y repetida con `-Solo ia_i3`. En esa ejecución por consola no se comprobaron los avisos de Depurador → Errores (se vieron después, en el editor).

**Ejecución en el editor (Fernando, 2026-12-31):** `ia_i3` da `V: 42 OK, 0 fallos | O: 19 OK, 0 fallos` e `IA-I3: 61 OK, 0 fallos`, sin `SCRIPT ERROR`. **Los dos avisos esperados se vieron** en Depurador → Errores: `combat_action_completed ignorado: actor 'iai3_e1' no coincide con el enemigo en turno ('iai3_e2')` (`game_loop_system.gd:970`) y `Enemy action ignored: wrong phase (PLAYER_TURN_START)` (`game_loop_system.gd:900`).

**`test_item_integration` en Windows:** el mismo fallo del Test 6; la escena llega al final y no termina sola; el resumen es de texto fijo.

## 6. Qué dice la Fase 1 sobre la tabla G

**Todo este apartado es deducido** (ninguna opción se ha implementado ni ejecutado). Sin recomendación. «Sí» = habría impedido lo observado.

| Observado | A. La IA compara el paso | B. Actor = actor en turno | C. Fin de combate cancela esperas | Cierre idempotente por paso |
|---|---|---|---|---|
| F-H1a/c desconectado | Sí | No | Sí | En parte: siguen las dos acciones; no se salta a nadie |
| F-H1a conectado | En parte: cae (i); (ii) y (iii) son del paso de B | No | En parte: cae (i) | En parte: siguen tres acciones; no se salta a nadie |
| F-H1b 2b | Sí | Ya la rechaza la fase | Sí | No aplica |
| F-H1b 2c (forzado) | Sí | No | Sí | No |
| F-H2 | Sí | Sí | No | No |
| F-H3a | No | No | No | **Sí** |
| F-H3d | No | No | No | En parte: la segunda acción ocurre; no hay salto |
| F-H4 | No | No | No | **No** |

D (solo pruebas y documentación) y E (nada) no impiden ninguno.

- **Cierre idempotente y F-H4:** la spec la propone para H3 y H4, pero en F-H4 hay **un solo cierre**; la repetición sale del descuento del índice en `_on_character_died`. Ignorar un segundo cierre no la evita. H4 necesitaría otro cambio en el recuento de índices.
- **A y el nodo conectado:** A solo descarta (i) si el paso se guarda en la propia corrutina. Si se guarda en una variable del nodo, (ii) la sobrescribe antes de que (i) despierte.

## 7. Otros hallazgos y casos no reproducidos

**Observados, sin investigar:**
- `combat_action_completed` se emite antes de que conste el cooldown de la habilidad usada (orden visto en el log de F-H2).
- En el clon, al cargar: `Failed loading resource: res://localization/narrative_scenes.en/es.translation`.

**No reproducidos (fuera de alcance por decisión de Fernando, 2026-12-31):** **F-H3b** y **F-H3c**. Ejercitan la ruta directa `companion_action_completed` (`game_loop_system.gd:984-998`), sin emisor en `core/`, `scenes/` ni `ui/`: medirían un camino que el juego no recorre. Queda anotada como hallazgo sin reproducir; se reabre si aparece un emisor.

La Fase 2 requiere otra decisión de Fernando.
