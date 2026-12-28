# Athelia — M-2D.4 (A3b): exigir alcance a la compañera (especificación)

Fecha: 2026-12-28. Estado: **versión 3, aprobada por Fernando y ChatGPT. Autorizada exclusivamente la Fase 0 (§3); la implementación, las pruebas nuevas, las series y cualquier registro de posiciones no están autorizados y requieren revisión de la Fase 0.** Incluye las precisiones de la revisión de ChatGPT (órdenes en tres casos, tres tipos de acción, fórmula del alcance efectivo, telemetría de Mira y posiciones). La auditoría debe determinar qué comportamiento existe realmente: no se asume que Mira funcione como un enemigo. Parte de `docs/movimiento_m2d3_informe.md` (A3a cerrado, PE aceptado como referencia), `docs/movimiento_m2d0_informe.md`, `docs/movimiento_m2d2_series_informe.md`, `docs/movimiento_m2c_lineas_base.md` y `estado_actual.md`. Estado de partida: commit `a7e90b9` (documentación) sobre `f9f9e1b`; `enforced_for: ["player","enemy"]`, `ai_movement_for: ["enemy","companion"]`, `tie_reachable_for: []`.

## 1. Qué es y qué no es

**Cambio único previsto:** `data/combat/range_rules.json` pasa de `enforced_for: ["player","enemy"]` a `enforced_for: ["player","enemy","companion"]`. La compañera (hoy Mira) solo puede usar una acción ofensiva contra un objetivo que tenga a alcance. Con esto el alcance de armas significa lo mismo para los tres roles y el interruptor deja de tener una excepción.

**Por qué es una fase distinta de A3a.** Mira no es un enemigo más: obedece **órdenes** (`protect`, `attack_dangerous`…), puede llevar un arma a distancia, tiene acciones de apoyo y su caída tiene consecuencias de aventura. Además, A3a ya hizo caer más a Mira en `lair_alerted` (19,3 → 31,0 %), así que cualquier efecto de A3b se mide **contra PE, no contra E2**.

**Qué se sabe ya.** M-2D.0 midió `player,companion` (solo Mira exigida): casi no cambia los ataques enemigos por turno ni las victorias. Eso describe el efecto sobre el resto del combate; **no dice nada sobre cómo juega la propia Mira** (cuántos ataques pierde, si se bloquea, qué hace con las órdenes). Es lo que esta fase tiene que mirar.

**Fuera de esta fase (condición estricta):**
- que las órdenes de Mira condicionen el movimiento (`target_override`); el runner hoy no lo pasa al planificador y **no se cambia aquí** (se documenta el efecto, ver §3.3);
- ajustes de estadísticas, habilidades, armas o perfiles de Mira o de enemigos, ni «compensar» el equilibrio con ellos;
- cualquier cambio de la IA, el planificador, el selector de objetivos o el presupuesto de movimiento;
- `tie_reachable_for` (apagada), A4 (valores de `weapon_range`/`unarmed_range`) y política `kite`;
- los pendientes registrados al cerrar M-2D (L/`no_path` de `forest_ambush`, mensajes de alcance, lobos con `recover`, etc.);
- cambios en `core/` o `ui/`. Si la Fase 0 encuentra que hace falta alguno, **se para y se informa**.

Se quiere poder atribuir todo resultado a este único cambio.

## 2. Referencias disponibles (sin repetir series)

| Referencia | Qué es |
|---|---|
| `m2d3_prod_advance_{all,chain,nopot}` | producción actual (PE): 1465/1500, 168/300, 54/300. Es la **línea base de A3b** |
| `m2d0_*` / `m2d1_*` | factorial de M-2D.0: E2, `player,companion`, PE y E3 (`player,enemy,companion`). E3 es la configuración que A3b activa; si existe con el código actual, es su referencia de identidad (§4.3) |

Expectativa, **no criterio de éxito**: Mira pierde ataques por alcance, el protagonista recibe algo más de daño si Mira ataca menos, y puede caer más en `lair_alerted`. Que el combate sea más difícil o más fácil no es en sí un fallo (§6).

## 3. Fase 0 (solo lectura; parada y revisión)

Comprobar el código real, no esta spec. Resultado en la respuesta, sin escribir ficheros:

1. Commit de partida, árbol limpio, historial local igual a `origin`, valores actuales de `range_rules.json` y `movement_rules.json`.
2. **Qué hace hoy `enforced_for` con el rol `companion`:** dónde se lee, si la clave `companion` está soportada igual que `enemy` (validación de la acción, resolución de área, selección de candidatas), y si el código de la compañera comparte camino con el de los enemigos o tiene uno propio. Distingue **validación de la acción** y **resolución de área** (lección de A2). Si algo del camino de la compañera difiere del enemigo, indica el qué y el porqué.
3. **Órdenes de Mira y alcance** (punto central de la fase). Cómo se aplica cada orden (`protect`, `attack_dangerous`, las demás) en la **selección de objetivo** y en el **movimiento**, y cómo se comporta con el movimiento al más cercano (el runner no pasa `target_override`). Para cada orden se documentan **tres situaciones distintas, sin dar por supuesto el comportamiento**:
   1. la orden elige un objetivo y Mira puede atacarlo;
   2. la orden elige un objetivo fuera de alcance, pero hay **otro** a alcance: qué ocurre realmente (¿cambia de objetivo, defiende, recupera, termina el turno sin atacar?);
   3. la orden elige un objetivo fuera de alcance y no hay ningún otro a alcance.
   Para cada caso: si puede quedar sin acción válida o en bucle, y si el comportamiento es el mismo en el juego real y en el simulador. **Comprueba si ambos llaman igual al planificador y a las órdenes**: si difieren, es un riesgo de partida real que la simulación no ve y se declara.
4. **Acciones de la compañera, por tipo.** Inventario de sus acciones separado en: (a) **ofensivas**, sujetas al alcance del objetivo; (b) **de apoyo o curación**, con sus propias reglas de alcance; (c) **defensivas y de recuperación**, que no deben filtrarse por el alcance ofensivo. **No se asume** que todo lo no ofensivo queda fuera del filtro: se comprueba en el código para cada acción. Qué ve el jugador cuando Mira no puede atacar por alcance.
5. **Alcance efectivo de Mira: la fórmula, no solo los valores.** Reconstruye cómo se calcula el alcance de una acción ofensiva a partir de arma equipada, `range_cells` de la skill, `weapon_range`, `unarmed_range` y las reglas que los combinan (quién manda cuando difieren). Inventario de los valores de Mira y de `companion_piku.tres`, y si alguna acción tiene alcance mayor que 1. **Comprueba si cambiar el arma de Mira (menú de equipo, `Loadout`) cambia de verdad el alcance de su acción ofensiva**, o si el menú y el simulador usan caminos distintos; y si eso puede dejarla sin acción ofensiva.
6. **Interfaz y mensajes:** si el aviso «todavía no limita» depende de qué roles tienen `enforced_for` y cómo queda con los tres roles (debería desaparecer); si algún texto, registro de combate o `tr()` habla de alcance de forma que deje de ser cierta; qué se muestra cuando la compañera no puede alcanzar.
7. **Telemetría y trazas:** qué cambia en `config_hash` y en la cabecera con la nueva lista; si `CombatTurnTrace` (clases A/B/L/P/D) cubre los turnos de la compañera o solo los de enemigos; si algún tooling o test lee `enforced_for` esperando solo `player` o `player,enemy`. **Qué se puede medir de Mira con los eventos ya existentes, sin tocar `core/`** (ataques, movimientos, acciones elegidas, daño) y qué no; si falta algo, se separa lo observable de lo que quedaría fuera de esta fase y se propone cómo cubrirlo, **sin implementarlo**.
   **Posiciones en el tablero (petición de Fernando):** qué se registra hoy de las posiciones (casillas iniciales en `combat_start`, origen y destino en `combatant_moved`, posiciones por ronda), si las posiciones de todos los combatientes al empezar cada ronda se pueden **reconstruir** solo con los eventos existentes (**no se da por hecho** que `combat_start` más `combatant_moved` basten: se buscan otros cambios de posición no registrados, como desplazamientos forzados, apariciones, retiradas o efectos), y, si no, cuál sería la forma menos invasiva de registrarlas (preferencia: volcado pasivo al comienzo de cada ronda, con identificador de combate y ronda, y de cada combatiente con rol y casilla, en un **fichero lateral** separado de `runs.jsonl`, sin tocar la lógica ni los resultados del combate; idealmente en tooling o runner, no en `core/`), con su coste en tamaño de log y su efecto sobre `runs.jsonl` (debe seguir idéntico, como la traza).
8. **Pruebas incompatibles:** qué pruebas asumen que la compañera ataca desde cualquier distancia o que `enforced_for` es `[player]` o `[player,enemy]` (partiendo de la tabla de M-2D.3). Para cada una: se adapta, se aísla o no se toca, con motivo. Cuántas de las 42 de IA y 3 de integridad cambian de estado.
9. **Riesgos de partida real que la simulación no cubre:** compañera con arma a distancia (sin ver en juego hasta hoy), órdenes cambiadas a mitad de combate, Mira rodeada, huida, aturdimiento, `lair_alerted` y cualquier camino distinto del simulador.
10. **Series de referencia:** dónde están `m2d3_prod_advance_*`, `m2d0_*` (E3) y `m2d1_*`; si hay que descomprimirlas o regenerarlas; y las dos comprobaciones de identidad (§4.3).
11. **Plan de implementación propuesto, sin ejecutarlo:** ficheros que cambiarían (debería ser solo el JSON más pruebas), adaptaciones imprescindibles de pruebas y la prueba nueva.

**Entrega:** resumen por punto, qué no coincide con esta spec y si hay motivo para no seguir (p. ej., que el comportamiento de Mira con alcance sea indefinido o dependa de algo que obligue a tocar `core/`). **Parada.**

## 4. Implementación (solo tras la revisión de la Fase 0)

1. **Dos commits, en este orden:**
   - **Commit A (pruebas):** las adaptaciones y la prueba nueva, con producción original (`enforced_for: ["player","enemy"]`). Debe pasar la batería y reproducir `m2d3_prod_advance_*`.
   - **Commit B (activación):** contiene **exclusivamente** el cambio de `range_rules.json` a `["player","enemy","companion"]`. Nada más en `data/`, `core/` ni `ui/`. Revertir B restablece PE.
2. **Prueba nueva (commit A):** con la lista activada por la propia prueba (sin depender del JSON), una compañera sin objetivo a alcance no ataca y con objetivo a alcance sí; Defender, Recuperar y las acciones defensivas no se apagan por alcance, y las de apoyo se comportan como determine la Fase 0; una orden cuyo objetivo preferido está fuera de alcance no deja a Mira sin acción ni en bucle (comportamiento definido en la Fase 0); y un arma a distancia permite atacar a más de una casilla. **La prueba protege el comportamiento que la Fase 0 haya encontrado, no diseña uno nuevo:** por ejemplo, si `protect` hoy prioriza un enemigo concreto, no se exige que ataque a otro cuando el primero está fuera de alcance, salvo que ese sea ya el comportamiento real; lo que sí exige es que no quede en un estado inválido ni en bucle. Defender, recuperar o terminar el turno sin atacar puede ser una degradación válida si es lo que la Fase 0 observa; la prueba no obliga a que Mira ataque. **La prueba de ataque a alcance aísla sus condiciones:** Mira en condiciones de actuar, con una acción ofensiva disponible (sin cooldown ni recursos que lo impidan), sin orden que interfiera y con un objetivo válido a alcance; así un fallo solo puede deberse al filtro de alcance.
3. **Dos identidades que no se mezclan:**
   - con `["player","enemy"]`, el código reproduce `m2d3_prod_advance_*` (reversibilidad);
   - con los tres roles, la producción reproduce E3 de M-2D.0/M-2D.1 si esa serie es válida con el código actual; si no lo es o no existe, se regenera por línea de comandos antes del commit B y se explica.
4. Los dos commits antes de las series (sin `git_dirty`). El `push` lo hace Fernando.

## 5. Medición: nueva línea base

Producción tal cual, sin interruptores por argumentos: N = 300, semilla base 1000, `advance`, muestreo y traza activados; grupos `all`, `chain`, `nopot`. Etiqueta `m2d4_prod_advance_*`. Comparación **contra PE** (`m2d3_prod_advance_*`).

**Controles de integridad (condición para que valgan):** identidad con E3 (o su explicación), 0 combates cortados, 0 errores de script, 0 invariantes rotas, sin `git_dirty`, `player_stuck` no sube (hoy 0), y robustez `hold`/`none` (N = 100, solo bloqueos; sin interpretar victorias).

**Qué se informa** (puntos, diferencia emparejada y error estándar; cadenas por cadena completa; umbral práctico de 7 puntos, no una prueba estadística):
- victorias, rondas, daño al protagonista y a Mira, y combates en los que Mira cae, por escenario;
- **comportamiento de Mira:** ataques por turno propios, reparto de turnos (atacó / sin casilla alcanzable / eligió otra cosa), `no_path`, y daño que ella infligió frente a PE;
- **órdenes:** si el simulador usa una orden por defecto, cuál; el efecto por orden si se pueden separar; lo que no se pueda atribuir se dice;
- motivo si pierde casi todas sus oportunidades: (a) sin casillas de ataque alcanzables, (b) no consigue acercarse, (c) tiene objetivo a alcance y elige defender o recuperar, (d) alcance efectivo de sus acciones demasiado corto. Solo se identifica el motivo; no se resuelve aquí;
- `lair_alerted` aparte: es donde Mira ya cae más tras A3a.

Se distingue lo observado directamente de lo deducido, y la traza de Mira se compara solo con PE si la traza de PE la cubre; si no, no se presenta como comparación causal.

## 6. Criterios de decisión

**Técnicos (obligatorios):** los de §5 y la batería de IA e integridad en verde en Linux y Windows.

**Referencia de comportamiento:** Mira se acerca cuando hace falta, ataca si tiene objetivo a alcance, sus órdenes se cumplen o degradan de forma razonable, no se bloquea ni pasa turnos de forma absurda. Una compañera con arma a distancia debe poder usarla.

**De equilibrio (informativos, decide Fernando):** que el combate cambie de dificultad no obliga a revertir. **No se compensa en esta fase** (ni estadísticas, ni armas, ni órdenes, ni IA). Si Mira queda degenerada (casi nunca ataca, o sus órdenes dejan de significar nada), se registra y se propone una fase aparte con datos.

## 7. Validación en partida real (Fernando)

1. Un combate normal con Mira: se acerca, ataca al llegar, no se queda parada; Output y Depurador → Errores sin fallos nuevos.
2. `lair_alerted` y `forest_ambush`.
3. Cada orden de Mira (`protect`, `attack_dangerous`…) con enemigos a distintas distancias: la orden no la deja sin acción.
4. **Compañera con arma a distancia** (pendiente desde M-2C): equipar un arco o similar y comprobar que ataca desde lejos; usar el atajo F3 y `companion_piku.tres` solo si son los medios de pruebas disponibles.
5. Defender, Huir, Recuperar y Lanzar piedra siguen funcionando.

El commit de activación sigue aparte hasta validar.

## 7 bis. Qué no está autorizado hasta la revisión de la Fase 0

Modificar código, datos, documentación o pruebas; crear commits; ejecutar series nuevas; activar `companion` en `enforced_for`; añadir telemetría de posiciones; hacer `push`. La Fase 0 termina con una conclusión clara: si el cambio puede hacerse **solo con el JSON y pruebas**, o si hay una dependencia que obliga a replantear A3b.

## 8. Pasos, cada uno con revisión

1. Aprobación de esta spec (Fernando y ChatGPT).
2. Fase 0 (§3). Parada.
3. Implementación y pruebas (§4). Sin `push`.
4. Series (§5) y revisión.
5. Validación en partida (§7) y decisión de Fernando.
6. Informe `docs/movimiento_m2d4_informe.md`, cierre documental (un párrafo en el historial, estado en su sitio, solo lecciones nuevas) y líneas base nuevas.

## 9. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Una orden deja a Mira sin acción válida o en bucle | Fase 0 punto 3; prueba nueva; combates cortados = 0 |
| R2 | El simulador y el juego real llaman distinto al planificador o a las órdenes | Fase 0 puntos 3 y 9; validación en partida |
| R3 | Un arma a distancia equipada deja a Mira sin acción ofensiva o con un alcance mal tratado | Fase 0 punto 5; validación §7.4 |
| R4 | Se mezcla el efecto de A3b con el de A3a | Comparación contra PE, línea base propia, dos commits |
| R5 | Se compensa el equilibrio en la misma fase | Prohibido: se registra y se decide aparte |
| R6 | Una acción de apoyo se bloquea por alcance sin querer | Fase 0 punto 4; prueba nueva |
| R7 | El aviso «todavía no limita» o algún texto queda incoherente | Fase 0 punto 6; validación |
| R8 | Resultados de una sola semilla base | Se declara; errores estándar orientativos |
| R9 | Se arrastran los pendientes de M-2D a esta fase | Fuera de alcance (§1) |

## 10. Decisiones propuestas (Fernando puede vetarlas)

| # | Decisión |
|---|---|
| D1 | La fase se llama **M-2D.4 (A3b)**; etiqueta de series `m2d4_prod_advance_*` |
| D2 | Se compara contra PE; E2 queda como referencia histórica |
| D3 | Las órdenes de Mira **no** condicionan el movimiento en esta fase (se documenta el efecto; una fase posterior podría hacerlo) |
| D4 | Trazas en las tres series; `hold` y `none` solo como robustez |
| D5 | Validación en partida después del commit B y de las series, con ese mismo commit |
| D6 | No se compensa el equilibrio; lo degenerado se registra y se decide aparte |
| D7 | El `push` lo hace Fernando |
| D8 | Tras la Fase 0 el agente **para**; la implementación no empieza sola |
| D9 | Las métricas de Mira que no se puedan medir con los eventos existentes se declaran fuera de esta fase; no se toca `core/` para obtenerlas |
| D10 | Las posiciones por ronda se estudian en la Fase 0 (§3.7); registrarlas es una decisión posterior de Fernando, solo si es pasivo y no altera `runs.jsonl` |
