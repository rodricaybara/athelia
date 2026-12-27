# M-2D.1 — Medición pasiva de oportunidades ofensivas de los enemigos (especificación)

**Estado: revisada tras la Fase 0 (`docs/movimiento_m2d1_fase0.md`). No autoriza implementar ni ejecutar series.**

## 1. Pregunta

En cada turno enemigo sin ataque con el alcance exigido: ¿no había ataque legal, lo impedía el estado del actor, el planificador no llevó al actor hasta él, o el actor podía atacar y no se eligió?

No responde cuánto cambiaría la tasa de victorias con otra IA. Eso requiere cambiarla (A3/A4, fuera de alcance).

## 2. Fuera de alcance

- Sin cambios en `core/`, `ui/`, `data/`, IA, reglas ni interruptores. Sin A3 ni A4.
- El movimiento del protagonista aturdido no se corrige.
- Solo enemigos. Mira no se clasifica.

## 3. Hechos del código en los que se apoya

Leídos en `50fb4c1`; la implementación empieza confirmándolos.

| Hecho | Consecuencia para la medición |
|---|---|
| `Combat` (autoload) se conecta a `enemy_turn_started` antes que los nodos de IA; en ella asigna presupuesto, aplica efectos y expira buffs | El estado al empezar el turno se lee después de eso |
| `EnemyAI` espera un temporizador (aun con escala 0) antes de decidir y mover | Un observador de la misma señal ve el tablero antes del movimiento |
| `update_morale()` corre tras esa espera | La moral se toma del evento `ai_decision_made`, no de la captura inicial |
| `request_move` solo gasta puntos de movimiento | Las acciones utilizables antes de mover lo siguen siendo después |
| El coste y el cooldown se cargan en `Skills.request_use`; los cooldowns bajan al empezar la ronda | La disponibilidad se evalúa al empezar el turno |
| Aturdido o con moral rota no se mueve; aturdido, además, su acción se cancela | Es restricción de estado, haya o no geometría |
| `_on_completed` no marca `staggered` en un turno `skipped` | El log actual no basta: hay que capturar el buff al empezar el turno |
| El planificador va solo hacia el oponente más cercano (Chebyshev, empate por id) | Puede desaprovechar un ataque contra otro |

## 4. Diseño de la observación

Fichero nuevo `test/tools/combat_turn_trace.gd`, con el patrón de `BoardSampler`. En `combat_sim_runner.gd`, opción `--turn-trace=on|off` (por defecto `off`) y salida lateral `turns.jsonl`. No escribe en los `.jsonl` de eventos.

**Garantías:** solo API pública de lectura; no emite señales ni pide movimientos o acciones; no usa RNG; no llama a `get_candidates`, `estimate_damage` ni `CombatAI` (estiman daño o anotan estado interno); las búsquedas van sobre la copia de `get_board_snapshot()`.

### 4.1 Capturas por turno enemigo

| Momento | Señal | Qué guarda |
|---|---|---|
| Antes de mover | `enemy_turn_started` | tablero, casilla, presupuesto, `staggered`, `disarmed`, oponentes, ofensivas utilizables con su alcance (`get_offensive_ranges`) y, para las no utilizables, el motivo (cooldown, coste, arma, desarme) |
| Movimiento | `combatant_moved` | destino y coste |
| Decisión | `ai_decision_made` | moral, si hubo candidata de ataque, elegida, tipo (`evaluator`, `skip`) |
| Intento y rechazo | `combat_action_started`, `combat_action_failed` | skill, objetivo, reserva, motivo |
| Cierre | `combat_action_completed` | ataque, omitido o huida |

No se usa `combat_action_requested`: `GameLoop` ejecuta la acción dentro de esa señal, y el observador la recibiría después del cierre. El cierre puede llegar con el combate ya terminado, así que no se filtra por `is_in_combat()`.

La clave del turno es actor y `GameLoop.get_turn_step_id()`. La captura se conecta antes de que existan los nodos de IA, como hace hoy el muestreador.

### 4.2 Comprobación de oportunidad

Con el tablero y los oponentes de antes de mover (si el conjunto de oponentes cambia antes de decidir, el turno se marca):

- `C` = casilla propia más `board.reachable(actor, presupuesto)`. Es la función real, así que hereda ocupación, coste por casilla y regla de diagonales.
- **Oponente legal:** el que devuelve `Combat.get_opponent_ids(actor)` (aplica `_is_valid_target`: no huido, con vida, dentro del combate) y además tiene casilla. No basta con vivo y del bando contrario.
- **Oportunidad legal (G):** existe casilla de `C`, ofensiva utilizable `s` y oponente legal `t` con `distancia(casilla, t) ≤ alcance(s)`.
- **Ataque posible desde donde acabó (F):** lo mismo, solo con la casilla final.

## 5. Categorías

Exclusivas; se asigna la primera que se cumpla. Un ataque rechazado sin otro que se resuelva queda en D si F es cierto, y en P si F es falso y G cierto.

| Cód. | Categoría | Condición |
|---|---|---|
| X | Turno no evaluable | el actor llega sin vida a la captura (aunque el turno se cierre como `skipped`) o el combate acaba sin cierre. Fuera de denominadores |
| A | Ataca | algún intento resuelto como ataque, acierte o falle. Un ataque pedido y rechazado nunca es A |
| B | Bloqueo por estado o sin ofensiva | aturdido, moral rota o huida, o ninguna ofensiva utilizable |
| L | Sin oportunidad legal | G falso |
| P | Oportunidad no aprovechada por el planificador | G cierto y F falso |
| D | Oportunidad disponible, ofensiva no elegida | F cierto y no ataca |

**Detalle dentro de cada categoría** (campos, no categorías nuevas):

- **B:** causa concreta. Se anota también G, como dato informativo: cuántas veces el bloqueo coincide con una ocasión geométrica.
- **L:** sea S el conjunto de casillas, libres o la propia, desde las que sería legal atacar a algún oponente legal. (L1) S vacío; (L2) S no vacío, pero ninguna casilla de S es la propia ni alcanzable con presupuesto ilimitado (columnas × filas, con las mismas reglas de ocupación y diagonales); (L3) alcanzable así, pero no con el presupuesto del turno. En L3 se anota si el planificador se quedó quieto (`no_path`).
- **P:** oponente elegido por el planificador, oponente que sí era atacable y si el actor se movió.
- **D:** se movió o no; reserva elegida; si hubo candidata de ataque; si un ataque pedido fue rechazado y por qué.

### 5.1 Objetivo, ruta y casilla

El planificador usa la misma búsqueda (`reachable`) y, si hay casilla de ataque alcanzable contra su objetivo, la elige. Por lectura de código:

- **Objetivo único:** distinguible. G cierto, ninguna casilla de `C` alcanza al oponente elegido y alguna alcanza a otro. Es la causa de P que se espera.
- **Ruta y elección de casilla:** dentro de un mismo turno **deberían ser imposibles**. Se registran como controles (`P_ruta`, `P_casilla`) que deben dar 0; si no, hay una divergencia que investigar.
- **Rodeos de varios turnos:** el planificador solo se acerca si reduce la distancia Chebyshev. Eso no es una oportunidad del turno y queda en L3.

Control de fidelidad: la traza vuelve a llamar a `CombatMovementPlanner.plan` (puro) con las mismas entradas, y su destino debe coincidir con el movimiento observado.

## 6. Denominadores

| Indicador | Numerador / denominador |
|---|---|
| Reparto de turnos | A, B, L, P, D sobre todos los turnos enemigos cerrados (suman 100 %) |
| Turnos sin ataque | B, L, P, D sobre B+L+P+D |
| Desaprovechamiento del planificador | P / (A+P+D) |
| No elección del evaluador | D / (A+D) |

Por serie, por escenario (con `all` como agregado), `chain` y `nopot`. Se dan conteos además de porcentajes. Sin prueba estadística.

## 7. Límites de atribución

- «Oportunidad» es legalidad en ese turno, no conveniencia: atacar podía no ser lo mejor.
- D no es por sí mismo un fallo del evaluador: defenderse o recuperar puede ser correcto.
- P mide el efecto de una decisión de diseño documentada (v1, un solo objetivo), turno a turno. No propaga qué habría pasado después.
- L1 puede deberse al orden en que se mueven los enemigos; no se mide.
- Todos los alcances efectivos actuales son 1: no dice nada sobre armas a distancia.
- Vale para estos escenarios y esta política de jugador.

## 8. Validación

1. **Pruebas de la traza** con tableros construidos a mano: un caso por categoría y subtipo, incluido el de objetivo único, el de diagonal bloqueada y el de aturdido sin nadie a alcance.
2. **Identidad activada/desactivada:** mismo commit, escenarios y semillas. Los eventos de los `.jsonl`, línea a línea, y los registros de `runs.jsonl` deben ser iguales tras quitar solo los campos volátiles (marcas de tiempo, nombres de fichero, identificadores de ejecución). La lista de campos quitados se fija comparando antes dos ejecuciones sin traza, y se declara en el informe.
3. **Sin cambios respecto a la referencia:** con la traza desactivada, los resultados deben coincidir con las series `m2d0_player_enemy_*` y `m2c1b_E3_advance_*`.
4. **Invariantes:** A+B+L+P+D = turnos cerrados; ningún A con G falso; ningún F cierto con G falso; `P_ruta` = `P_casilla` = 0; destino recalculado = observado.

Lo probado en mi entorno (Linux) se informará aparte de lo pendiente en Windows.

## 9. Pasos, cada uno con revisión

1. **Fase 0:** confirmar la sección 3 y que ningún otro oyente cambia el tablero entre la captura y el movimiento. Sin escribir código.
2. **Traza y pruebas**, con el control de identidad a N pequeño. Commit local de Fernando (el runner rechaza el árbol sucio); sin `push`.
3. **Series** (requieren autorización aparte): «+ enemigos» y E3, `all`, `chain` y `nopot`, N=300, semilla 1000, `advance`, con traza. E2 no entra: no exige alcance a los enemigos. Como orientación, las seis series de M-2D.0 tardaron unos 96 minutos en total; el coste de la traza está sin medir.
4. **Informe** `docs/movimiento_m2d1_informe.md`.

## 10. Decisión que conviene fijar antes de ver datos

Qué valor de P haría que mereciera la pena diseñar un cambio del planificador. P / (A+P+D) de al menos 5 % en `all` o en `nopot` de «+ enemigos» o E3: se investigan alternativas. Por debajo, se documenta y se sigue con el plan actual. Es un umbral de prioridad: ni prueba estadística ni orden de cambiar la IA.
