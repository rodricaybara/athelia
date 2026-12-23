# Athelia — M-2C.2: informe de medidas, recomendación y decisiones

Fecha: 2026-12-22. Base: `docs/movimiento_m2c_spec.md` (v3, §5 y §6), `docs/movimiento_m2c0_informe.md`, `docs/movimiento_m2c1a_informe.md` y `docs/movimiento_m2c1b_informe.md` (63 series N=300, commits `71e772c`, `877e08d`, `85d2eb4`).
**Este informe no ha ejecutado series nuevas**: se apoya solo en las tablas de M-2C.1b. Donde el mecanismo no se puede ver con esas tablas se marca como **hipótesis** y se indica qué dato existente lo resolvería. No hay parches de juego. **Parada: decisión de Fernando y ChatGPT (§7).**

## 1. Resumen

1. **Nada bloqueante.** 0 combates cortados, 0 `player_stuck`, 0 invariantes rotas y 0 errores de script en las 63 series finales.
2. **A1a (movimiento enemigo) no cambia el equilibrio**: E1a y E1b con `none` son idénticos a E0 en resultados.
3. **A1b (movimiento de compañeros) no cambia el equilibrio para un protagonista que se mueve** (`advance`: −0,7, −1,7 y −0,3 puntos por escenario, dentro del ruido). Un protagonista pasivo (`hold`) se hunde (−28 a −44 puntos).
4. **A2 (alcance exigido al protagonista) no cambia nada para un protagonista que se mueve**: E2 `advance` es idéntica a E1b `advance`.
5. **A3 (alcance exigido a todos) sube las victorias del protagonista que se mueve** (cadena +9,3 ±3,9; `nopot` +10,3 ±2,3; `forest_ambush` +4,0 ±1,5) **y hunde las del pasivo** (cadena 2 % con `hold`). Es el único paso con efecto de equilibrio y requiere decisión.
6. **`kite` no eclipsa a `advance`** en ninguna de las 4 armas medidas (siempre peor o igual), y el arco no domina.

## 2. Referencias y unidades

Referencia: E0 de esta misma tanda (Q8), `none`, interruptores apagados. Unidades: `all` = 1500 combates (5 escenarios × 300); `chain` y `nopot` = 300 cadenas; armas = 300 combates. «Supera 7» marca una diferencia mayor de 7 puntos (referencia práctica, no prueba estadística). Error estándar emparejado entre paréntesis.

| E0 | `forest_ambush` | `lair_alerted` | `lair_stealth` | `weak_warriors_3` / `wolves_3` | `chain` | `nopot` |
|---|---|---|---|---|---|---|
| Victorias | 94,3 % | 89,0 % | 95,7 % | 100 % / 100 % | 43,7 % | 3,0 % |

`weak_warriors_3` y `wolves_3` están al 100 % en todas las series: **no informan sobre victorias**, solo sobre rondas y movimiento.

## 3. Matriz por etapa y política (diferencia frente a E0, en puntos)

| Etapa y política | `forest_ambush` | `lair_alerted` | `lair_stealth` | `chain` | `nopot` |
|---|---|---|---|---|---|
| E1a `none` | 0 | 0 | 0 | 0 | 0 |
| E1a `advance` | −2,0 (±1,1) | +0,3 (±2,5) | +1,7 (±1,5) | +2,3 (±3,5) | +2,0 (±1,5) |
| E1a `hold` | −4,0 (±2,2) | −5,0 (±2,7) | **−7,3** (±2,1) | −4,7 (±4,0) | −1,7 (±1,2) |
| E1b `none` | 0 | 0 | 0 | 0 | 0 |
| E1b `advance` | −0,7 (±1,2) | −1,7 (±2,6) | −0,3 (±1,7) | +3,3 (±3,6) | +1,0 (±1,5) |
| E1b `hold` | **−28,0** (±3,0) | **−39,0** (±3,4) | **−44,3** (±3,2) | **−23,7** (±3,6) | −2,7 (±1,0) |
| E2 `none` | **−30,0** | **−38,3** | **−45,7** | **−23,3** | −2,7 |
| E2 `advance` | = E1b `advance` | = | = | = | = |
| E2 `hold` | = E1b `hold` | = | = | = | = |
| E3 `none` | **−67,0** | **−71,0** | **−86,7** | **−42,7** | −3,0 |
| E3 `advance` | +4,0 (±1,5) | +2,3 (±2,4) | −0,7 (±1,6) | **+9,3** (±3,9) | **+10,3** (±2,3) |
| E3 `hold` | **−66,3** | **−72,3** | **−88,0** | **−41,7** | −3,0 |

Victorias totales de `all` (de 1500), en el orden `advance` / `hold` / `none`: E0 1437 (solo `none`) · E1a 1437 / 1388 / 1437 · E1b 1429 / 1103 / 1437 · E2 1429 / 1103 / 1095 · E3 1454 / 757 / 763.

Rondas medias (`all`, orden `forest_ambush` / `lair_alerted` / `lair_stealth` / `weak_warriors_3` / `wolves_3`): E0 13,2 / 14,3 / 16,0 / 7,2 / 6,1 · E3 `advance` 13,7 / 16,0 / 17,4 / 8,1 / 7,1 · E3 `hold` 19,7 / 21,3 / 22,2 / 13,7 / 11,6.

## 4. Análisis por paso

**A1a — `ai_movement_for: [enemy]`.** Con `none`, resultados idénticos a E0 (el movimiento enemigo, sin alcance exigido, no cambia ningún desenlace). Con `advance` las diferencias están dentro del ruido (la mayor, `forest_ambush` −2,0 ±1,1; `lair_stealth` +1,7 ±1,5). Con `hold`, `lair_stealth` cae 7,3 ±2,1: marginal y en conducta deliberadamente pasiva (Q1). **El paso es neutro para el equilibrio; lo que queda por validar es el ritmo de la fase enemiga (Q5), que ninguna serie mide.**

**A1b — `[enemy, companion]`.** Con `advance` no hay diferencia concluyente. Con `hold` la caída es enorme (rondas de 15,3 a 22,5 en `forest_ambush`). *Hipótesis:* los compañeros se adelantan y dejan atrás a un protagonista que nunca se mueve, que solo ataca a quien tiene a alcance, y deja de aportar. Es coste de la pasividad (Q1), pero **el informe de M-2C.1b no tabula los turnos sin objetivo a alcance con su motivo**, que es lo que lo confirmaría (§6). No hay series con las órdenes de Mira (`protect`/`defensive`): D3 sigue siendo limitación y se valida a mano en A1b.

**A2 — `enforced_for: [player]`.** E2 `advance` y `hold` coinciden con E1b en resultados, rondas, movimientos y eventos: exigir alcance al protagonista no cambia nada a quien ya se mueve a alcance o solo ataca a quien tiene a alcance. E2 `none` (≈ `hold`: 1095 frente a 1103) es el protagonista ciego al tablero, que acumula rechazos (91.536 en `all`) y cae a Defender; con la interfaz de A2 (botones apagados con motivo) ese caso no existe para una persona. **Paso neutro para equilibrio.**

**A3 — `enforced_for: [player, enemy, companion]`.** Es el cambio de equilibrio:
- El protagonista que se mueve gana más: cadena 43,7 % → 53,0 % (+9,3 ±3,9, supera 7), `nopot` 3,0 % → 13,3 % (+10,3 ±2,3, supera 7), `forest_ambush` +4,0 ±1,5. En `lair_alerted` (+2,3) y `lair_stealth` (−0,7) no hay diferencia concluyente.
- El protagonista pasivo desaparece: `hold` y `none` quedan en 1–2 % en cadena y entre 8 y 28 % en `forest_ambush`/`lair_*`. Por Q1 no se equilibra para impedirlo; lo relevante es que **el juego pasa a premiar el movimiento**, que es el objetivo del sistema.
- Cambia quién ataca primero: con `advance`, el primer ataque lo hace un enemigo en `forest_ambush`, `lair_alerted` y `wolves_3` (en `weak_warriors_3`, 290 combates el enemigo y 10 el jugador), y el jugador solo en la ronda 2 de `lair_stealth`. En E0 el jugador ataca en la ronda 1. *Hipótesis:* el protagonista gasta su primera oportunidad en acercarse.
- Las reservas de los enemigos en E3 van de 300 a 1976 por serie y las de los aliados son 0. *Hipótesis:* parte de la subida de victorias podría deberse a turnos enemigos perdidos (reserva por distancia o sin acción ofensiva utilizable) y no solo a la táctica del protagonista. Si fuera por una debilidad del movimiento de la IA, no se corrige aquí (la IA de decisión queda fuera). El muestreo, ya recogido, lo distingue (§6).

**Armas y `kite` (E3, 300 combates, `forest_ambush`; `wolves_3` saturado al 100 %).**

| Héroe + arma | `hold` | `advance` | `kite` | `kite` − `advance` (victorias; puntos) |
|---|---|---|---|---|
| `warrior` + `iron_sword` (1) | 33 | 286 | 219 | −67; −22,3 |
| `warrior` + `enchanted_spear` (2) | 71 | 286 | 189 | −97; −32,3 |
| `herder_throw` + `javelin` (4) | 126 | 240 | 170 | −70; −23,3 |
| `hunter` + `shortbow` (8) | 177 | 177 | 156 | −21; −7,0 |

La última columna es resta de totales calculada en este informe, no una comparación emparejada.

- **`kite` es peor que `advance` con las cuatro armas.** «Se retira sin atacar» es 0 en las 8 series (por diseño cae a `advance`). Se retira y ataca en 2083–2903 turnos con lanza, jabalina y arco, y aun así recibe 7219–8838 de daño en esos turnos: los enemigos cierran distancia y la retirada no evita el daño. Con esta política no se observa que atacar y retirarse domine.
- **El arco no eclipsa**: con `advance` iguala a `hold` (177) y está lejos de la espada o la lanza con `advance` (286). Pero héroe, profesión y habilidades difieren, y las comparaciones de 4 y 8 son **condicionadas** (Q11), no un experimento aislado del alcance.
- **Alcance 2 (única comparación controlada: mismo héroe):** con `advance`, espada y lanza son iguales (286 y 286; 16,7 y 16,6 rondas). El alcance extra solo ayuda al protagonista pasivo (`hold`: 33 → 71). **En estos escenarios, el alcance 2 no aporta ventaja a quien se mueve.** No es un defecto de datos (Q4 solo permite tocar `weapon_range`/`unarmed_range`), pero es un hallazgo de diseño.
- `kite` con espada no equivale a `advance` (1853 frente a 334 movimientos en `forest_ambush`, 0 retiradas). *Hipótesis (por el criterio secundario de la spec, distancia mínima a otros oponentes):* con alcance 1 se recoloca sin alejarse del objetivo. Por verificar en el código antes de citarlo como diseño.

## 5. Detección de absurdos (§5.6)

| Señal | Resultado |
|---|---|
| Combates cortados (salvo `none` con alcance, Q9) | 0 |
| Errores de script o avisos nuevos | 0 |
| Dos fichas en una casilla o actor vivo sin casilla | 0 |
| Combates sin ningún ataque | No tabulado en M-2C.1b |
| E0 no se reproduce entre dos ejecuciones | Reproducido (0 cambios en 250 combates) |
| Brecha `advance`–`hold` extrema | Sí (E3), **interpretada como coste de la pasividad, no como defecto** (Q1) |
| Combates excesivamente lentos | Hasta 27,1 rondas de media (E2 `none`, `lair_stealth`); sin cortados |

## 6. Lo que no se puede concluir todavía

Las series de M-2C.1b recogieron `sampling.jsonl` pero **su informe no tabula** las métricas de §5.4 que dependen de él, ni el daño por ronda, la tasa de incapacitados o melé frente a distancia. Hacen falta (sin series nuevas, descomprimiendo los `combat_*.jsonl` solo si son necesarios):
1. **Turnos sin objetivo a alcance con motivo**, y **reserva por distancia frente a sin acción ofensiva**, por bando: aclara las hipótesis de A1b (`hold`) y A3 (reservas enemigas).
2. **Daño por ronda e incapacitados** del protagonista y los compañeros: ¿A3 hace más fácil el combate por menos daño recibido?
3. **Segundo combate de cadena** (en `compare.json`): cuánto del +9,3 de A3 viene del primer combate y cuánto del segundo.
4. Comprobar en el código el criterio secundario de `kite` con alcance 1.

Además, no hay medidas de: ritmo de la fase enemiga (Q5), órdenes de Mira (D3) ni ninguna combinación intermedia de `enforced_for` (por ejemplo `player,companion`).

## 7. Recomendación y decisiones

**Recomendación.** Activar en el orden de Q7, un paso por vez con su validación manual y su parada:
1. **A1a, A1b y A2 aprobados conceptualmente para una activación gradual**, con las comprobaciones de §7 de la spec (ritmo, cadáveres, estados, órdenes de Mira y botones fuera de alcance). Son neutros para el equilibrio con un protagonista que se mueve. **No se modifican datos de producción hasta cumplir las condiciones previas de §8**; ningún dato de equilibrio obliga a esperar más.
2. **A3 solo tras las decisiones P1 y P2.** Cambia el equilibrio (+9 a +10 puntos en cadenas) y su explicación depende de datos que ya existen pero no están tabulados.
3. **A4 (alcance de armas): no ahora.** Las mediciones no piden cambiar valores (P5).
4. **Sin series nuevas por ahora**: el único trabajo previo a A3 es la extracción de §6.

| P | Decisión | Opciones | Mi propuesta |
|---|---|---|---|
| **P1** | ¿Se extraen ahora las métricas pendientes de §6 (una tarea corta de `test/tools/`, sin series nuevas) antes de decidir A3? | Sí / No, decidir ya con lo medido | **Sí**; la subida de A3 admite dos explicaciones (táctica o turnos enemigos perdidos) que cambian la decisión |
| **P2** | Si A3 sube la victoria de quien se mueve en unos 9 puntos en cadena, ¿se acepta? | (a) Aceptar y revisar la dificultad de los encuentros fuera de M-2C; (b) Posponer A3 hasta ajustar encuentros; (c) Aceptar solo si P1 muestra que el efecto viene de la táctica | **(c)** |
| **P3** | Conducta pasiva con A1b y A3 (`hold`, `none`) | Aceptar como coste de la pasividad (Q1) / Pedir una alternativa para el jugador | **Aceptar**: la interfaz de A2 deja claro por qué una acción no está disponible |
| **P4** | ¿Se amplía la cadena a N=500? (Q6) | Sí / No | **No**: la dirección de los efectos es clara; lo que falta es el mecanismo, no precisión |
| **P5** | Alcance de armas (A4): el alcance 2 no aporta a quien se mueve en estos escenarios | No tocar valores y documentarlo / Subir `weapon_range` de la lanza / Valorar más adelante una ventaja propia de la lanza (fuera de M-2C) | **No tocar valores** y anotar el hallazgo para diseño |
| **P6** | `kite` | Dar por cerrada como herramienta de prueba (no eclipsa a `advance`) / Medirla con más escenarios | **Cerrada**; solo se repetiría si P1 revela algo |

**Parada.** Las decisiones de arriba quedan cerradas en §8 tras la revisión de ChatGPT (2026-12-22).

## 8. Decisiones adoptadas y condiciones previas

Revisión de ChatGPT del 2026-12-22: aprueba M-2C.2 con las aclaraciones siguientes. Fernando las confirma al dar por buena esta versión.

| P | Decisión adoptada |
|---|---|
| **P1** | **Sí.** Extracción **estrictamente de datos existentes** (M-2C.2a): sin series nuevas, sin tocar el juego y sin instrumentación nueva. Lo que no se pueda calcular se marca «no disponible» |
| **P2** | **Opción (c) con tres desenlaces.** Predomina el efecto táctico: se puede aceptar A3. Predomina la pérdida de turnos enemigos por limitación de la IA: se pospone A3. Ambos efectos importantes o no separables con los datos: **A3 no se activa todavía**. No se fija un porcentaje; la decisión no se toma solo porque suba la tasa de victorias |
| **P3** | **Aceptar** el coste de la pasividad (Q1). Matiz: el juego no debe castigar sin motivo al jugador que no se mueve; el movimiento forma parte de las decisiones tácticas y permanecer inmóvil tiene consecuencias cuando la situación exige reposicionarse |
| **P4** | **No** ampliar a N=500 |
| **P5** | **No tocar** `weapon_range` ni `unarmed_range`. El valor diferencial de las armas se estudia aparte, con todas sus características |
| **P6** | `kite` **cerrada** como herramienta de prueba |

**Parada tras M-2C.2a:** Fernando y ChatGPT revisan el resultado de P1 y deciden expresamente si se autoriza A3. **Hasta entonces no se activa ningún interruptor.**

**Estado de las condiciones previas a A1a:**

| Condición | Estado |
|---|---|
| Partida real tras el parche de continuaciones, con compañeros y una huida | Confirmada por Fernando (combate real y huida sin errores en el depurador; «en partida real funciona todo» tras el `pull` de M-2C.1a, 2026-12-19) |
| Batería de pruebas en Windows | 36 escenas de IA en verde, `test_movement_rules` (5 OK) y `test_skill_catalog_integrity` (22 OK) en verde. `test_range_integrity` (10 OK) confirmada el 2026-12-22 |
| Importación doble de Godot | Hecha (2026-12-22), sin errores |
| Lista manual de M-2B con los interruptores encendidos | **Pendiente por diseño**: se hace dentro de cada paso A |
| Órdenes de Mira (`protect`/`defensive`) | Sin cobertura en series; se comprueban expresamente a mano en A1b |

**Orden de trabajo:**
1. **M-2C.2a** — extracción de métricas (prompt en `docs/movimiento_m2c2a_prompt.md`). Parada.
2. Confirmar `test_range_integrity` en Windows.
3. **A1a** (solo enemigos): activar, validar, parar.
4. **A1b** (compañeros): validar órdenes de Mira, parar.
5. **A2** (alcance del protagonista): validar interfaz y comportamiento, parar.
6. **A3** (alcance de todos): **solo** con aprobación expresa tras P1 y P2.
7. **A4**: fuera de la activación prevista.

### Resultado de M-2C.2a y decisión sobre A3 (2026-12-22)

M-2C.2a (`docs/movimiento_m2c2a_informe.md`, commit `e6b6641`): la ganancia de A3 coincide con turnos de ataque que pierden enemigos y compañeros, y no se puede separar la geometría de la regla de una limitación del planificador. **Tercer desenlace de P2: A3 se pospone.** No se tocan planificador, perfiles de IA ni alcances.

A vigilar en A2: sin A3, el protagonista necesitará alcance y enemigos y compañeros no.

### A1a: partida real de Fernando (2026-12-22)

`ai_movement_for: ["enemy"]`.

| Comprobación | Resultado |
|---|---|
| Los enemigos se acercan antes de atacar | OK |
| Ritmo de la fase enemiga | OK |
| Una huida termina bien | OK |
| Sin errores en Output ni en Depurador | OK |
| Cadáver oculto bajo una ficha viva y reaparición; ratón en la ficha viva | No se dio en la partida (cubierto por `iam2r_arena`) |
| Enemigo aturdido o `BROKEN` | No se dio en la partida (cubierto por `iam2b_combat`) |
| Emboscada con todo el grupo aturdido | No se dio en la partida |

Tres comprobaciones daban por hecho el interruptor apagado (`iam1b_combat`, `iam2a_combat`, `iam2b_combat`). Se adaptaron con la aprobación de Fernando: las de producción esperan `["enemy"]` y la de `NOT_ENABLED` apaga el interruptor dentro de la prueba. Batería en Linux con A1a: 38 escenas de IA y 3 de integridad en verde.

### A1b: partidas reales de Fernando (2026-12-22 y 23)

`ai_movement_for: ["enemy", "companion"]`. Tres combates: victoria cambiando órdenes, victoria con Mira en `defensive` y huida.

| Comprobación | Resultado |
|---|---|
| Los compañeros se acercan y no van y vienen | OK |
| Ritmo con todos moviéndose | OK |
| Cadáver oculto bajo una ficha viva y reaparición al salir o morir esta (pendiente de A1a) | OK |
| Compañero que camina hacia un enemigo y pega a otro | Se nota poco; aceptado |
| Mira en `defensive` | OK |
| Huida con los compañeros separados del protagonista (falló un intento por stamina y el siguiente salió) | OK |
| Sin errores en Output ni en Depurador | OK |
| Combate sin mover al protagonista (dificultad) | No se hizo |
| Enemigo aturdido o `BROKEN`, emboscada con todo el grupo aturdido | No se dieron |

Las dos comprobaciones de producción (`iam2a_combat`, `iam2b_combat`) esperan ahora `["enemy", "companion"]`. **Siguiente paso: A2** (`enforced_for: [player]`), pendiente de que Fernando lo pida.

Batería en Linux con A1b: 38 escenas de IA y 3 de integridad sin fallos.

### A2: partidas reales de Fernando (2026-12-23)

`enforced_for: ["player"]`. Informe completo en `docs/movimiento_m2c_a2_informe.md`.

| Comprobación | Resultado |
|---|---|
| Botones apagados con motivo fuera de alcance y mensaje al pulsar su tecla | OK |
| Defender y Huir siempre activos | OK |
| Línea «Movimiento» (ratón y M); moverse y atacar resulta cómodo | OK |
| El botón se enciende al quedar a alcance y cambia con el objetivo | OK |
| Turno sin objetivo a alcance | Salida con Defender o Huir |
| Barrido | OK: golpeó a 2 de los 4 enemigos a alcance |
| Huida del protagonista | OK |
| Selección automática de objetivo lejano; asimetría con enemigos y compañeros | No molestan |
| Sin errores en Output ni en Depurador | OK |
| Aviso «todavía no limita» | No se fijó (cubierto por `iam2c_a2_test`) |
| Lanzar piedra | No la tiene el personaje (cubierto por `iam2c_a2_test`) |
| Compañero con arma a distancia | No probado |

Las dos comprobaciones de producción (`iam1c`, `iam2b_combat`) esperan `["player"]`; `iam1b_arena`, `iam1b_combat`, `iam1c_arena` y `test_spike29_tecnicas` apagan el alcance dentro de la prueba, con la aprobación de Fernando. Prueba nueva: `iam2c_a2`. Commits: `90e9831` (`data/`) y `ca16561` (`test/`).

Batería en Windows con A2: 39 escenas de IA y 3 de integridad sin fallos. Series de humo en Linux: 0 cortados, 0 `player_stuck`, 0 invariantes rotas y 0 errores de script. **A2 cerrada; A3 sigue pospuesto.**
