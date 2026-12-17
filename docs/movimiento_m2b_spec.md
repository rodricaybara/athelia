# Athelia — M-2B: interfaz del alcance, condiciones del movimiento de IA y simulador (especificación)

Fecha: 2026-12-17. Parte de `docs/movimiento_m2_spec.md` (§5), `docs/movimiento_m2_fase0.md` (v3) y `docs/movimiento_m2a_informe.md` (cerrada y validada). **Versión 4: las cuatro precisiones de ChatGPT contrastadas con el código real de M-2A (commit `2970078`), Q6 cerrada con evento `move` común y dos precisiones menores (reevaluación tras moverse, política `hold`). No hay prompt todavía y no se ha tocado código ni datos.** Q1 a Q6 resueltas (§9).

## 1. Alcance y criterio

M-2B hace que el alcance **se pueda exigir sin dejar al jugador a ciegas** y deja el simulador listo para medir. Sigue apagado: `enforced_for: []` y `ai_movement_for: []`.

**Criterio de cierre:** con los interruptores vacíos, el juego y el banco son idénticos a M-2A (mismos eventos, resultados, `scenario_hash` y `config_hash`), salvo lo visible de la interfaz descrito en §4. Con ellos encendidos *dentro de las pruebas*, el jugador ve por qué no puede atacar, puede moverse con el ratón, y la IA no pierde turnos por un fallo de alcance.

**Fuera de M-2B:** encender nada en datos de producción (M-2C), cambios en el planificador, órdenes de Mira, huida con movimiento, nuevas acciones de combate (salvo que §9-Q1 lo decida).

## 2. Condiciones del movimiento de IA (lo que añade el informe de M-2A)

Un actor de IA **no se mueve** si en el momento de su turno:
1. su moral es `BROKEN` (decisión de Fernando: D11 deja la huida fuera de M-2 y esto evita «acercarse y huir» en el mismo turno);
2. está aturdido (`staggered`).

**Lista cerrada.** Solo estos estados impiden mover: moral `BROKEN` y aturdido. No hay una condición genérica «no puede actuar»: que el evaluador no tenga candidatas, que falten recursos o que el actor esté desarmado **no** son incapacitación. Verificado sobre `2970078`: **aturdido** = el buff `staggered`, consultable con `Combat.has_buff(actor_id, "staggered")` (API pública); lo pone la sorpresa al empezar el combate y se consume al intentar actuar, momento en que la acción se cancela. **Moral rota** = `CombatAIState.MORALE_BROKEN`, que el runner ya lee con su `_morale_state()` (solo enemigos; los compañeros no tienen moral y devuelven `&""`). La **incapacitación de un compañero** (`Party.is_incapacitated`) ya cierra su turno con `skip_turn` en `CompanionAI` antes del paso de movimiento: no se duplica. No se conoce ningún otro estado de incapacitación; si la Fase 0 del implementador encuentra otro, lo propone sin añadirlo por su cuenta.

Matiz heredado de M-2A (desviación 5, que se mantiene): el planificador solo recibe las acciones ofensivas **utilizables ahora**. Un actor sin ninguna (sin recursos, desarmado o todo en cooldown) no tiene alcance que perseguir y devuelve `no_ranges`: no se mueve, pero **no por estar incapacitado**, sino porque no hay hacia dónde acercarse con provecho. Se documenta y se prueba por separado de BROKEN/aturdido.

Reglas de implementación:
- Se comprueba en el paso de movimiento del `AIDecisionRunner`, **antes** de `get_offensive_ranges` y del planificador, y solo si el interruptor del rol está encendido (con él apagado el runner sigue sin llamar a nada nuevo: misma garantía que M-2A).
- Usa **API pública** de `Combat`/morale/estados. Si falta una consulta pública, se añade de solo lectura (patrón de `get_offensive_ranges`), no se lee estado privado.
- No consume `decision_seq`, no emite `ai_decision_made`, no consume RNG.
- Debe quedar claro **qué hace el turno después**: el flujo existente (la IA decide como hoy: huye si está rota, pierde la acción si está aturdida). M-2B no cambia eso.
- Hoy el aturdimiento no tiene prueba propia (el informe lo deduce por lectura): la prueba de §7 la crea y, si el comportamiento real difiere de lo supuesto, **se informa antes de corregir**.

## 3. `OUT_OF_RANGE` en el reintento de la IA

`AIActionRequester.STALE_REASONS` incluye `OUT_OF_RANGE` (no `NO_ATTACKER_CELL`: es un fallo de datos, no un estado que cambie con otra elección). Efecto: si la acción elegida falla por alcance, la IA descarta esa candidata y reintenta, igual que con `ON_COOLDOWN` o `INVALID_TARGET`, en vez de perder el turno. Prueba: con `enforced_for` encendido y movimiento apagado, un enemigo fuera de alcance acaba en reserva o `skipped` **sin** error ni bucle; con ambos encendidos se acerca y ataca.
Con `enforced_for` vacío no puede aparecer `OUT_OF_RANGE`, así que el banco no cambia.

## 4. Interfaz del jugador

Toda la interfaz sigue MVVM (View → ViewModel → controlador/`Combat`), `UITokens`, `tr()` y claves en el CSV de la pantalla.

### 4.1 Línea «Movimiento» clicable (D6)
- La línea de movimiento de la barra de acciones pasa a ser **clicable**: abre y cierra el modo de movimiento con el ratón. El teclado y el comportamiento de M-1B no cambian; ratón y teclado ejecutan la **misma ruta** (misma función del controlador), no dos implementaciones.
- Mientras el modo está abierto, el clic en una casilla alcanzable mueve, como hoy con teclado y ratón sobre el tablero. Sin presupuesto o fuera de fase la línea aparece apagada con su motivo.
- Requisito de D6: **no se activa `enforced_for: ["player"]` hasta que esto esté validado.**

### 4.2 Botones de ataque fuera de alcance
- Con el alcance exigido al jugador, el botón de una acción ofensiva queda apagado cuando **no hay objetivo a alcance** (o el objetivo seleccionado está fuera), con el motivo `COMBAT_REASON_RANGE` (existe como clave de texto o se crea; el implementador lo verifica) visible en el hint, igual que los demás motivos.
- El estado lo calcula el ViewModel con la API pública ya existente (`is_in_range`, `get_targets_in_range`, `is_range_enforced`); la vista no consulta `Combat`.
- Con el alcance **no** exigido al jugador, los botones se comportan exactamente como en M-2A (el alcance se muestra pero no bloquea).
- El apagado por alcance **no** afecta a Defender ni a Huir (acciones especiales, sin objetivo). Esto es lo que permite cerrar el turno tras moverse sin alcance (§9-Q1).
- El objetivo automático y el ciclo de objetivos no cambian en M-2B (§9-Q4).

### 4.3 Mensajes de fallo
Si una solicitud llega a `Combat` y falla por `OUT_OF_RANGE` o `NO_ATTACKER_CELL` (por la ruta del teclado o una carrera), el jugador ve un mensaje localizado, no un silencio. Claves nuevas en el CSV (propuesta de nombres: `COMBAT_MSG_OUT_OF_RANGE`, `COMBAT_MSG_NO_ATTACKER_CELL`). El input vuelve a estar disponible (el flujo ya reactiva el input en fallo).

### 4.4 Aviso «todavía no limita tus ataques»
Se muestra **solo mientras el alcance no se exige al protagonista**; desaparece cuando `enforced_for` incluye `"player"`. No se borra la clave. (Propuesta mía: la alternativa de quitarlo ya perdería información útil mientras todo siga apagado.)

## 5. Simulador (`SimPlayer`)

Dos políticas de movimiento del protagonista simulado, **por datos** (`test/tools/data/sim_player_policy.json`, nuevo campo `movement_policy`), más la actual como valor por defecto:

| Política | Comportamiento |
|---|---|
| `none` (por defecto) | Como hoy: no se mueve. **El banco con esta política es idéntico a M-2A.** |
| `advance` («avanza») | Usa **el mismo criterio geométrico que la IA**: obtiene las acciones ofensivas utilizables del protagonista (`get_offensive_ranges`) y llama a `CombatMovementPlanner.plan` con los oponentes vivos. Si el planificador devuelve `in_range`, no se mueve y ataca; si devuelve `approach`, se mueve y luego ataca si ya está a alcance; en cualquier otro caso usa el fallback (`defend`). No hay noción propia de «mejor acción» ni se duplica lógica. **Tras ejecutar el movimiento, `SimPlayer` vuelve a consultar las acciones ofensivas utilizables y los objetivos disponibles: la acción se elige con el estado actualizado, sin reutilizar candidatas calculadas antes del desplazamiento.** |
| `hold` («espera hasta alcanzar», referencia principal) | **Nunca se mueve.** Mientras ningún oponente esté a alcance de alguna acción ofensiva utilizable (mismo criterio que `advance`, `get_offensive_ranges`), usa el fallback (`defend`); en cuanto alguno lo está, pasa a la selección normal de acciones. Se diferencia de `advance` solo en que no usa el planificador. |

Reglas:
- Usa el mismo `Combat.request_move` que la UI; el movimiento ocurre en `PLAYER_ACTION_SELECT` antes de la acción.
- `SimPlayer` **no consume RNG** al decidir moverse (el planificador es determinista); con `none` no llama a nada nuevo.
- La política elegida se **registra en la cabecera de telemetría como parámetro de la ejecución, fuera de `config_hash`** (es del jugador simulado, no una regla del juego), para que dos bancos con políticas distintas no se confundan (§9-Q3).
- **Todos los movimientos (IA y protagonista) se registran con un evento propio `move`** (§9-Q6), emitido desde `combatant_moved`, que **sustituye** al campo `moves` de `action_result` de M-2A. Motivo, verificado en `2970078`: el recorder cuelga `moves` del primer `action_result` del actor y excluye al protagonista de forma explícita; pero Defender y Huir del jugador salen por `defend_requested`/`flee_requested` y no generan `action_result`, así que un `moves` en `action_result` perdería justo los movimientos de un turno que acaba en Defender. `SCHEMA_VERSION` pasa de 2 a 3.
- Esto es necesario para las métricas de M-2C: «turnos sin alcanzar objetivo», «turnos de reserva durante la aproximación», atacar-y-retirarse.

## 6. Documentación y datos

- Textos nuevos en el CSV de combate (mensajes, motivo, línea de movimiento si hace falta).
- Documentar en `docs/movimiento_m2b_informe.md` (al cerrar) el comportamiento de moral rota y aturdido tal como lo muestre la prueba.
- Sin cambios en `range_rules.json`, `movement_rules.json` ni en `config_hash` (no se añaden reglas mecánicas).

## 7. Pruebas

Las que necesiten turnos de IA crean sus nodos de IA (lección E1). Los avisos de «retenciones sin soltar» de `iam2a` e `iam2a_arena` son intencionados.

**`iam2b_test`:** `STALE_REASONS` contiene `OUT_OF_RANGE` y no `NO_ATTACKER_CELL`; carga y validación de `movement_policy`; políticas del `SimPlayer` sobre un tablero real (avanza se acerca, espera no se mueve, ambas atacan al alcanzar); sin RNG.

**`iam2b_combat_test`:** moral rota → no se mueve; aturdido → no se mueve; sano → sí; con interruptor apagado no se consulta nada nuevo (contadores, como M-2A); `OUT_OF_RANGE` con reintento y sin bucle; movimiento apagado + alcance encendido: reserva/`skipped` sin error; ambos encendidos: se acerca y ataca; todo movimiento (IA y protagonista) genera un evento `move` (también cuando el turno acaba en Defender), `action_result` ya no lleva `moves` y `SCHEMA_VERSION` = 3; se adapta el bloque de `iam2a_combat_test` que comprobaba `moves` en `action_result` (líneas ~775-786); con política `none` el flujo es idéntico a M-2A.

**`iam2b_arena_test`:** clic en la línea abre y cierra el modo; ratón y teclado producen **el mismo** resultado (misma casilla, mismo presupuesto, mismo evento); línea apagada sin presupuesto o fuera de fase; con alcance exigido el botón ofensivo se apaga con `COMBAT_REASON_RANGE` y Defender/Huir siguen activos; con alcance no exigido el botón se comporta como en M-2A; mensaje al fallar por `OUT_OF_RANGE`/`NO_ATTACKER_CELL`; aviso visible solo sin alcance exigido; el bloqueo temporal de M-1B se conserva.

## 8. Compuerta

1. 27 pruebas de IA de M-2A en verde (`iam1b_combat_test` ya con `NOT_ENABLED`), más las tres nuevas, `test_range_integrity`, `test_skill_catalog_integrity`, `test_movement_rules`.
2. Banco (`--scenario=all --n=50`, semilla 1000, y `chain_forest_lair` N = 60) con política `none` e interruptores vacíos: mismos eventos y resultados, mismo `scenario_hash`, mismo `config_hash` y misma configuración mecánica (`config` idéntico, incluida `rules`). **Única diferencia permitida en la cabecera: el campo nuevo `movement_policy: "none"`** y `schema_version` 3 (documentado). Se adjunta la diferencia completa de `combat_start`, como en M-2A.
3. Una ejecución corta con `advance` y otra con `hold` (con alcance exigido y movimiento de IA activados **solo en la prueba o por argumento**, no en datos) que terminen sin bucles, sin errores y con `moves` registrados. No se compara contra ninguna base: M-2C crea la nueva.
4. Validación de Fernando en partida real: combate normal igual que antes salvo la línea clicable; comprobación manual con los interruptores encendidos temporalmente en local (lista que dará el informe).

Se **para** y se espera la validación antes de M-2C.

## 9. Decisiones

**Cerradas con ChatGPT (2026-12-17):** Q1 = opción A; Q2 aceptada con la lista cerrada de §2; Q3, Q4 y Q5 aceptadas como se proponen. Q6 resuelta con la modificación mínima tras contrastar el código (ver abajo). Métrica nueva para M-2C: turnos en que el protagonista usa Defender durante la espera; el implementador de M-2B verifica si hoy es observable en la telemetría (no genera `action_result`) y, si no, la deriva del resumen del simulador sin añadir eventos que rompan la identidad del banco `none`.

Texto original de las preguntas:

**Q1 — Cómo se pasa el turno tras moverse sin alcance.** Hoy (verificado en `f6dfbdb`) no existe una acción «pasar»: las únicas formas de cerrar el turno sin atacar son **Defender** y **Huir**, ambas especiales, sin objetivo y sin cooldown (Defender activa la defensa del turno y cede el turno). Con alcance exigido, «acercarse y no poder atacar» se resuelve con Defender.
- *Opción A (propuesta):* Defender hace de «esperar»; no se añade acción. Sin cambios de datos. Defender no es una espera neutra: aplica sus efectos y costes normales (en los datos actuales, sin cooldown ni coste de recurso). Si M-2C muestra que «moverse y defenderse» es una ventaja excesiva, se estudia una acción de espera específica; no se asume de antemano que sea gratis ni abusiva.
- *Opción B:* acción nueva «Pasar/Esperar» sin efecto. Más claro para el jugador, pero añade una acción a loadout, UI, IA, SimPlayer y datos, y rompe el «nada nuevo» de M-2B.
- *Opción C:* A y, si M-2C muestra abuso, B más adelante.

**Q2 — Aturdido y moral rota: ¿solo «no se mueve» o también otra regla?** La spec fija «no se mueve»; la decisión de qué hace el turno sigue como hoy.

**Q3 — Dónde se registra la política del jugador simulado.** Propuesta: cabecera, fuera de `config_hash`. Alternativa: dentro de `rules`. Mi criterio: `rules` son reglas del juego; la política es del experimento.

**Q4 — Objetivo automático con alcance exigido.** Propuesta: sin cambios en M-2B (el botón se apaga con motivo). Alternativa: que el objetivo automático prefiera los que están a alcance. Mejora la usabilidad, pero cambia la selección y conviene medirla antes.

**Q5 — Aviso «todavía no limita».** Propuesta: visible solo sin alcance exigido (§4.4). Alternativa: eliminarlo ya.

**Q6 — Dónde se registra el movimiento. Resuelta (acuerdo con ChatGPT).** Verificado en `2970078`: `SCHEMA_VERSION = 2`; `moves` solo existe como campo de `action_result` de actores de IA; el protagonista está excluido a propósito en el recorder; Defender del jugador no emite `combat_action_completed`.
- **Decisión: evento `move` común** para IA y protagonista (`actor_id`, `from`, `to`, `cost`), emitido desde `combatant_moved`; retira `moves` de `action_result`. El movimiento es un hecho independiente de la acción que venga después, y M-2C podrá analizarlo sin depender de cómo acabó el turno. `SCHEMA_VERSION` 3.
- **Coste real (revisado):** un manejador en `combat_telemetry_recorder.gd` (el actual `_on_combatant_moved` y el diccionario `_moves`, unas diez líneas) y un bloque de `iam2a_combat_test`. No quedan bancos con movimiento de IA grabados que se vuelvan incomparables: está apagado en todos. Mi propuesta intermedia («solo el protagonista») sobrestimaba ese coste.
- *Descartada:* que Defender/Huir generen `action_result` (añadiría eventos al banco `none`).
- Con política `none` el protagonista del simulador no se mueve y la IA tampoco (interruptores vacíos), así que no aparece ningún evento `move`: el banco `none` solo cambia en `schema_version` y `movement_policy`.

## 10. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | La interfaz cambia el comportamiento con los interruptores apagados | Prueba de arena «alcance no exigido = M-2A» y compuerta de banco |
| R2 | Ratón y teclado divergen | Misma función en el controlador; prueba de equivalencia |
| R3 | Botón apagado por alcance deja al jugador sin acción | Defender y Huir exentos (Q1); prueba |
| R4 | El aturdido se comporta distinto de lo supuesto | La prueba lo fija primero; si difiere, se informa antes de corregir |
| R5 | `OUT_OF_RANGE` en `STALE_REASONS` crea un bucle de reintentos | Prueba de reserva/`skipped` con alcance exigido y movimiento apagado |
| R6 | La política del simulador contamina el banco base | `none` por defecto, idéntica a M-2A; política fuera del hash y registrada en cabecera |
| R7 | Se enciende `enforced_for` para el jugador sin tener la línea clicable (D6) | Compuerta de M-2B y orden de activación de M-2C |
| R8 | Mensajes y claves nuevas sin localizar | Claves en el CSV y revisión de `tr()` |
