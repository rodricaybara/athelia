# Athelia — M-2R, Parte 2: especificación v3 (A + b)

Fecha: 2026-12-17. **Versión 3, con las cuatro precisiones de la revisión de la v2 (cadáveres anteriores, consumo único, orden de la caída, atomicidad de la solicitud). Pendiente de aprobación. No autoriza cambios de código.**
Parte de `docs/movimiento_m2r_auditoria.md`. Referencias de fichero y línea del commit auditado, `9cdd551`.

## 1. Alcance

Dos cambios de regla y su validación:
- **R-1 (A):** un caído libera su casilla.
- **R-2 (b):** un aturdido pierde su siguiente oportunidad de actuar, también si es Defender o Huir.

Fuera de alcance: el planificador (opción B), el movimiento de la IA aturdida (§3.3), encender `enforced_for` o `ai_movement_for`, equilibrio, acciones nuevas de curación o resurrección, M-2C.

## 2. R-1: caídos

### 2.1 Estados recuperables y terminales

Liberar la casilla y poder levantarse son cosas distintas. La primera vale para todos; la segunda, no.

| Estado | Cómo lo conoce hoy el código | ¿Libera casilla? | ¿Puede levantarse en este combate o entrar en la cola? |
|---|---|:-:|:-:|
| Protagonista caído (último esfuerzo) | PV ≤ 0, `GameLoop._is_player_incapacitated` | Sí | **Sí** |
| Compañero incapacitado, sigue en el grupo | `Party.is_incapacitated(id)` | Sí | **Sí** |
| Enemigo abatido | `GameLoop._on_character_died` lo borra de `participants` y de `turn_order` | Sí | **No. Terminal** |
| Huido, de cualquier bando | `Combat.is_fled(id)` | Sí (ya hoy) | **No. Terminal** |
| Cualquiera, con el combate acabado | fuera de `COMBAT_ACTIVE` | — | **No** |

La comprobación es por lista blanca: solo los dos primeros son recuperables. Un estado nuevo en el futuro será terminal mientras no se añada expresamente.

### 2.2 Caída y recolocación

| # | Regla |
|---|---|
| C1 | Al caer, el combatiente pierde su casilla. `Combat` recuerda cuál era (casilla de caída). |
| C2 | La casilla de caída es transitable y destino válido para cualquiera, incluidos refuerzos y compañeros que se unen. |
| C3 | Al levantarse, ocupa su casilla de caída si está libre; si no, la libre más cercana de todo el tablero (Chebyshev; después menor `y`, después menor `x`). |
| C4 | Levantarse es una única operación lógica: comprobar que es recuperable, asignar casilla, dar PV y salir del estado de caído. O se hace todo o no se hace nada. En ningún momento hay un vivo sin casilla. |

`CombatBoardState` no cambia: sigue sin saber qué es un caído.

### 2.3 Solicitud y recuperación comprometida

Hay dos entradas distintas a la misma operación C4.

| | **Solicitud de recuperación** | **Recuperación comprometida** |
|---|---|---|
| Qué es | Un objeto o una habilidad que alguien intenta usar para levantar a un caído | Un efecto de recuperación que ya se ha generado legítimamente, con su coste ya resuelto |
| Si hay casilla | Se gasta el recurso y se aplica C4 | Se aplica C4 |
| Si no hay casilla | **Se rechaza. No se gasta nada y no se encola nada.** El jugador puede volver a intentarlo | **Se encola** con los PV solicitados |
| Si el objetivo es terminal | Se rechaza, sin gastar nada | Se descarta, sin encolar |

Orden interno de una solicitud:

1. Comprobar que el objetivo es recuperable.
2. Comprobar que existe una casilla válida.
3. Aceptar la solicitud.
4. Resolver el coste del objeto o la habilidad.
5. Ejecutar la recuperación (C3 y C4).

Si falla 1 o 2, se rechaza sin gastar nada. Si falla 4, no se levanta a nadie ni se encola nada. Una solicitud rechazada no se convierte nunca en comprometida.

**Invariante:** entre la comprobación de 2 y la ocupación en 5, ninguna otra operación puede quedarse con esa casilla. No puede darse «recurso gastado y casilla perdida». La Fase 0 confirma con el código real si basta con que la secuencia sea síncrona, incluidos los listeners de las señales que emita el paso 4; si no basta, la casilla se reserva en el paso 3.

Hoy no hay en producción ningún camino normal que levante a alguien a mitad de combate (auditoría §2.1, pregunta 4): esto es un contrato que se prueba con escenas construidas. No se añade ningún objeto ni habilidad nuevos.

### 2.4 Punto de entrada

`CombatSystem` ofrece la operación pública (nombres orientativos: `request_stand_up` para solicitudes, `commit_stand_up` para recuperaciones comprometidas). Ningún sistema da PV a un caído en combate por otro camino.

Salir del estado de caído, dentro de C4, incluye:
- **Compañero:** salir de la lista de incapacitados de `Party`. Al volver a `get_active_members()` cambia la lista que recorre `_companion_turn_index`; el índice se corrige igual que ya se corrige al caer (IA-4c), de forma que **nadie actúe dos veces ni pierda su turno**. La corrección la hace `GameLoop`, que es el dueño del índice.
- **Protagonista:** limpiar `flag.player_downed` y rearmar `GameLoop._player_downed_announced`. Sin esto, si volviera a caer en el mismo combate, su segundo último esfuerzo no se anunciaría.

**Excepción:** `GameLoop._rescue_player_if_down` (:1106) da 1 PV tras la victoria, inmediatamente antes de `end_combat`. No pasa por C3 ni por la cola: el combate ya está decidido y el rescate no puede quedar bloqueado por el tablero.

### 2.5 Cola de recuperación

| # | Regla |
|---|---|
| Q1 | Orden FIFO por momento de entrada. |
| Q2 | Una entrada por combatiente. Una segunda recuperación comprometida para alguien que ya está en cola no crea otra entrada ni cambia su posición; se conserva el mayor de los dos valores de PV. |
| Q3 | Se procesa cuando se libera una casilla: caída, huida (`_apply_flee`, :1320) o movimiento terminado con éxito (`request_move`, :1431). Sin temporizadores ni sondeo por frame. |
| Q4 | Se procesa **después** de que la operación que libera la casilla haya dejado el tablero coherente, nunca en medio. |
| Q5 | Se toma el primero, se le aplica C4 (casilla y PV juntos) y se sigue con el siguiente mientras haya casillas libres y entradas. Sin casillas libres, se para. |
| Q6 | **Sin reentradas.** Si durante el procesamiento se libera otra casilla o se emite un evento que volvería a dispararlo, se anota y lo atiende el mismo bucle. La entrada se retira de la cola antes de emitir nada sobre ese combatiente. |
| Q7 | Una entrada cuyo combatiente ya está en pie o ha pasado a un estado terminal se descarta sin aplicar PV. |
| Q8 | Una caída sigue siempre la secuencia de abajo, completa y en ese orden. |
| Q9 | El fin del combate vacía la cola y las casillas de caída. Lo que no se llegó a aplicar se pierde; después valen las reglas de fin de combate de siempre. |

**Secuencia de una caída (Q8)**, igual para protagonista, compañero y enemigo:

1. Identificar al combatiente que cae.
2. Registrar su casilla de caída.
3. Actualizar su estado: incapacitado o terminal.
4. Liberar su casilla.
5. Procesar la cola de recuperación.
6. Evaluar victoria o derrota.

La evaluación del resultado nunca ve un estado intermedio en el que la casilla ya está libre pero falta procesar una recuperación que podría cambiarlo. Caso crítico: cae el último aliado en pie con un compañero en cola; el compañero se levanta y no hay derrota.

El orden debe estar garantizado por una llamada explícita. **No puede depender del orden en que estén conectados los listeners de `character_died`** (hoy escuchan esa señal tanto `CombatSystem` como `GameLoop`, y es `GameLoop` quien evalúa el resultado).

### 2.6 Presentación

| # | Regla |
|---|---|
| V1 | Con un vivo en la casilla, **no se dibuja ningún cadáver de esa casilla**, y ninguno recibe ratón (ni clic ni hover). |
| V2 | Con la casilla vacía, se dibuja **únicamente el último combatiente que cayó en ella y siga caído**. |
| V3 | Los demás caídos de esa casilla están ocultos mientras haya uno posterior que siga caído. Si ese se levanta, pasa a mostrarse el anterior. Ejemplo: cae A en (5,5), después cae B en (5,5); se ve B. B se levanta y se va; se ve A. |
| V4 | Si el que se muestra se levanta, deja de ser cadáver y se dibuja vivo en la casilla que le asigne C3, no en la copia antigua de su ficha. |
| V5 | La visibilidad se deriva en el ViewModel y llega a la vista por `changed(reason)`; la vista no consulta a `Combat`. |

## 3. R-2: aturdimiento

### 3.1 Reglas

| Estando aturdido | Resultado | ¿Cambia respecto a hoy? |
|---|---|:-:|
| Ataque o habilidad | Se cancela y consume el aturdimiento | No |
| **Defender**, protagonista | Se cancela, la defensa no se activa, consume, termina el turno, línea `LOG_STAGGERED` | **Sí** |
| **Huir**, protagonista | No se llama a `attempt_escape`; no se crea huida pendiente; no se descuenta aguante; no se activa ningún efecto de escape ni defensivo; consume; termina el turno; línea `LOG_STAGGERED` | **Sí** |
| Defender, recuperar o huir de la IA | Se cancela y consume | No |
| `skipped` de IA, movimiento encendido | Consume | No |
| `skipped` de IA, movimiento apagado | Consume | **Sí** |
| Poción u objeto que no acaba el turno | Permitido, no consume | No |

### 3.2 Responsabilidad única

- **`CombatSystem` es el único que comprueba y consume `staggered`.** Una sola función, llamada desde la ruta de habilidades, Defender, Huir y el cierre de un turno `skipped`.
- `PlayerCombatController`, la IA, `GameLoop` y la interfaz solo solicitan la acción. Ninguno consulta el buff para consumirlo.
- **Como máximo un consumo por oportunidad de actuar**, aunque la acción atraviese varias capas. En particular, si un actor tiene dos aplicaciones de `staggered` y su acción se cancela gastando la primera, **el cierre de ese turno no gasta la segunda**.
- Que la función sea única no garantiza lo anterior: hace falta una protección que sepa que ese actor ya ha consumido en su oportunidad actual. **El mecanismo se decide en la Fase 0**, auditando el flujo real (incluidos reintentos y reserva de la IA), y se elige el más sencillo que no introduzca una segunda fuente de verdad. Se presenta antes de implementar el bloque 1.
- El turno cancelado de Defender o Huir se cierra por `GameLoop.end_player_turn_from_special_action`, como hoy.
- Huir no tiene tirada: `EscapeModule.resolve_escape` compara aguante contra un umbral al empezar el turno siguiente. Por eso la cancelación va en la solicitud. Una huida pedida sin estar aturdido se resuelve con normalidad.

### 3.3 Movimiento estando aturdido (decidido: opción i)

- El protagonista puede moverse.
- La IA no se mueve: se mantiene el comportamiento de M-2B (`AIDecisionRunner._movement_step`, :93).
- En ningún caso moverse consume el aturdimiento.
- No se tocan las comprobaciones de M-2B que afirman que la IA aturdida no se mueve. Se revisará en M-2C si hace falta.

## 4. Orden de trabajo

Fase 0 con el código real, que debe dejar resueltas dos cuestiones: el mecanismo contra el doble consumo (§3.2) y la atomicidad de una solicitud aceptada (§2.3). Después, cuatro bloques, cada uno con sus pruebas en verde antes del siguiente:

1. **Aturdimiento** (§3).
2. **Caídos, lógica** (§2.1–2.5).
3. **Caídos, arena** (§2.6). Los bloques 2 y 3 **se entregan a la partida real juntos**: el 2 solo dejaría fichas superpuestas.
4. **Cierre:** banco, simulaciones con movimiento, validación en Windows, informe y documentación.

## 5. Compuerta

### 5.1 Pruebas nuevas (`iam2r_*`)

**Aturdimiento**
- Defender aturdido: la defensa no está activa durante los turnos enemigos, el buff se ha consumido, sale `LOG_STAGGERED`.
- Huir aturdido: `attempt_escape` no se llama, no hay huida pendiente, el aguante no baja, el combate sigue en el turno siguiente, sale `LOG_STAGGERED`.
- Huir sin aturdir: se resuelve como hoy.
- Consumo único: con dos aplicaciones de `staggered` sobre el mismo actor, una acción cancelada gasta exactamente una, **y se comprueba después del cierre del turno que la segunda sigue ahí**. Se prueba con el protagonista y con IA. En la oportunidad siguiente sí se gasta la segunda.
- `skipped` de IA aturdida consume con el movimiento apagado y con el movimiento encendido.

**Caídos, lógica**
- Revivir con la casilla de caída libre y con la casilla ocupada.
- Solicitud no aceptada por falta de casilla: el recurso no se consume, no se encola el efecto; liberar después una casilla no levanta a nadie.
- Recuperación comprometida sin casilla: sigue a 0 PV y en cola; se levanta al liberarse una casilla por caída, por huida y por movimiento.
- Dos recuperaciones comprometidas para el mismo personaje: una sola entrada en cola, primera posición conservada, el mayor valor de PV, y se levanta una sola vez.
- Varios en cola, dos casillas liberadas: se levantan los dos primeros en orden FIFO, en casillas distintas; el tercero sigue en cola.
- Sin reentradas: un listener que libera otra casilla durante el procesamiento no produce un procesamiento anidado, ni posiciones duplicadas, ni una recuperación doble.
- Terminales: un enemigo abatido y un huido no entran en la cola ni se levantan.
- Cae el último aliado en pie con un compañero en cola: el compañero se levanta y no hay derrota. **Se repite con los listeners de `character_died` conectados en el orden inverso**, con el mismo resultado.
- Compañero que se levanta durante la fase de compañeros: nadie actúa dos veces ni pierde el turno.
- Protagonista que se levanta y vuelve a caer: el segundo último esfuerzo se anuncia.
- Rescate del protagonista al ganar, con su casilla de caída ocupada: el combate acaba en victoria.
- Los tableros T1, T2, T3 y T5 de la auditoría llegan a alcance.

**Caídos, arena y M-1B**
- Cadáver oculto con un vivo encima; el clic llega al vivo; reaparece al irse.
- Tres caídos en la misma casilla (A, B, C): con un vivo encima no se ve ninguno; vacía, se ve solo C. C se levanta y se va: se ve B, y A sigue oculto. B se levanta y se va: se ve A.
- El protagonista cruza un caído, termina sobre uno y sale de él; una sola ficha viva por casilla; la selección de objetivo sigue funcionando.

### 5.2 Pruebas existentes que cambian a propósito

- `iam1a_combat_test`: «el caído conserva su casilla» pasa a afirmar lo contrario.
- `iam2b_combat_test`, caso F: «sin movimiento de IA, un skipped NO gasta el aturdimiento» pasa a afirmar que sí lo gasta. Es la regla de `skipped`; no toca la del movimiento (§3.3).

Cualquier otra prueba existente que haya que modificar se para y se explica antes de tocarla.

### 5.3 Criterio de cierre

1. Las 30 pruebas de IA, las 3 de integridad y las `iam2r_*` en verde.
2. Banco `none` con interruptores vacíos **idéntico evento a evento** a M-2B (`--scenario=all --n=50` y `chain_forest_lair --n=60`, semilla 1000). Es exigible: A salió idéntica en la auditoría, en esas ejecuciones el jugador no usa Defender ni Huir y hay 0 turnos `skipped` estando aturdido.
3. `--scenario=all` y `chain_forest_lair`, con `advance` y `hold`, interruptores por argumento: **0 combates cortados**.
4. **Validación de Fernando en Windows, en partida real.** Sin esto M-2R no se cierra:
   - cruzar y pisar un cadáver con el ratón,
   - atacar a un enemigo que está sobre un cadáver,
   - salir de la casilla y ver reaparecer el cadáver,
   - en una emboscada, pulsar Defender y ver que se pierde el turno,
   - en una emboscada, pulsar Huir y ver que no se huye.
5. Informe `docs/movimiento_m2r_informe.md` y documentación al día, incluida la nota de M-1A: que los cadáveres dejen de ser obstáculo es un cambio deliberado de regla, activo en producción desde que se fusione.

Parada antes de M-2C. No se activan en producción los interruptores de alcance ni de movimiento de IA.
