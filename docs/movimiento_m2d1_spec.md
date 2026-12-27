# M-2D.1 — Medición pasiva de oportunidades ofensivas de los enemigos (especificación)

**Estado: revisada con los ajustes de la tercera revisión, pendiente de aprobación. No autoriza implementar ni ejecutar series.**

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

No se usa `combat_action_requested`: `GameLoop` ejecuta la acción dentro de esa señal, y el observador la recibiría después del cierre. El cierre puede llegar con el combate ya terminado, así que no se filtra por `is_in_combat()`. La captura se conecta antes de que existan los nodos de IA, como hace hoy el muestreador.

### 4.2 Identidad, asociación de eventos y cierre

- La traza numera los turnos con un contador propio. La clave es actor e identificador local.
- `GameLoop.get_turn_step_id()` se lee solo al abrir el turno y se guarda como dato. No sirve como clave al cerrar: si el combate acaba, `GameLoop` lo incrementa dentro del cierre.
- Solo hay un turno abierto. **Coincidir el actor nunca basta** para asociar un evento.

Identificadores que trae cada evento (`decision_seq` sale del contexto de IA del combate; `request_id`, de un contador de `Combat`; ambos solo crecen):

| Evento | Trae | Regla de asociación al turno abierto |
|---|---|---|
| `ai_decision_made` | actor, `decision_seq` | la primera adopta el `decision_seq`, que debe ser mayor que el último visto en ese combate; las siguientes deben coincidir |
| `combat_action_started` | actor, `decision_seq`, `request_id` | coincide `decision_seq`; su `request_id` queda anotado en el turno |
| `combat_action_failed` | actor, `request_id` | `request_id` anotado |
| `combat_action_completed` de `Combat` | actor, `request_id` | `request_id` anotado |
| `combat_action_completed` de turno saltado | actor, `request_id` o −1, `decision_seq` | `request_id` anotado o `decision_seq` coincidente |
| `combatant_moved` | actor | sin identificador: solo antes de la primera decisión. `request_move` rechaza a quien no está en su turno, así que pertenece al turno abierto |

- Lo que no cumpla su regla no se asigna: se cuenta en `eventos_sin_asociar`, con motivo (`tardio` o `ambiguo`).
- El turno se cierra una sola vez, con el primer `combat_action_completed` asociado.
- Si empieza otro turno o acaba la ejecución con uno abierto, ese turno va a X (`sin_cierre`).
- Caso conocido: si el actor cae o huye al moverse, el cierre `actor_out_after_move` sale sin decisión y con el `decision_seq` de un turno anterior. No se asocia y el turno va a X.

### 4.3 Estado inicial y estado tras mover

| | Cuándo se toma | Qué se calcula |
|---|---|---|
| **Inicial** | `enemy_turn_started`, antes de mover | G, con el tablero, los oponentes y las ofensivas de ese momento |
| **Posterior** | primer `ai_decision_made` del turno, después de mover y antes de ejecutar | F, con el tablero, los oponentes y las ofensivas de ese momento |

**Orden confirmado por lectura** (`ai_decision_runner.gd`, `combat_system.gd`): `decide_and_act` espera a `_movement_step`; `request_move` actualiza el tablero, emite `combatant_moved` y procesa la cola de recuperación; tras la espera de presentación, `_decide` emite `ai_decision_made`; después se pide la acción. Por tanto, F se toma con el movimiento terminado y el ataque sin ejecutar. Solo vale la primera decisión del turno: un reintento emite otra. La implementación lo comprueba en cada turno con la posición del actor.

Antes de comparar se construye el **estado esperado**: el inicial, con la casilla de origen del actor libre y la de destino del movimiento observado ocupada por él. Sin movimiento, es el inicial. El estado posterior se compara con el esperado, así que el desplazamiento propio no cuenta como cambio. Cada diferencia se guarda con su valor esperado y observado:

| Cambio | Campo | ¿Invalida el turno? |
|---|---|---|
| Entra o sale un oponente del conjunto legal (incluye caída, huida y vuelta) | `cambio_conjunto` | sí |
| Cambia la casilla de un oponente | `cambio_posicion` | sí |
| El actor no está en la casilla esperada, o hay más de un movimiento suyo | `cambio_posicion_actor` | sí |
| Aparece, desaparece o se mueve otro ocupante que no es el actor ni un oponente (puede alterar rutas) | `cambio_ocupacion` | sí |
| Cambian las ofensivas utilizables del actor o sus alcances | `cambio_ofensivas` | sí |
| Cambia la vida o un estado de un oponente sin sacarlo del conjunto legal | `cambio_vida_estado` | no; se informa |

Los turnos invalidados van a X y no se recalculan.

### 4.4 Comprobación de oportunidad

- `C` = casilla propia más `board.reachable(actor, presupuesto)`. Es la función real, así que hereda ocupación, coste por casilla y regla de diagonales.
- **Oponente legal:** el que devuelve `Combat.get_opponent_ids(actor)` (aplica `_is_valid_target`: no huido, con vida, dentro del combate) y además tiene casilla. No basta con vivo y del bando contrario.
- **Oportunidad legal (G):** existe casilla de `C`, ofensiva utilizable `s` y oponente legal `t` con `distancia(casilla, t) ≤ alcance(s)`.
- **Ataque posible desde donde acabó (F):** lo mismo, con el estado posterior y solo la casilla final.

Para llegar cuentan la ocupación, las diagonales y el presupuesto. Para atacar cuentan la ofensiva disponible, el objetivo legal y la distancia Chebyshev, sin ocupación ni diagonales, como en el combate real.

### 4.5 De dónde sale cada dato de B

| Dato | Momento y fuente |
|---|---|
| Aturdido, desarmado | captura inicial (`has_buff`), tras efectos y expiraciones |
| Ofensivas utilizables | captura inicial |
| Moral rota | `morale_state` de la primera `ai_decision_made` |
| Huida | `fled` del cierre asociado. No se deduce de la moral ni se consulta `is_fled` al cerrar: si el combate acaba, `Combat` ya ha vaciado esa lista |

Huir da motivo `huida`; moral rota sin huir, `moral_rota`. Si además atacó, es A.

### 4.6 Datos de auditoría

Cada registro de `turns.jsonl` permite recalcular G, F y la categoría sin volver a ejecutar:

- identificadores: turno local, `turn_step_id`, ronda, actor;
- estado inicial y posterior: casillas ocupadas, casilla del actor, presupuesto, oponentes con casilla y vida, estados, ofensivas con alcance y motivo de las no utilizables;
- para G y F: cada combinación que los cumple como (skill, oponente, número de casillas, casilla de menor coste y coste);
- entradas y salida de la réplica del planificador;
- eventos asociados (decisión, intentos, rechazos, cierre), cambios detectados, categoría y detalle.

## 5. Categorías

Exclusivas; se asigna la primera que se cumpla.

| Cód. | Categoría | Condición |
|---|---|---|
| X | Turno no evaluable | el actor llega sin vida a la captura (aunque el turno se cierre como `skipped`), no hay cierre o decisión, o un cambio de §4.3 invalida el turno. Fuera de denominadores |
| A | Ataca | algún intento resuelto como ataque, acierte o falle. Un ataque pedido y rechazado nunca es A |
| B | Bloqueo por estado o sin ofensiva | aturdido, moral rota o huida, o ninguna ofensiva utilizable |
| L | Sin oportunidad legal | G falso |
| P | Oportunidad no conservada tras mover | había una casilla alcanzable desde la que atacar y la final no permite atacar |
| D | Ataque posible desde la casilla final, sin ataque resuelto | F cierto |

P mide una oportunidad perdida en ese turno. No implica un error táctico del planificador.

**Detalle dentro de cada categoría** (campos, no categorías nuevas):

- **X:** motivo (`sin_vida`, `sin_cierre`, `sin_decision` o el cambio de §4.3).
- **B:** causa concreta. Se anota también G, como dato informativo: cuántas veces el bloqueo coincide con una ocasión geométrica.
- **L:** sea S el conjunto de casillas, libres o la propia en el estado inicial, desde las que sería legal atacar a algún oponente legal. (L1) S vacío; (L2) S no vacío, pero ninguna casilla de S es la propia ni alcanzable con presupuesto ilimitado (columnas × filas, con las mismas reglas de ocupación y diagonales); (L3) alcanzable así, pero no con el presupuesto del turno. En L3 se anota si el planificador se quedó quieto (`no_path`). El presupuesto ilimitado de L2 solo comprueba si hay ruta; no dice que el enemigo pudiera llegar en un tiempo razonable. L1 y L2 son imposibilidad geométrica en ese estado; L3, falta de presupuesto en ese turno. Ninguna es P.
- **P:** oponente elegido por el planificador, oponente que sí era atacable y si el actor se movió.
- **D:** si el actor se movió y qué reserva eligió.
- **D y P, en dos campos separados:**
  - `ataque_no_seleccionado`: había candidata de ataque y el evaluador eligió otra cosa. En P se espera siempre falso.
  - `ataque_rechazado`: se pidió un ataque y la ejecución lo rechazó, con el motivo.

  Un D con ambos campos falsos (F cierto sin candidata de ataque) es una divergencia y se investiga.

### 5.1 Objetivo, ruta y casilla

El planificador usa la misma búsqueda (`reachable`) y, si hay casilla de ataque alcanzable contra su objetivo, la elige. Por lectura de código:

- **Objetivo único:** distinguible. G cierto, ninguna casilla de `C` alcanza al oponente elegido y alguna alcanza a otro. Es la causa de P que se espera.
- **Ruta y elección de casilla:** dentro de un mismo turno **deberían ser imposibles**. Se registran como controles (`P_ruta`, `P_casilla`) que deben dar 0; si no, hay una divergencia que investigar.
- **Rodeos de varios turnos:** el planificador solo se acerca si reduce la distancia Chebyshev. Eso no es una oportunidad del turno y queda en L3.

Control de fidelidad: la traza vuelve a llamar a `CombatMovementPlanner.plan` (puro) con las mismas entradas, y su destino debe coincidir con el movimiento observado. Si `P_ruta` o `P_casilla` no dan 0, no se atribuye nada al planificador hasta comprobar que la réplica recibió las mismas entradas y condiciones que la ejecución real.

## 6. Denominadores

| Indicador | Numerador / denominador |
|---|---|
| Reparto de turnos | A, B, L, P, D sobre los turnos evaluables, es decir, sin X (suman 100 %) |
| Turnos sin ataque | B, L, P, D sobre B+L+P+D |
| Desaprovechamiento del planificador | P / (A+P+D) |
| No elección del evaluador | D / (A+D) |

Por serie, por escenario (con `all` como agregado), `chain` y `nopot`. Se dan conteos además de porcentajes. X se informa aparte, por motivo, sobre el total de turnos abiertos, junto con `eventos_sin_asociar`. Sin prueba estadística.

## 7. Límites de atribución

- «Oportunidad» es legalidad en ese turno, no conveniencia: atacar podía no ser lo mejor.
- D no es por sí mismo un fallo del evaluador: defenderse o recuperar puede ser correcto.
- P mide el efecto de una decisión de diseño documentada (v1, un solo objetivo), turno a turno. No propaga qué habría pasado después.
- L1 puede deberse al orden en que se mueven los enemigos; no se mide.
- Todos los alcances efectivos actuales son 1: no dice nada sobre armas a distancia.
- Vale para estos escenarios y esta política de jugador.

## 8. Validación

1. **Pruebas de la traza** con tableros construidos a mano: un caso por categoría y subtipo, incluido el de objetivo único, el de diagonal bloqueada, el de aturdido sin nadie a alcance, el de cierre que termina el combate, el de evento tardío de un turno anterior del mismo enemigo, el de evento ambiguo, el de desplazamiento propio que no invalida y uno por cada cambio de §4.3.
2. **Identidad activada/desactivada:** mismo commit, escenarios y semillas. Los eventos de los `.jsonl`, línea a línea, y los registros de `runs.jsonl` deben ser iguales tras quitar solo los campos volátiles (marcas de tiempo, nombres de fichero, identificadores de ejecución). La lista de campos quitados se fija comparando antes dos ejecuciones sin traza, y se declara en el informe.
3. **Sin cambios respecto a la referencia:** con la traza desactivada, los resultados deben coincidir con las series `m2d0_player_enemy_*` y `m2c1b_E3_advance_*`.
4. **Invariantes:** A+B+L+P+D+X = turnos abiertos; cada turno se cierra como mucho una vez; ningún A con G falso; ningún F cierto con G falso; `P_ruta` = `P_casilla` = 0; destino recalculado = observado.

Lo probado en mi entorno (Linux) se informará aparte de lo pendiente en Windows.

## 9. Pasos, cada uno con revisión

1. **Fase 0:** hecha, solo lectura (`docs/movimiento_m2d1_fase0.md` y revisión posterior).
2. **Traza y pruebas**, con el control de identidad a N pequeño. Commit local de Fernando (el runner rechaza el árbol sucio); sin `push`.
3. **Series** (requieren autorización aparte): «+ enemigos» y E3, `all`, `chain` y `nopot`, N=300, semilla 1000, `advance`, con traza. E2 no entra: no exige alcance a los enemigos. Como orientación, las seis series de M-2D.0 tardaron unos 96 minutos en total; el coste de la traza está sin medir.
4. **Informe** `docs/movimiento_m2d1_informe.md`.

## 10. Decisión que conviene fijar antes de ver datos

Qué valor de P haría que mereciera la pena diseñar un cambio del planificador. P / (A+P+D) de al menos 5 % en `all` o en `nopot` de «+ enemigos» o E3: se investigan alternativas. Por debajo, se documenta y se sigue con el plan actual. Es un umbral de prioridad: ni prueba estadística ni orden de cambiar la IA.
