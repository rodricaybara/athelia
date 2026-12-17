# Athelia — M-2: movimiento de enemigos y compañeros y activación del alcance (Fase 0, v3)

Fecha: 2026-12-16. **v3, aprobada** (visto bueno de ChatGPT y de Fernando). Sustituye a la v2. Solo lectura: no se ha modificado código ni datos. Base: commit `f6dfbdb` (M-1C).

## 0. Qué cambia respecto a la v2

La v2 ya recogía D4, A8 y D10 en su §6 y §10, pero conservaba **restos de la primera propuesta** que la contradecían, y una afirmación mía **errónea** sobre la reserva. Corregido en esta versión:

| Punto | Lo que decía la v2 | Corrección |
|---|---|---|
| §5, fila M-2A | «`CombatMovementTiming` al núcleo (A8)» | Eliminado. Se queda en la presentación; ver §6 |
| R5 | «Esperar `scaled_duration(cost)`» | Esperar a la señal real de fin de presentación, con espera cero sin vista y tope de seguridad |
| R9 | «Dependencia núcleo→UI: A8» | Se evita por diseño (§6), no se resuelve moviendo ficheros |
| §10.2 | «Un lobo a salud completa no se cura y pasa el turno; `defend` puede ganar al evaluador» | **Falso.** Auditoría real en §3: el evaluador descarta `recover` y `defend` «sin efecto» y es la **reserva** la que los ejecuta, aunque sea con efecto 0. Ver §3 |
| §9 | Turno colgado como «tarea hecha» | Ahora es la **condición de entrada E1** de M-2A, con diagnóstico y razón de no corrección documentados (§1) |
| D3 | Limitación de Mira mencionada | Documentada expresamente como provisional, con el hueco de diseño para órdenes (§5) |

## 1. Condición de entrada E1: el turno enemigo bloqueado (cumplida, sin corrección de código)

**Reproducido, causa identificada, alcance determinado.** Se hizo en la nube con Godot 4.8 sobre una copia aparte del repositorio.

- **Causa.** `enemy_turn_started` solo lo contesta un nodo `EnemyAI` (y `CompanionAI` para compañeros). En producción los crea `CombatProductionScene` (`_spawn_enemy_ai`, `_spawn_companion_ai`) cuando `SceneOrchestrator` abre la escena de combate. `iam1b_arena_test` y pruebas del mismo estilo **desconectan** los manejadores de `SceneOrchestrator` y arrancan con `GameLoop.start_combat`: sin `EnemyAI`, `GameLoop` queda en `ENEMY_ACTION_RESOLVE` esperando una respuesta que nadie da.
- **Reproducción** (mismo combate, un guerrero, 180 fotogramas):

| Montaje | Resultado |
|---|---|
| Sin manejadores de `SceneOrchestrator` y sin `EnemyAI` | `ENEMY_ACTION_RESOLVE`, ronda 1, bloqueado |
| Igual, con un `EnemyAI` | El enemigo actúa y vuelve a `PLAYER_ACTION_SELECT`, ronda 2 |
| `SceneOrchestrator` conectado (producción) | Funciona. Con un segundo `EnemyAI` propio salen dos IA y un error `ROUND_END → TURN_END` (efecto de la duplicación) |

- **¿Afecta al juego real?** No. La escena de producción y el simulador del banco crean la IA; el banco funciona. Es un efecto del montaje de las pruebas.
- **Resolución.** No requiere corrección en el combate. Hay que **documentarlo** (lección técnica) y aplicarlo en M-2: toda prueba que necesite el turno de un enemigo o compañero crea sus nodos de IA (patrón de `ia4a_test`) o usa la escena de producción.
- **Riesgo hermano.** `GameLoop` no tiene guardián de tiempo. La espera de animación que añade M-2 podría colgarlo igual si no termina; de ahí el tope de seguridad de §6.

## 2. Hallazgos en el código (resumen; detalle en la v2)

- **A1.** Un turno de IA: `GameLoop` emite `enemy_turn_started` / `companion_turn_started` → `EnemyAI` / `CompanionAI` espera `decision_delay` → `AIDecisionRunner.decide_and_act()` (snapshot → `CombatAI.decide` → petición por `AIActionRequester`). El runner es común: un solo punto de enganche.
- **A2/A3.** `Combat.request_move` es solo del protagonista (`NOT_PLAYER`, fase `PLAYER_ACTION_SELECT`). El presupuesto `_movement_left` se fija solo en `_on_player_turn_started` y `_on_turn_phase_changed` lo borra fuera del jugador. Hay que pasarlo a presupuesto por actor.
- **A4.** `get_movement_points` ya sirve para cualquier entidad registrada: lobos 3, guerreros 2, enemigo base 2, Mira 3, Piku 3 (fórmula actual).
- **A5/A6.** `CombatBoardState.reachable/path_to/move` son genéricos. La vista ya anima `combatant_moved` de cualquiera (tween por entidad); **no verificado en partida**.
- **B1.** `CombatSnapshot` no lleva posiciones ni `CombatAI` las usa, pero `get_candidates` ya filtra por alcance si el rol está sometido: con el alcance activo la IA ve solo objetivos a alcance, sin tocar snapshot ni evaluador.
- **B3.** `TargetPicker.pick` y `CombatAI.decide` consumen RNG de IA al desempatar. El planificador **no** puede llamarlos.
- **B4.** `AIActionRequester` reintenta (STALE) solo `ON_COOLDOWN`, `INSUFFICIENT_RESOURCES`, `INVALID_TARGET`, `NO_TARGET`, `DISARMED`. `OUT_OF_RANGE` se añadirá; `NO_ATTACKER_CELL` no.
- **B5.** Todas las habilidades de enemigo tienen alcance 1; no hay enemigos a distancia. Mira y Piku usan `skill.attack.light` con el arma equipada (**no verificado qué llevan**; sin arma, `unarmed_range` = 1).
- **C1–C3.** Sin ratón no se puede abrir el modo movimiento (bloqueante al exigir el alcance); falta mensaje de fallo por alcance; `SimPlayer` no se mueve y con alcance activo acabaría en `stuck`.

## 3. Auditoría de la reserva (D4) — comportamiento actual, medido

Se ejecutó en la copia aparte un combate con **el alcance exigido a enemigos y sin poder moverse** (distancia 7), con IA real, para ver qué hace hoy el turno de un enemigo sin objetivo a alcance. Casos: lobo y guerrero, con salud completa y al 50 %.

Resultado, idéntico en los cuatro casos:

| Ronda | Qué ocurre |
|---|---|
| 1 | El evaluador: «Candidatas: ninguna — Descartada (sin efecto): recover / defend — Sin acción elegible». Entra la **reserva**, que ejecuta `skill.enemy.recover` (lobo, con «+0.0 stamina, hueco 0») o `skill.enemy.defend` (guerrero) |
| 2 | Las dos están en cooldown (2 turnos): reserva sin nada → `skipped` con motivo `no_candidates` |
| 3 | Vuelve a ejecutarse la de reserva |

Lectura:
1. **La secuencia que pide ChatGPT es exactamente el comportamiento actual**: (a) si hay ataque legal, decide el evaluador; (b) si no, entra la reserva existente (defensa y recuperación); (c) solo hay `skipped` si tampoco hay reserva. **M-2 no cambia esta lógica ni añade ninguna rama que salte el turno.**
2. Matiz que corrige mi v2: la acción de reserva **no la elige el evaluador** (la descarta por «sin efecto»); la lanza la reserva. Recuperar con efecto 0 es una rareza ya existente. Se deja como está.
3. Efecto observable en M-2: un enemigo que se acerca alternará **acción de reserva / turno saltado** mientras no llegue. El guerrero mantendrá así su reducción de daño activa al llegar al contacto. No se considera un fallo; **se mide** en el banco (`turnos de reserva durante la aproximación`) y, si distorsiona, se corrige con una palanca de datos, no con código nuevo.

## 4. Contacto en el tablero: qué cambia

Primera ronda en la que alguien puede atacar (movimiento libre antes de la acción; jugador con presupuesto 3; sin bloqueos). «Avanza» = el jugador siempre se acerca; «espera» = solo se mueve cuando llega a atacar ese turno. J = golpea primero el jugador, E = el enemigo.

| Distancia | Enemigo | Arma del jugador | Avanza | Espera |
|---|---|---|---|---|
| 7 | lobo (b 3) | melé / lanza | E, ronda 1 | J, ronda 2 |
| 7 | guerrero (b 2) | melé | J, ronda 2 | J, ronda 3 |
| 9 | lobo (b 3) | melé | J, ronda 2 | J, ronda 3 |
| 9 | guerrero (b 2) | melé | J, ronda 2 | J, ronda 4 |
| cualquiera | cualquiera | arco 8 | J, ronda 1 | J, ronda 1 |

El primer golpe llega 1 a 3 rondas más tarde; el jugador que avanza contra lobos a 7 regala la ronda 1; el arco golpea siempre primero y no hay contrapartida a atacar y retirarse. La línea base del banco cambia entera (M-2C).

## 5. Arquitectura

**Idea central:** el movimiento de IA es un paso previo a la decisión, no parte del evaluador.

- Turno de IA = mover (acción libre, con su presupuesto) + una acción, como el jugador (D1).
- **Planificador** `CombatMovementPlanner`: estático, puro, determinista y **sin RNG** (desempates por distancia, id y orden de casilla). No llama a `TargetPicker` ni a `CombatAI`.
- **D2 — conoce las posibilidades reales del actor.** Recibe del núcleo, por una consulta pública de solo lectura (`Combat.get_offensive_ranges(actor_id)`), las acciones ofensivas **utilizables** del actor con su alcance (arma equipada, `range_cells` propio, bloqueos por arma, costes y cooldowns), no un alcance genérico. Reglas:
  1. Si alguna acción ofensiva utilizable ya tiene un oponente a alcance (geometría pura, `Combat.is_in_range`, independiente de que el rol esté o no sometido), **no se mueve**: no gasta movimiento acercándose a otro.
  2. Si no, se acerca al oponente vivo más cercano (D3) hasta la casilla alcanzable con menos movimiento que lo deja dentro del alcance de **alguna** acción utilizable; si no llega, a la que minimiza la distancia.
  3. Sin camino o sin presupuesto: no se mueve y no falla.
- **Después de mover**: espera de presentación (§6), **snapshot nuevo** y decisión con el estado actualizado → petición de acción. Si no hay ataque legal, actúa la lógica de §3.
- **D3 — órdenes de Mira: limitación provisional.** En v1 las órdenes no condicionan el movimiento; Mira se acerca al oponente vivo más cercano. Queda documentado que es una simplificación. Para no condicionar el diseño futuro, el planificador recibe el **objetivo de movimiento como parámetro**: en v1 lo calcula el runner con la regla del más cercano; más adelante una orden (`protect`, `attack_dangerous`) podrá sustituirlo sin tocar el planificador.
- `CombatAI`, `CombatSnapshot`, `scenario_hash` y `CombatOrders` **no se tocan**.
- **`Combat.request_move`** se generaliza: se retira `NOT_PLAYER`; la fase válida es la del turno del actor; el presupuesto se asigna por actor en `_on_enemy_turn_started` / `_on_companion_turn_started` y se limpia al acabar su turno y el combate.
- **Interruptores independientes en datos** (`data/combat/range_rules.json`): `enforced_for` (existente) y `ai_movement_for` (nuevo). Con ambas listas vacías, juego y banco salen idénticos a M-1C. Se activan por separado; el planificador usa geometría y no depende de `enforced_for`. Combinación a evitar: **alcance exigido a un rol sin movimiento para ese rol** (los enemigos quedarían quietos); lo cubre una prueba y el orden de activación de M-2C (primero movimiento, luego alcance).

## 6. Sincronización con la animación sin dependencia núcleo→UI

**No se traslada `CombatMovementTiming`.** La duración de una animación es presentación. El núcleo solo devuelve el hecho mecánico (`combatant_moved` con `cost`).

Mecanismo, en la coordinación de turnos (`GameLoop`, que ya es dueño de `presentation_delay`):
- `hold_presentation(key)` / `release_presentation(key)`: conjunto de retenciones.
- `await wait_presentation()` vuelve **de inmediato** si no hay ninguna (simulador, pruebas sin vista, sin arena). Con retenciones, espera a que se liberen todas o a un tope de seguridad (valor en datos, escalado con `presentation_delay`, 0 en simulador), lo que ocurra antes. **No depende de que una duración teórica coincida con la animación.**
- Quien presenta es el ViewModel de la arena: al recibir `combatant_moved` toma la retención; la libera cuando la vista le avisa de que el tween ha terminado (o se cancela, o la vista se oculta). La vista solo habla con su ViewModel.
- `AIDecisionRunner.decide_and_act()` pasa a ser asíncrono: tras `request_move`, `await wait_presentation()`; después, snapshot nuevo. El hecho de que `combatant_moved` se emita de forma síncrona garantiza que la retención ya existe cuando el runner la consulta.
- El bloqueo temporal del jugador de M-1B no cambia.

Pruebas: sin vista (espera cero), con vista y animación completa a escala 1 (como `iam1b_arena_test`), tween cancelado, vista oculta, retención que nunca se libera (sale por el tope), y el mismo combate en simulador y en arena con idénticas casillas y eventos.

## 7. Telemetría e identidad del banco (D10)

- **No se ignora `config_hash`.** Cada ejecución conserva su configuración e identidad; las comparaciones entre configuraciones distintas son análisis del efecto de un cambio, nunca equivalencia.
- **Hallazgo:** hoy `config_hash` (escalas de IA, perfiles y propiedades de las skills de combate) **no incluye** `range_rules.json`, `weapon_range` de las armas ni las reglas de movimiento. Activar los interruptores cambiaría el combate **sin cambiar el hash**. Propuesta: `build_config` añade una sección `rules` con esos datos (comprobar antes si `scenario_hash` ya cubre el equipo, para no duplicar).
- **Consecuencia para las compuertas.** En M-2A el `config_hash` cambia aunque el juego no (sección nueva). La compuerta «línea base sin alterar» queda definida así: **mismos eventos, mismos resultados y mismo `scenario_hash`, y `config` idéntico salvo la sección nueva con los interruptores vacíos**. Cada ejecución guarda su hash; no se «ignora» ninguno.
- **Líneas base.** Se conserva la histórica de M-1C; M-2C crea la suya.
- **Telemetría.** Los movimientos de IA se registran (actor, origen, destino, coste) como campo del turno y se **sube la versión del formato**.

## 8. Fases y condiciones

| Fase | Contenido | Compuerta |
|---|---|---|
| **E1** (cumplida) | Turno colgado diagnosticado y documentado (§1) | Registrar en la lección técnica y en el prompt de M-2A |
| **M-2A** Núcleo sin activar | `request_move` y presupuesto por actor; `get_offensive_ranges`; planificador; enganche en el runner tras `ai_movement_for`; retenciones de presentación; `config_hash` con `rules`; versión de telemetría; pruebas | Banco con interruptores vacíos: mismos eventos y resultados (§7) |
| **M-2B** Interfaz y simulador | Línea «Movimiento» clicable (ratón), botones apagados con `COMBAT_REASON_RANGE`, mensajes `OUT_OF_RANGE` / `NO_ATTACKER_CELL`, retirada del aviso informativo, `OUT_OF_RANGE` en `STALE_REASONS`, las dos políticas del `SimPlayer` (referencia: «espera hasta alcanzar») | Mismo banco; ratón y teclado equivalentes |
| **M-2C** Activación y equilibrio | Interruptores por separado (movimiento de IA → alcance del jugador → todos), banco completo N = 300 con las dos políticas, ajuste de datos, línea base nueva | Informe |

No se pasa a M-2B sin M-2A probada; no se activan reglas sin ratón y teclado funcionando.

## 9. Decisiones D1–D11 (estado final)

| # | Decisión | Estado |
|---|---|---|
| D1 | Movimiento libre + una acción | Aceptada |
| D2 | Planificador independiente, sin RNG, conoce las acciones utilizables; no se mueve si ya hay objetivo a alcance; snapshot nuevo tras mover | Aceptada (detalle en §5; ver abierta A) |
| D3 | Oponente vivo más cercano, desempate determinista; órdenes de Mira sin efecto en v1, **limitación provisional documentada** | Aceptada |
| D4 | Sin objetivo a alcance: evaluador → reserva existente → `skipped` solo si no hay reserva; **sin cambios en la lógica** | Aceptada y **auditada** (§3) |
| D5 | Interruptores independientes | Aceptada |
| D6 | Movimiento con ratón antes de activar el alcance del jugador | Aceptada y bloqueante |
| D7 | Dos políticas del `SimPlayer`; referencia «espera hasta alcanzar» | Aceptada |
| D8 | Arco 8 provisional; evaluar atacar y retirarse y la lanza | Abierta (medir en M-2C) |
| D9 | Fórmula de DES sin excepciones | Aceptada provisionalmente |
| D10 | Versionar telemetría; no ignorar `config_hash` | Aceptada (§7) |
| D11 | Huida y moral rota fuera de M-2 | Aceptada |

## 10. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Enemigos que se bloquean o rodean sin hueco | Sin camino → no se mueve; prueba con tablero lleno y cuatro enemigos |
| R2 | `_on_turn_phase_changed` borra presupuestos fuera del jugador | Presupuesto por actor; prueba de cambio de fase |
| R3 | Entidades sin casilla en el orden de turnos | `NO_ATTACKER_CELL` → reserva o `skipped`; prueba específica |
| R4 | El movimiento altera el RNG o la lógica de decisión por accidente | Planificador sin RNG; se compara el estado del RNG de IA y la numeración de decisiones antes y después; eventos de decisión idénticos con interruptores vacíos |
| R5 | Turnos de IA y animaciones desincronizados | Retenciones de presentación (§6) |
| R6 | Series no comparables | `config_hash` con `rules`; líneas base separadas (§7) |
| R7 | Una retención que nunca se libera cuelga el combate | Tope de seguridad; prueba |
| R8 | Desequilibrio del arco y de la lanza | Datos; medir en M-2C |
| R9 | Dependencia núcleo→UI | Evitada por diseño (§6) |
| R10 | `sweep` y áreas con enemigos sometidos | `_get_hit_pool` ya filtra; caso en prueba |
| R11 | Alcance exigido a un rol sin movimiento | Orden de activación y prueba (§5) |
| R12 | Reserva de aproximación (acción de reserva / turno saltado) distorsiona el banco | Medirla; palanca de datos si hace falta (§3) |

## 11. Pruebas necesarias

**M-2A**
- `request_move` de compañero y enemigo: válido, fase equivocada, ocupada, inalcanzable, sin presupuesto, sin casilla; el jugador sigue igual.
- Presupuesto por actor: se fija al empezar su turno, no se borra a mitad, se limpia al terminar turno, ronda y combate.
- Planificador (puro): ya a alcance → no se mueve (y no se acerca a otro objetivo); lejos → se acerca; empates → siempre el mismo resultado; sin camino o sin presupuesto → no se mueve y no falla; usa el alcance de lo realmente utilizable (lanza frente a espada, arma bloqueada, habilidad con `range_cells` propio); **no consume RNG**.
- `get_offensive_ranges`: solo lectura, sin efectos laterales.
- Runner con `ai_movement_for` vacío: sin consultas nuevas y comportamiento idéntico (mismos eventos de decisión y misma numeración); con el interruptor activado en la prueba: mueve, espera, snapshot nuevo, decide, pide la acción.
- Con el movimiento activado y `enforced_for` **vacío**, y con `enforced_for` activado y el movimiento **vacío**: cada interruptor por separado se comporta como se espera.
- Con ambos: un lobo a 7 camina y ataca si llega en el turno; si no llega, reserva o `skipped` (§3); un guerrero se mueve y mantiene su `defend` de reserva.
- Cuatro enemigos y un jugador en un rincón: nadie se pisa ni se bloquea para siempre.
- Repetición con la misma semilla: mismas casillas y mismos eventos.
- Presentación (§6): los cinco casos.
- Telemetría: movimientos registrados, versión de formato nueva, `config_hash` con `rules`.
- Banco con interruptores vacíos (§7).

**M-2B:** línea «Movimiento» clicable (abre y cierra el modo sin teclado); botones apagados con motivo; mensajes de `OUT_OF_RANGE` y `NO_ATTACKER_CELL`; ratón y teclado equivalentes; `SimPlayer` con las dos políticas, nunca `stuck`, ambas terminan el combate.

**M-2C:** banco completo (cinco escenarios y cadena, N = 300) con las dos políticas y los roles activados por separado. Métricas: rondas medias, **rondas hasta el primer ataque**, daño recibido por protagonista y compañeros, victorias/derrotas/huidas, **melé frente a distancia**, turnos sin alcanzar objetivo, **turnos de reserva durante la aproximación**, atacar-y-retirarse con arco y lanza.

## 12. Decisiones que siguen necesitando confirmación

- **A. Regla de destino del planificador (D2, §5 punto 2).** Propongo parar en la casilla con **menos movimiento** que deja al objetivo dentro del alcance de *alguna* acción utilizable (la de mayor alcance). Alternativa: acercarse hasta el alcance de la acción de menor alcance (más cerca, más expuesto). Para los enemigos actuales (todo alcance 1) da lo mismo; importa cuando haya enemigos a distancia o Mira lleve otra arma.
- **B. Retenciones de presentación (§6).** Confirmar el mecanismo y que el valor del tope viva en datos.
- **C. Sección `rules` de `config_hash` (§7)** y la definición de la compuerta de M-2A.
- **D. Consulta `Combat.get_offensive_ranges` (§5)** como API pública de solo lectura.
- **E. Reserva sin cambios (§3):** confirmar que se deja tal cual, incluida la rareza de «recuperar con efecto 0», y que se mide en el banco.

## 13. Criterios de cierre de la Fase 0 (los de ChatGPT) y dónde se cubren

1. El movimiento no altera la lógica de decisión ni el RNG por accidente → §5 (planificador puro sin RNG, `CombatAI` intacto), R4, pruebas de §11.
2. La sincronización funciona igual en partida y en simulador → §6 y su prueba comparada.
3. Se pueden activar movimiento y alcance por separado sin alterar la línea base con los interruptores vacíos → §5, §7, pruebas de §11.

## 14. Cierre de la Fase 0 (2026-12-16)

Visto bueno a la v3. Las cinco decisiones pendientes quedan **aceptadas**:

| | Decisión | Condiciones añadidas en la revisión |
|---|---|---|
| A | Destino: la casilla con menos movimiento que entra en el alcance de alguna acción ofensiva utilizable | El planificador no adivina qué acción preferirá la IA; eso lo decide el evaluador |
| B | Retenciones de presentación | Liberación idempotente; cancelación, ocultación o destrucción de la vista liberan; el tope garantiza que el combate continúa. **Verificado en el código** (ver abajo) que la cadena es síncrona |
| C | Sección `rules` en `config_hash` | Debe representar las **reglas mecánicas efectivas** (normalizadas, ordenadas), no el contenido bruto de ficheros |
| D | `Combat.get_offensive_ranges` | Contrato estricto de solo lectura; «utilizable» = lo que el actor puede ejecutar **ahora** (arma, bloqueos, cooldown, recursos), sin anticipar recuperaciones; sin referencias a estructuras internas |
| E | Reserva sin cambios | Medir «turnos de reserva durante la aproximación» |

Dos observaciones adicionales para el prompt de M-2A: (1) si no hay camino al enemigo más cercano, el actor **no** busca otro objetivo en v1 (se documenta y se prueba); (2) las pruebas verifican que el planificador no selecciona la acción ni sustituye a `TargetPicker`, y que tras mover se construye un snapshot nuevo.

**Verificación de la sincronía (B), hecha sobre `f6dfbdb`:** `Combat.request_move` emite `combatant_moved` al final, tras mover y descontar; `CombatArenaViewModel` se conecta con `connect` normal (no diferido) y su manejador emite `changed("moved")` en la misma llamada, que el panel traduce en `animate_move`. Por tanto el ViewModel puede tomar la retención **antes** de que `request_move` devuelva el control al runner. Dos salvedades que recoge la especificación: `animate_move` sale sin animar (sin ficha, sin camino o duración 0) y los caminos de cancelación (`_finish_animation`, `_finish_all_animations`, `clear`) no emiten `finished`; hay que notificar la liberación en todos ellos, y la sustitución de una animación por otra de la misma ficha **no** debe liberar la retención nueva.

Siguiente paso: `docs/movimiento_m2_spec.md` y `docs/movimiento_m2a_prompt.md`.
