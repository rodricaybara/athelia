# Prompt para el agente — M-2D.4 (A3b), Fase 0

Trabajas en Athelia (Godot 4.8, GDScript). Lee primero `docs/movimiento_m2d4_spec.md` (versión 3, aprobada por Fernando y ChatGPT) y, como contexto, `docs/movimiento_m2d3_informe.md`, `docs/movimiento_m2d0_informe.md` y `docs/estado_actual.md`.

## Qué autoriza este prompt

**Solo la Fase 0 de la spec (§3): una auditoría de lectura.** Puedes leer y buscar en el código, los datos, las pruebas, los informes y las series existentes, y ejecutar comandos de **solo lectura** (`git status`, `git log`, `grep`, listados, lectura de logs ya generados).

**No está autorizado, ni siquiera si lo ves conveniente:**
- modificar código, datos, documentación o pruebas, ni crear ficheros;
- crear commits ni hacer `push`;
- ejecutar series nuevas de combates ni la batería de pruebas;
- activar `companion` en `enforced_for`;
- añadir telemetría de posiciones.

Si para contestar algo necesitas ejecutar una serie o una prueba, **no lo hagas**: dilo y propón qué habría que ejecutar.

## Qué hacer

Comprueba el código real, no la spec ni la documentación (han descrito el código de forma incorrecta más de una vez). Contesta los **once puntos de §3** de la spec, en este orden y con esta numeración. Resumen de cada uno:

1. Commit de partida, árbol limpio, historial local igual a `origin`, valores de `range_rules.json` y `movement_rules.json`.
2. Qué hace hoy `enforced_for` con el rol `companion`: dónde se lee, si el camino es el de los enemigos o uno propio; validación de la acción frente a resolución de área.
3. **Órdenes de Mira y alcance** (punto central). Para cada orden, tres casos por separado: (a) el objetivo de la orden está a alcance; (b) está fuera de alcance y hay otro a alcance; (c) está fuera de alcance y no hay ninguno. En cada uno, qué ocurre realmente (cambia de objetivo, defiende, recupera, termina el turno), si puede quedar en estado inválido o en bucle, y si el juego real y el simulador se comportan igual y llaman igual al planificador. No supongas que Mira cambia de objetivo.
4. Acciones de Mira por tipo: ofensivas, de apoyo o curación, defensivas y de recuperación. Comprueba en el código, acción por acción, cuáles quedan sometidas al filtro de alcance. Qué ve el jugador cuando no puede atacar por alcance.
5. **Alcance efectivo: la fórmula, no solo los valores** (arma equipada, `range_cells`, `weapon_range`, `unarmed_range`, quién manda cuando difieren). Valores de Mira y de `companion_piku.tres`. Si cambiar el arma en el menú o en `Loadout` cambia de verdad el alcance de su acción ofensiva, o si el menú y el simulador usan caminos distintos.
6. Interfaz y mensajes: el aviso «todavía no limita», textos y registros que hablen de alcance, y qué se muestra cuando la compañera no puede alcanzar.
7. Telemetría y trazas: cambios en `config_hash` y cabecera; si `CombatTurnTrace` cubre los turnos de la compañera; qué se puede medir de Mira con los eventos existentes sin tocar `core/`. **Posiciones:** qué se registra hoy; si las posiciones por ronda se pueden reconstruir con los eventos existentes, **buscando cambios de posición no registrados** (desplazamientos forzados, apariciones, retiradas u otros); y, si no, el plan menos invasivo (volcado pasivo al comienzo de cada ronda, con id de combate, ronda, combatiente, rol y casilla, en un fichero lateral separado de `runs.jsonl`). Solo propón; no lo implementes.
8. Pruebas incompatibles con tener `companion` en `enforced_for`: para cada una, se adapta, se aísla o no se toca, con motivo. Cuántas de las 42 de IA y 3 de integridad cambian de estado.
9. Riesgos de partida real que la simulación no cubre.
10. Series de referencia: dónde están `m2d3_prod_advance_*`, `m2d0_*` (E3) y `m2d1_*`; si hay que descomprimirlas o regenerarlas; las dos comprobaciones de identidad de §4.3.
11. Plan de implementación propuesto, sin ejecutarlo: ficheros que cambiarían, adaptaciones de pruebas y la prueba nueva. Recuerda que la prueba de la orden no impone un comportamiento nuevo (si lo observado es defender, defender es válido) y que la prueba de ataque a alcance aísla sus condiciones (Mira en condiciones de actuar, acción ofensiva disponible, sin orden que interfiera, objetivo válido a alcance).

## Qué entregar

Un resumen por punto en tu respuesta (**sin escribir ficheros**), con:
- lo que **no coincide con la spec**;
- qué es **observado en el código** y qué es **deducido**;
- una **conclusión clara**: si el cambio puede hacerse **solo con el JSON y pruebas**, o si hay alguna dependencia (en `core/`, `ui/`, el planificador, la IA o los datos de Mira) que obliga a replantear A3b;
- lo que queda pendiente en Windows y, si procede, una petición expresa a Fernando.

**Para aquí.** La implementación no empieza sola.

## Reglas

- Distingue «comprobado en tu entorno» de «pendiente en Windows».
- No presentes como observación directa una métrica deducida.
- No propongas compensar el equilibrio ni cambiar estadísticas, armas, órdenes o IA: se registra y se decide aparte.
- No arrastres a esta fase los pendientes registrados al cerrar M-2D (L y `no_path` de `forest_ambush`, mensajes de alcance, lobos con `recover`, etc.).
