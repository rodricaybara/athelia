# Athelia — M-2D.3 (A3a): exigir alcance a los enemigos (especificación)

Fecha: 2026-12-28. Estado: **versión 3, aprobada por Fernando y ChatGPT. Autorizada exclusivamente la Fase 0 (§3); la implementación no está autorizada y requiere revisión de la Fase 0.** Parte de `docs/movimiento_m2d0_informe.md`, `docs/movimiento_m2d1_informe.md`, `docs/movimiento_m2d2_series_informe.md`, `docs/movimiento_m2c_informe.md` y `docs/movimiento_m2c_lineas_base.md`. Estado de partida: `enforced_for: ["player"]`, `ai_movement_for: ["enemy","companion"]`, `tie_reachable_for: []`.

## 1. Qué es y qué no es

**Cambio único previsto:** `data/combat/range_rules.json` pasa de `enforced_for: ["player"]` a `enforced_for: ["player","enemy"]`. Los enemigos solo pueden usar una acción ofensiva contra un objetivo que tengan a alcance.

**Por qué ahora.** Los enemigos se acercan desde M-2C (A1a) pero pueden golpear a cualquier distancia, mientras el protagonista respeta el alcance. M-2D.0 a M-2D.2 descartaron que el planificador sea el motivo principal de la caída de ataques enemigos: los turnos P son un 4-5 % y arreglarlos (M-2D.2) casi no recupera ataques. Exigir alcance es una decisión de coherencia de reglas, no la corrección de un defecto.

**Fuera de esta fase (condición estricta):**
- exigir alcance a la compañera (A3b, fase aparte);
- cualquier ajuste de estadísticas, habilidades o perfiles de enemigos;
- cualquier cambio de la IA, el planificador, el selector de objetivos o el presupuesto de movimiento;
- la regla `tie_reachable_for` (queda apagada);
- valores de `weapon_range`/`unarmed_range` (A4) y política `kite`;
- cambios en `core/` o `ui/`. Si la Fase 0 encuentra que hace falta alguno, **se para y se informa**.

Se quiere poder atribuir todo resultado a este único cambio.

## 2. Qué se sabe ya (sin repetir series)

La configuración `player,enemy` ya se midió: `m2d0_player_enemy_*` (Windows) y su réplica en Linux (`m2d1_PE_*`, 4200 registros idénticos). Referencias, con la salvedad de una sola semilla base:

| Grupo | E2 (producción hoy) | PE (esta fase) |
|---|---|---|
| all | 1429/1500 (95,3 %) | 1465/1500 (97,7 %) |
| chain | 141/300 (47,0 %) | 168/300 (56,0 %) |
| nopot | 12/300 (4,0 %) | 54/300 (18,0 %) |
| Ataques enemigos por turno, all | 0,854 | 0,729 |
| Rondas, chain | 26,6 | 29,6 |

`wolves_3` y `weak_warriors_3` están en el techo en ambas. Los enemigos pasan de golpear desde cualquier casilla a tener que alcanzar: el protagonista recibe menos daño y la compañera algo más. **Esto es una expectativa, no un criterio de éxito**: que el combate sea más fácil no es en sí un fallo (se evalúa en §6).

## 3. Fase 0 (solo lectura; parada y revisión)

Comprobar el código real, no esta spec. Resultado en la respuesta, sin escribir ficheros:

1. Commit de partida, árbol limpio, historial local igual a `origin`, valores actuales de `range_rules.json`, `movement_rules.json` y de las claves de `enforced_for`.
2. **Qué hace hoy `enforced_for: ["player","enemy"]` en código:** dónde se lee, qué comprueba para un enemigo y cuándo (validación de la acción, resolución de área, selección de candidatas en `AiDecisionRunner`). Distingue **validación de la acción** y **resolución de área** (lección de A2: `throw_rock` y Barrido): no basta con saber que el selector de IA descarta un ataque. Indica qué ocurre con las acciones de área y sus objetivos secundarios cuando el principal está a alcance y otro no, o al contrario, y si la resolución puede producir efectos inesperados.
3. **Qué pasa cuando todos los candidatos de un enemigo están fuera de alcance:** qué elige (defender, recuperar, pasar), si puede quedar sin acción válida y si hay algún bucle o reintento. Debe coincidir con el reparto A/B/L/P/D de M-2D.1 (L y D incluidos).
4. **Interfaz y mensajes:** qué ve el jugador cuando un enemigo no puede atacar por alcance; si el aviso «todavía no limita» depende de qué roles tienen `enforced_for` y cómo queda con `["player","enemy"]` (la compañera seguiría sin exigirlo); si algún texto, registro de combate o `tr()` habla de alcance de forma que deje de ser cierta.
5. **Telemetría y datos:** qué cambia en `config_hash` y en la cabecera con la nueva lista; si algún tooling o test lee `enforced_for` esperando solo `player`.
6. **Pruebas incompatibles:** qué pruebas existentes asumen que los enemigos atacan desde cualquier distancia o que `enforced_for` es solo `["player"]` (partiendo de la tabla de M-2C.4). Para cada una: se adapta, se aísla o no se toca, con motivo. Cuántas de las 39 de IA y 3 de integridad cambian de estado.
7. **Qué alcances efectivos tienen enemigos y compañera** (inventario de M-2D.0 §7; errata corregida: decía §4) y si algún enemigo tiene una acción ofensiva con alcance mayor que 1 que A3a empiece a usar.
8. **Riesgos de partida real que la simulación no cubre** (p. ej. enemigos con acciones de área, órdenes de Mira, huida, aturdimiento, rodeados).
9. **Series de referencia:** dónde están `m2d0_player_enemy_*`, `m2d1_PE_advance_*` y la línea base de M-2C.4, si hay que descomprimirlas o regenerarlas, y qué comprobaciones de identidad harán falta (las dos de §4.3, que no se mezclan).
10. **Plan de implementación propuesto, sin ejecutarlo:** ficheros que cambiarían (debería ser solo el JSON más pruebas), adaptaciones imprescindibles de pruebas y la prueba nueva.

**Entrega:** resumen por punto, qué no coincide con esta spec y si hay motivo para no seguir. **Parada.**

## 4. Implementación (solo tras la revisión de la Fase 0)

1. **Dos commits, en este orden:**
   - **Commit A (pruebas):** las adaptaciones de pruebas y la prueba nueva, con la configuración de producción original (`enforced_for: ["player"]`). Debe pasar la batería y reproducir la línea base de M-2C.4.
   - **Commit B (activación):** contiene **exclusivamente** el cambio de `data/combat/range_rules.json` a `enforced_for: ["player","enemy"]`. Ningún otro cambio en `data/`, ni en `core/` ni en `ui/`.
   Así, revertir B restablece la configuración anterior sin tocar las pruebas.
2. Pruebas (commit A): las adaptaciones imprescindibles de la Fase 0 punto 6, documentadas, y una prueba nueva de que, con la lista activa, un enemigo sin alcance no ataca y uno con alcance sí, y que Defender y Huir no se apagan nunca por alcance. La prueba nueva activa la lista por su propio medio, sin depender del JSON de producción.
3. **Dos comprobaciones de identidad distintas, que no se mezclan:**
   - con `["player"]`, el código reproduce la línea base de M-2C.4 (reversibilidad técnica; se comprueba por ejecución antes de empezar);
   - con `["player","enemy"]`, la producción reproduce la referencia PE de M-2D.0/M-2D.1 (valida que lo que se activa es lo ya medido; §5).
   El commit de activación es independiente y no se mezcla con ningún ajuste posterior, para poder volver al comportamiento anterior con un solo cambio.
4. Los dos commits están hechos **antes** de las series, para que ninguna lleve `git_dirty`. El `push` lo hace Fernando.

## 5. Medición: nuevas líneas base de producción

Con producción tal cual, sin interruptores por argumentos: N=300, semilla base 1000, `advance`, muestreo y traza de turnos (`--turn-trace=on`) activados; grupos `all`, `chain`, `nopot`. Etiqueta `m2d3_prod_advance_*`.

**Controles de integridad (condiciones para que valgan):**
- `runs.jsonl` idéntico a `m2d0_player_enemy_*` / `m2d1_PE_*` salvo `log_files`. Si no, parar y explicar la diferencia antes de interpretar nada. `config_hash`: se espera igual que el de PE; si difiere, se explica.
- 0 combates cortados, 0 errores de script, 0 invariantes rotas, sin `git_dirty`.
- `player_stuck` no sube respecto a la línea base de M-2C.4 (hoy 0).
- Comprobación de robustez con `hold` y `none` (N=100, solo para detectar bloqueos o combates sin cierre): sin combates cortados. No se interpretan victorias (`hold`/`none` no son conducta normal).

**Qué se informa** (en puntos, diferencia emparejada y su error estándar; cadenas por cadena completa; umbral práctico de 7 puntos, no una prueba estadística):
- Victorias, rondas y daño al protagonista y a la compañera; combates en los que Mira cae, frente a E2.
- Ataques enemigos por turno y reparto A/B/L/P/D.
- **Por escenario y por perfil de enemigo** (no solo agregados): dónde pierden peligrosidad y por qué (pregunta de ChatGPT), usando los datos de la traza. Lo que no se pueda atribuir se dice.
- Turnos sin acción ofensiva por motivo: sin casilla alcanzable (L), defender/recuperar pudiendo atacar (D), y cuántos son `no_path`.
- **Comportamiento por perfil.** Si un perfil pierde casi todas sus oportunidades ofensivas, no basta una reducción agregada: se identifica por qué, entre (a) no tiene casillas de ataque alcanzables, (b) no consigue acercarse, (c) tiene objetivo a alcance pero elige defenderse o recuperarse, (d) sus acciones ofensivas tienen un alcance efectivo demasiado limitado. Solo se identifica el motivo; no se resuelve en esta fase.
- Las trazas (`--turn-trace=on`) van en las tres series. Son estrictamente observacionales: se mantiene la comprobación de que `runs.jsonl` es idéntico con y sin traza.
- Las series `hold` y `none` son **pruebas de robustez, no líneas base**: sus victorias no se interpretan ni se comparan con las series normales.

## 6. Criterios de decisión

**Técnicos (obligatorios):** los de §5 (identidad con PE, sin cortes, sin errores, sin bloqueos) y la batería de IA e integridad en verde en Linux y Windows.

**Referencia de diseño.** El 0,854 de ataques enemigos por turno de E2 se obtuvo permitiendo atacar desde cualquier distancia: **no es una referencia válida una vez exigido el alcance** y no se pide recuperarlo. La referencia es de comportamiento: acercarse cuando hace falta, atacar cuando hay objetivo a alcance, tomar decisiones razonables según perfil y situación si no pueden atacar, no bloquearse ni pasar turnos de forma absurda, y conservar peligrosidad suficiente para que el combate interese. Un bandido, una bestia acorralada y un soldado que defiende una posición no tienen por qué resolver igual lo mismo.

**De equilibrio (informativos, decide Fernando):** que el combate sea más fácil no obliga a revertir. Se mira si sigue habiendo desafío y si las decisiones tácticas tienen sentido. **No se compensa en esta fase**: ni estadísticas, ni recuperar ataques fuera de alcance, ni tocar la IA. Si algún perfil o escenario queda claramente degenerado (por ejemplo, un enemigo que casi nunca puede atacar), se registra y se propone una fase de ajuste aparte, con datos.

**Cambio de equilibrio:** en `chain` y `nopot` las diferencias esperadas (+9 y +14 puntos) superan el umbral de 7. Fernando decide con las líneas base en la mano si deja A3a activo antes de seguir con A3b.

## 7. Validación en partida real (Fernando)

1. Un combate normal con varios enemigos: se acercan, atacan cuando llegan, no se quedan parados indefinidamente ni aparecen mensajes de alcance incoherentes. Output y Depurador → Errores sin fallos nuevos.
2. Un combate de emboscada (`forest_ambush`) y uno en la guarida (`lair_alerted`, donde P se concentraba).
3. Defender, Huir y Lanzar piedra siguen funcionando; la compañera sigue sin exigirlo y no se rompe su comportamiento.
4. Pendientes de M-2C que sigue sin verse en juego: compañera con arma a distancia y Lanzar piedra.

Hasta validar, el commit de activación se mantiene aparte para poder revertirlo con un cambio.

## 8. Pasos, cada uno con revisión

1. Aprobación de esta spec.
2. Fase 0 (§3). Parada.
3. Implementación y pruebas (§4), con control de identidad en pocas semillas. Sin `push`.
4. Series de producción (§5) y revisión.
5. Validación en partida (§7) y decisión de Fernando.
6. Informe `docs/movimiento_m2d3_informe.md`, actualización del estado y líneas base nuevas.

## 9. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Un enemigo se queda sin acción válida o en bucle | Fase 0 punto 3; combates cortados = 0; prueba nueva |
| R2 | Una prueba cambia de estado sin explicación | Fase 0 punto 6, tabla de pruebas incompatibles |
| R3 | La serie no coincide con PE | Se para y se explica antes de interpretar |
| R4 | Mensaje de alcance o aviso incoherente en la interfaz | Fase 0 punto 4; validación en partida |
| R5 | Se compensa el equilibrio dentro de la misma fase | Prohibido: se registra y se decide aparte |
| R6 | Los efectos de A3a y de A3b se mezclan | A3b es fase aparte, con su propia línea base |
| R7 | Resultados de una sola semilla base | Se declara; errores estándar orientativos |

## 10. Decisiones adoptadas

| # | Decisión |
|---|---|
| D1 | Trazas en las tres series (`all`, `chain`, `nopot`) |
| D2 | Validación en partida real **después** del commit de activación y de las series, con ese mismo commit |
| D3 | Se mantienen las series `hold` y `none` como pruebas de robustez |
| D4 | La fase se llama **M-2D.3 (A3a)** |
| D5 | El `push` lo hace Fernando |
| D6 | Tras la Fase 0 el agente **para**; la implementación no empieza sola |
