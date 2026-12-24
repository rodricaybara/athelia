# Athelia — M-2C (A2): alcance exigido al protagonista (informe de cierre)

Fecha: 2026-12-23. Parte de `docs/movimiento_m2c_a2_spec.md`. **A2 cerrada.** A3 sigue pospuesto, A4 no previsto y M-2C.4 sin abrir.

## 1. Estado que queda

| Interruptor | Fichero | Valor |
|---|---|---|
| Movimiento de IA | `data/combat/movement_rules.json` | `ai_movement_for: ["enemy", "companion"]` |
| Alcance exigido | `data/combat/range_rules.json` | `enforced_for: ["player"]` |

No se ha tocado `core/`, `ui/`, la IA ni ningún otro dato.

| Commit | Contenido |
|---|---|
| `87d0cd4` | Punto de partida: spec y prompt de A2 |
| `90e9831` | `data/`: una línea en `range_rules.json` |
| `ca16561` | `test/`: seis pruebas adaptadas e `iam2c_a2_test` |

Sin `push`. Para deshacer: `git revert ca16561` y `git revert 90e9831`.

## 2. Fase 0

- La interfaz del alcance exigido funciona con el interruptor encendido. No hizo falta cambiar código de producción.
- El rechazo es `OUT_OF_RANGE` y se aplica antes de cobrar el coste. La distancia es la de Chebyshev.
- `AREA` (Lanzar piedra, alcance 3) y `MULTI_ENEMY` (Barrido): el objetivo seleccionado debe estar a alcance, y los impactos se limitan al alcance del atacante. El área no lo amplía.
- Defender no cuesta nada al activarse; convierte daño en stamina al recibirlo.
- Huir pide 20 + 10 por enemigo de stamina, se resuelve al empezar el turno siguiente del protagonista y consume la stamina si sale bien.

## 3. Pruebas adaptadas (aprobadas por Fernando)

| Prueba | Cambio | Motivo |
|---|---|---|
| `iam1c_test` | Espera `["player"]` | Comprueba los datos de producción y el valor inicial |
| `iam2b_combat_test` | Espera `["player"]` | Comprueba los datos de producción |
| `iam1c_arena_test` | Apaga el alcance dentro de la prueba; la sección F comprueba además que el ataque se acepta y gasta el turno | Prueba la conducta sin exigencia |
| `iam1b_arena_test` | Apaga el alcance dentro de la prueba | Prueba el movimiento, no el alcance |
| `iam1b_combat_test` | Igual; la sección F comprueba que el rechazo es `INSUFFICIENT_RESOURCES` | Prueba el movimiento, no el alcance |
| `test_spike29_tecnicas` | Apaga el alcance dentro de la prueba | Prueba el daño de las técnicas |

Todas restauran el valor al terminar. `iam2a_combat_test`, anotada como candidata en el informe de A1, no necesitó cambios.

Prueba nueva: `test/iam2c_a2_test` (40 comprobaciones): datos de producción, roles, rechazo fuera de alcance, ataque de la IA desde lejos, Defender, Huir con éxito y con fracaso, ausencia del aviso «todavía no limita», Lanzar piedra y diagnóstico del Barrido.

## 4. Batería

| | Windows (Fernando) | Linux |
|---|---|---|
| Sin A2 | 38 escenas de IA y 3 de integridad en verde; `test_spike29_tecnicas` 112 OK | — |
| Con A2 | 39 escenas de IA, 0 fallos y 0 errores de script; integridad 10/0, 5/0 y 22/0 (17 informativos); spike 29 112/0 | 39 escenas y 3 de integridad en verde; spikes 28, 29, 30 y 30c en verde |

Fallos ya existentes en Linux, iguales con y sin A2 y sin tocar: `ProgressionTestScene` (T17b y T18), `test_item_integration` (Test 6), un error de script en `test_ItemSystem` y varias escenas interactivas que no terminan solas.

## 5. Series de humo (Linux)

Semilla base 1000, muestreo activado, árbol limpio en una copia (base `f3589c8` más A2). En las series: 0 combates cortados, 0 `player_stuck`, 0 invariantes rotas y 0 errores de script.

Victorias por escenario en el orden `forest_ambush` / `lair_alerted` / `lair_stealth` / `weak_warriors_3` / `wolves_3`. «Sin ataque» es (Defender + esperas) / (ataques + Defender + esperas).

| Serie | Victorias | Sin ataque |
|---|---|---|
| `advance`, `all` (20 por escenario) | 16 / 19 / 20 / 20 / 20 | ~16 % (100 esperas) |
| `advance`, cadena (10) | 1 de 10 | ~16 % (10 esperas) |
| `hold`, `all` (20 por escenario) | 9 / 8 / 11 / 20 / 20 | ~85 % (1384 esperas, 0 rechazos) |
| `hold`, cadena (10) | 0 de 10 | ~75 % (128 esperas) |
| `none`, `all` (5 por escenario) | 0 / 1 / 1 / 5 / 5 | ~19 %; 1388 rechazos, máximo 100 por combate (tope 300), 347 reservas |

Los rechazos de `none` son los esperados (Q9). La inactividad de `hold` es coste de la pasividad (Q1), no un bloqueo. Las cadenas no se han comparado con una serie equivalente sin A2: con 10 cadenas no permiten concluir nada sobre equilibrio.

## 6. Validación de Fernando en partida (2026-12-23)

| Comprobación | Resultado |
|---|---|
| Botones apagados con motivo y mensaje al pulsar su tecla | OK |
| Defender y Huir siempre activos | OK |
| Línea «Movimiento» con ratón y teclado (M) | OK |
| El botón se enciende al quedar a alcance y cambia con el objetivo | OK |
| Turno sin objetivo a alcance | Solo Defender y Huir como acciones; es lo esperado |
| Barrido | OK: acierto (22 contra 51 %), golpeó a 2 de los 4 enemigos a alcance, 12 PV a cada uno. En la primera partida falló tres tiradas seguidas |
| Huida del protagonista | OK: con 2 enemigos pedía 40, tenía 57 y consumió 40 |
| Sin errores en Output ni en Depurador → Errores | OK |
| No aparece «todavía no limita» | No se fijó (cubierto por `iam2c_a2_test`) |
| Lanzar piedra | No la tiene el personaje (cubierto por `iam2c_a2_test`) |
| Compañero con arma a distancia | No probado |

## 7. Usabilidad

- **Selección automática de un objetivo lejano:** no le molesta. No se propone cambiarla.
- **Asimetría** (el protagonista necesita alcance; enemigos y compañeros no): no le molesta. Se decide en A3.

## 8. Observaciones ajenas a A2 (sin corregir)

- **`no_targets` sin stamina:** Piku (unido con F3) solo pudo usar Recuperar en dos turnos en los que quedaban enemigos, y el registro dijo `no_targets`. Por las cifras del registro, lo más probable es que no tuviera stamina para atacar; el motivo significa que no había ningún ataque entre sus opciones. No se ha verificado en una prueba.
- **Emboscada:** el Defender de la primera ronda se pierde por el aturdimiento (`staggered`).

## 9. Pendiente

- Ver en partida: un compañero con arma a distancia, Lanzar piedra y la ausencia del aviso «todavía no limita».
- A3 (`enforced_for` para todos): pospuesto desde M-2C.2a; requiere aprobación expresa.
- M-2C.4 (cierre, líneas base nuevas y documentación general): cuando Fernando lo pida.
- **Observación pendiente para M-2C.4 (sin corregir): `no_targets` sin recursos.** Aparece como motivo cuando un compañero (Piku) no tiene stamina para atacar. Falta saber si `no_targets` significa solo «no hay objetivos válidos» o también «hay objetivos pero no recursos»; la lectura del §8 no está verificada. No es causa de A2: a los compañeros no se les exige alcance.

## 10. Comprobaciones de consolidación (2026-12-24)

Hechas tras el cierre, en Linux con Godot 4.8 headless (no en Windows). No se ha modificado código ni datos.

**Cadena `advance`, A2 activada frente a desactivada.** `chain_forest_lair`, 10 cadenas, semilla 1000, muestreo activado, árbol limpio en las dos copias: `e06409b` con `enforced_for: ["player"]` y `bd08dd1` (commit solo de la copia) con `[]`.
- Las 10 claves `escenario#índice` emparejan. Coinciden el resultado (1 victoria y 9 derrotas en ambas), las rondas y el desenlace de cada paso.
- En los 16 combates coinciden el número de eventos y de movimientos, y el contenido evento a evento.
- Solo difieren campos de identificación y tiempo (`combat_id`, `elapsed_ms`, `git_commit`, `config_hash`, `enforced_for`, nombres de log).
- **Conclusión:** el 1 de 10 de las series de humo no lo causa A2. Se reproduce sin A2, evento a evento. Con 10 cadenas no es una medida de equilibrio.

**Barrido: 2 de 4 enemigos a alcance.** Es un límite de objetivos de la habilidad, no las tiradas.
- `data/skills/combat/melee/attack_sweep.tres` tiene `"max_targets": 2` y `_get_hit_targets()` (`core/combat/combat_system.gd`, desde la línea 1142) recorta la lista a ese número.
- La selección decide cuáles son esos dos, no cuántos: `_get_hit_pool()` toma los enemigos activos a alcance; va primero el seleccionado y luego el resto en el orden de turnos (`GameLoop.get_active_enemies()`).
- El Barrido hace una sola tirada por acción: si acierta, el daño va a los dos; si falla, a ninguno.
- **Observación sin corregir:** la descripción de `localization/skills.csv` dice «hasta 2 enemigos adyacentes», pero el código no comprueba adyacencia entre ellos, solo que estén al alcance del atacante. Para M-2C.4 o para una revisión de habilidades.

**Documentación.** La sección «A2» de `docs/movimiento_m2c_medidas.md` ya existía; no se ha tocado. La observación de `no_targets` sin recursos ya consta en §9.
