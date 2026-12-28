# Athelia — M-2D.3 (A3a): exigir alcance a los enemigos (prompt)

Lee primero `docs/movimiento_m2d3_spec.md`, `docs/movimiento_m2d0_informe.md`, `docs/movimiento_m2d1_informe.md`, `docs/movimiento_m2d2_series_informe.md`, `docs/movimiento_m2c_informe.md`, `docs/movimiento_m2c_lineas_base.md` y `docs/movimiento_m2c_a2_informe.md` (lecciones de `throw_rock` y Barrido). Responde en español. Fernando trabaja en Windows/PowerShell.

## Alcance

El cambio previsto es **uno solo**: `data/combat/range_rules.json`, `enforced_for` de `["player"]` a `["player","enemy"]`. Queda fuera: la compañera (A3b), estadísticas, habilidades y perfiles de enemigos, la IA, el planificador, `tie_reachable_for` (apagado), A4 y `kite`. **Nada de `core/` ni de `ui/`**: si la Fase 0 encuentra que hace falta tocar algo, se informa y se para. No arregles nada que encuentres: regístralo. **No hagas `push`.**

## Qué hacer ahora

**Empieza exclusivamente por la Fase 0 (spec §3) y para.** No modificas ficheros, no cambias `enforced_for`, no ejecutas series ni escribes informes. La implementación no empieza al terminar la Fase 0: espera la revisión de Fernando y ChatGPT.

## Fase 0 (comprobar el código y los datos reales, no los documentos)

Resultado en tu respuesta, sin escribir ficheros. Cita fichero y línea; separa **hechos** de **hipótesis**.

1. Commit de partida, árbol limpio, historial local igual a `origin`, y valores actuales de `range_rules.json`, `movement_rules.json` y las claves de `enforced_for`.
2. **Qué hace hoy `enforced_for` para un enemigo:** dónde se lee y qué comprueba (validación de la acción, resolución de área, selección de candidatas en `AiDecisionRunner`). **Distingue validación de acción de resolución de área** (lección de A2: `throw_rock` y Barrido). Indica qué ocurre con las acciones de área y sus objetivos secundarios cuando el principal está a alcance y otro no, o al revés, y si la resolución puede producir efectos inesperados.
3. **Qué pasa cuando todos los candidatos ofensivos de un enemigo están fuera de alcance:** qué elige (defender, recuperar, pasar), si puede quedarse sin acción válida, y si hay reintentos o bucles. Debe cuadrar con el reparto A/B/L/P/D de M-2D.1; si no cuadra, dilo.
4. **Interfaz y mensajes:** qué ve el jugador cuando un enemigo no puede atacar por alcance; si el aviso «todavía no limita» depende de qué roles tienen `enforced_for` y cómo queda con `["player","enemy"]` (la compañera seguiría sin exigirlo); si algún texto, línea del registro de combate o clave `tr()` habla del alcance de forma que deje de ser cierta.
5. **Telemetría y datos:** qué cambia en `config_hash` y en la cabecera con la nueva lista; si algún tooling o test lee `enforced_for` esperando solo `player`.
6. **Pruebas incompatibles:** parte de la tabla de M-2C.4. Qué pruebas asumen que los enemigos atacan desde cualquier distancia o que `enforced_for` es solo `["player"]`. Para cada una: se adapta, se aísla o no se toca, con motivo. Cuántas de las 39 de IA y las 3 de integridad cambian de estado.
7. **Alcances efectivos** de enemigos y compañera (inventario de M-2D.0 §4, comprobado de nuevo): si algún enemigo tiene una acción ofensiva con alcance mayor que 1 que A3a empiece a usar.
8. **Riesgos de partida real que la simulación no cubre:** acciones de área, órdenes de Mira, huida, aturdimiento, enemigos rodeados.
9. **Series de referencia:** dónde están `m2d0_player_enemy_*`, `m2d1_PE_advance_*` y la línea base de M-2C.4, si hay que descomprimirlas o regenerarlas, y qué comprobaciones de identidad harán falta (con `["player"]` frente a M-2C.4, y con `["player","enemy"]` frente a PE; son dos comprobaciones distintas que no se mezclan).
10. **Plan de implementación propuesto, sin ejecutarlo:** los ficheros que cambiarían (debería ser solo el JSON más pruebas), las adaptaciones imprescindibles de pruebas y la prueba nueva.

**Entrega de la Fase 0:** un resumen por punto, qué no coincide con la spec y si hay algún motivo para no seguir. Termina con lo pendiente en Windows y, si procede, con una petición expresa a Fernando. **Para aquí.**

## Después (no ahora, cada paso con su revisión)

Implementación en **dos commits**: A (adaptaciones de pruebas y prueba nueva, con producción original) y B (solo el cambio de `enforced_for` en `range_rules.json`, reversible) → series `m2d3_prod_advance_{all,chain,nopot}` con trazas, más `hold` y `none` solo como robustez → revisión → validación en partida → informe `docs/movimiento_m2d3_informe.md`.

## Reglas

- Distingue «probado en tu entorno» (Linux) de «pendiente en Windows».
- No presentes como observación directa una métrica deducida.
- No exijas recuperar el 0,854 de ataques por turno de E2: no es una referencia válida con el alcance exigido.
