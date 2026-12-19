# M-2C.1a — Informe de cierre: herramientas de medición

Fecha de cierre: 2026-12-19 · Commit: `30241e0` (sobre `9cdd551`) · Estado: **cerrado**

## 1. Alcance

Herramientas de medición para M-2C (movimiento y alcance en combate). Solo se tocó `test/` y `test/tools/`. No se modificó `core/` (Combat, GameLoop, telemetría, IA), `data/`, interruptores en ficheros ni pruebas existentes. No se añadieron eventos de juego. No se ejecutó la matriz N=300 (es M-2C.1b).

Decisiones aprobadas: (Q8) el 79 % y el rango 75–90 % dejan de ser criterio; la referencia es E0 con interruptores apagados (M-2C.0: 131 victorias de 300 cadenas, 43,7 %) y cada etapa se compara con su E0 pareado, con 7 puntos como referencia práctica. (Q9) se arregla el bucle de `none` en el simulador y `none` se mantiene en E2/E3. (Q10) se amplían el simulador y `CombatReport` sin eventos nuevos. (Q11) alcances 1, 2, 4 y 8; el 2 es comparación controlada y el 4 y el 8 son comparaciones condicionadas.

## 2. Cambios por fichero

| Fichero | Cambio |
|---|---|
| `test/tools/sim_player.gd` | Contador de intentos corregido: se reinicia solo cuando cambia `GameLoop.get_turn_step_id()` (oportunidad real), no al pasar por `PLAYER_ACTION_RESOLVE`. Un rechazo incrementa el contador; tras `max_retries_per_turn` se usa el respaldo (Defender) sin crear otro ciclo. Tope `max_rejections_per_combat` que emite `stuck` (`cut_reason = "player_stuck: …"`). `retries`, `fallbacks` y `rejections` son reales. Política `kite` (spec §5.3), determinista y sin RNG, con métricas propias. |
| `test/tools/data/sim_player_policy.json` | `max_rejections_per_combat: 300`. |
| `test/tools/combat_sim_runner.gd` | `--weapon=<item_id>` (usa `Equipment.equip_item`, no fuerza nada; rechaza arma desconocida, no arma o sin habilidad compatible), `--sampling=on\|off` (por defecto off), `--allow-dirty`. Comprobación del árbol: registra commit y `git status --porcelain` completo y se niega a empezar si hay cambios sin confirmar (ignora `Claude outputs/`). `summary.json` lleva `config`; `runs.jsonl` lleva `weapon`, `sampling`, `rejections`, `hp_lost`. Un error de arma aborta la serie (código 3). |
| `test/tools/board_sampler.gd` (nuevo) | Observador de solo lectura del tablero. Cuenta turnos sin objetivo por motivo, reservas por distancia o sin acción ofensiva, e invariantes (`no_cell`, `shared_cell`). Salida a `sampling.jsonl`, nunca al `.jsonl` de eventos. |
| `test/tools/combat_metrics.gd` (nuevo) | Métricas de §5.4 a partir de eventos existentes (`move`, `action_result`, `combat_end`). Los combates cortados se informan aparte. |
| `test/tools/combat_report.gd` | Añade `m2c` por combate y en el agregado, y su sección en el informe en markdown. |
| `test/tools/bank_hero.gd`, `test/tools/data/creation_bank.json` | Héroe `herder_throw` (`choices.ranged="throw"`, jabalina). `plan()` devuelve `weapon`. El banco pasa de 10 a 11 héroes. |
| `test/iam2c1a_sim_test.gd/.tscn`, `test/iam2c1a_tools_test.gd/.tscn` (nuevos) | Pruebas de §3. |

Causa del bucle infinito de `none`: `_attempts` se reiniciaba en `PLAYER_ACTION_RESOLVE`, y un rechazo pasa por RESOLVE antes de volver a SELECT, así que los reintentos nunca se acumulaban. El identificador de paso de `GameLoop` (`get_turn_step_id`, M-2R) cambia en cada turno real y no en un rechazo, por lo que es la clave correcta de «oportunidad».

## 3. Pruebas

| Escena | Resultado |
|---|---|
| 37 escenas anteriores | verdes, 0 errores de script |
| `iam2c1a_sim` | 47 OK, 0 fallos |
| `iam2c1a_tools` | 61 OK, 0 fallos |

Cobertura de `iam2c1a_sim`: OUT_OF_RANGE incrementa el contador; el cambio de fase no lo reinicia; al superar el límite se usa el respaldo; el respaldo no crea ciclo infinito; el contador se reinicia en la oportunidad siguiente; `none` sin alcance exigido conserva su comportamiento exacto; tope de rechazos por combate; `kite` (caso conocido, mantener distancia, determinismo sin consumir RNG, objetivo más herido, caída a `advance`).

Cobertura de `iam2c1a_tools`: armas (iron_sword 1, enchanted_spear 2, herder_throw+javelin 4, hunter+shortbow 8; rechazo de objeto desconocido, armadura y consumible); muestreador sin efectos sobre estado ni RNG y detección de `no_cell`; dos series reales de 2 combates con y sin muestreo con eventos idénticos; `CombatReport` sobre datos sintéticos.

## 4. Compuerta de aceptación

| Criterio | Resultado |
|---|---|
| E0 `--scenario=all --n=50`, semilla 1000, interruptores vacíos, árbol limpio | 28 397 eventos |
| E0 `chain_forest_lair --n=60` | 17 374 eventos |
| Combates distintos frente a `9cdd551` | 0 de 250 y 0 de 117 |
| `none` + `--enforce-range=player --ai-movement=enemy,companion` | termina; 10/10 combates, 0 cortados, 0 `player_stuck`; retries, rechazos y respaldos > 0 |
| `advance`, `hold`, `kite` (`wolves_3`, n=10, reglas completas) | terminan, 10/10 victorias, 0 cortados |
| `sampling.jsonl` de `kite` | 10 registros, 0 violaciones de invariantes |

Notas de la comparación:

- Las cifras de M-2C.0 se cuentan sin la línea `combat_start` (con ella son 250 y 117 más, una por fichero).
- Para comparar hubo que ignorar `combat_id` (lleva la hora de ejecución) y ordenar las listas `conditions` de las decisiones de IA. Sin ordenarlas difieren 3 combates de 250 y 2 de 117, solo por el orden de `["vulnerable","damage_reduction"]`; puntuaciones y decisiones son idénticas. Es un no determinismo de orden en el registro de la IA, previo a esta tarea y en `core/ai`, que no se toca.
- Series de salida: `m2c1a_e0_all`, `m2c1a_e0_chain`, referencias `ref_e0_all`, `ref_e0_chain` (commit `9cdd551`), y cortas `m2c1a_none_e2`, `m2c1a_advance`, `m2c1a_hold`, `m2c1a_kite`.

## 5. Métricas de §5.4

- **Calculables con eventos existentes:** resultados y rondas; movimientos y celdas por bando y combate; primer ataque (ronda y quién); daño aplicado por ronda, melé frente a distancia, e incapacitados; reservas y `SKIPPED` por `reason_code`; combates cortados aparte.
- **Solo con muestreo:** turnos sin objetivo y su motivo; reserva por distancia frente a sin acción ofensiva; invariantes del tablero.
- **No calculables:** lo que exija eventos de juego nuevos (excluido) y la comparación pareada entre series (cada etapa frente a su E0), que queda para M-2C.1b.

## 6. Incidencias y hallazgos

1. No se encontró `docs/movimiento_m2c0_informe.md`; se usaron las cifras de M-2C.0 del prompt.
2. **Alcance 4:** ninguna técnica de ataque usa `skill.general.throw` con `requires_weapon`. `skill.attack.throw_rock` tiene su propio alcance 3 y no requiere arma. El héroe `herder_throw` con jabalina ataca a alcance 4 solo a través de `skill.attack.light`, que no tiene `weapon_skill_id` y acepta cualquier arma equipada.
3. **WRONG_WEAPON:** como `light` acepta cualquier arma, la matriz héroe × arma no produjo ningún rechazo por esa vía (0). El rechazo se verificó con objeto desconocido, armadura y consumible.
4. El arma no entra en la cabecera de los eventos sin tocar `core/`; va en `summary.json` (`config.weapon`) y `runs.jsonl`. Recomendación: ponerla también en `--label`.
5. El muestreador, además del cambio de fase, usa `combat_action_requested` y `combatant_moved`, ambos de solo lectura. Sus instantáneas de inicio y fin son aproximadas.
6. `kite` en `wolves_3` no es informativo: héroe y lobos tienen alcance 1 y cae siempre a `advance` (7,8 rondas las dos).
7. La carpeta `Claude outputs/` dentro del proyecto hizo que Godot duplicara UID y la clase global `CombatReport`. Se resolvió con `.gdignore` y excluyéndola en `.git/info/exclude`; los `.uid` regenerados de ficheros existentes se restauraron. Queda un aviso inofensivo de UID de `combat_sim_runner.tscn` por la caché de Godot (`.godot/uid_cache.bin`); se elimina borrando la caché.

## 7. Recomendaciones para M-2C.1b

- Etiquetar cada serie con el arma y usar `--sampling=on` solo en las series de medición de movimiento (en E0 debe ir apagado).
- Medir `kite` con un escenario con enemigos a distancia o un héroe con alcance ≥ 2 (por ejemplo `warrior` + `enchanted_spear`).
- Construir la comparación pareada de cada etapa con su E0.
- Opcional, tarea aparte en `core/ai`: ordenar `conditions` al escribir el registro, para eliminar el ruido de comparación.
- Decidir si el alcance 4 necesita una técnica que use `skill.general.throw`.
