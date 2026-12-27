# Athelia — M-2D.0: alcance exigido a enemigos y compañeros, diagnóstico (informe)

Fecha: 2026-12-27. Spec: `docs/movimiento_m2d_spec.md`. Solo medición: no se modificó `core/`, `ui/`, `data/` ni la IA, y no se activó ningún interruptor en producción.

## 1. Conclusión

- **Localizado:** la caída de ataques enemigos por turno aparece al exigir alcance a los **enemigos**. Exigirlo solo a Mira casi no la cambia.
- **Victorias:** la subida de E2 a E3 se ve sobre todo en `nopot`, y ahí la reproduce exigir alcance a los enemigos. En `chain` el resultado no es concluyente.
- **Causa: no separable con estos datos.** No se distingue la restricción legítima de movimiento de las oportunidades que el planificador desaprovecha.
- **Siguiente paso recomendado:** M-2D.1, traza pasiva de solo medición (§8). No activar A3 ni tocar la IA.

## 2. Series y validez

| Configuración | Alcance exigido | Series | Commit |
|---|---|---|---|
| E2 (producción) | protagonista | `m2c1b_E2_advance_{all,chain,nopot}` | `877e08d` |
| + compañera | `player,companion` | `m2d0_player_companion_{all,chain,nopot}` | `b026e85` |
| + enemigos | `player,enemy` | `m2d0_player_enemy_{all,chain,nopot}` | `b026e85` |
| E3 | `player,enemy,companion` | `m2c1b_E3_advance_{all,chain,nopot}` | `877e08d` |

Todas con N=300, semilla base 1000, muestreo activado, política `advance`, `--ai-movement=enemy,companion`. Las nuevas se ejecutaron en Windows (Godot 4.8).

- Las 12 series: árbol limpio según `summary.json`; la extracción no encuentra combates sin cierre, turnos duplicados, líneas ilegibles ni violaciones de invariantes.
- Las 6 nuevas: 0 combates cortados, y código de salida 0 con 0 errores de script en la consola.
- E2 y E3 reproducen en la extracción las victorias publicadas en M-2C.1b, y los movimientos coinciden con `report.json`.
- **Referencias de otro commit:** por lectura del diff, `core/` y `data/` de `877e08d` solo difieren del código actual en `range_rules.json` y `movement_rules.json`, que las series fijan por argumentos. No se repitió ninguna serie de referencia para comprobarlo por ejecución.
- `b026e85` solo añade la spec y el prompt de M-2D sobre `50fb4c1` (según la salida del commit).
- **Herramientas y dependencias:** el diff completo de `877e08d` a `50fb4c1`, fuera de `docs/`, contiene los dos JSON citados, tests, `combat_compare.gd` y la extracción nueva. No cambian `combat_sim_runner`, `combat_report`, `combat_metrics`, `sim_player`, `board_sampler`, `reference_hero`, `bank_hero`, los escenarios, `project.godot`, `core/`, `ui/` ni `scenes/`. El runner no carga `combat_compare`.
- **Motor:** las cabeceras de log revisadas (todas las de E2 y E3 `nopot` y una de dos series nuevas) indican Godot `4.8-stable (steam)`.

## 3. Victorias

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| wolves_3 | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) |
| weak_warriors_3 | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) |
| forest_ambush | 281/300 (93,7 %) | 281/300 (93,7 %) | 299/300 (99,7 %) | 295/300 (98,3 %) |
| lair_alerted | 262/300 (87,3 %) | 271/300 (90,3 %) | 274/300 (91,3 %) | 274/300 (91,3 %) |
| lair_stealth | 286/300 (95,3 %) | 264/300 (88,0 %) | 292/300 (97,3 %) | 285/300 (95,0 %) |
| all (5 escenarios) | 1429/1500 (95,3 %) | 1416/1500 (94,4 %) | 1465/1500 (97,7 %) | 1454/1500 (96,9 %) |
| chain | 141/300 (47,0 %) | 167/300 (55,7 %) | 168/300 (56,0 %) | 159/300 (53,0 %) |
| nopot | 12/300 (4,0 %) | 13/300 (4,3 %) | 54/300 (18,0 %) | 40/300 (13,3 %) |

`wolves_3` y `weak_warriors_3` están en el techo en las cuatro configuraciones: no informan.

### 3.1 Contrastes emparejados (puntos de victoria, error estándar entre paréntesis)

Emparejado por escenario e índice; en las cadenas la unidad es la cadena completa. «Añadir enemigos con Mira exigida» = E3 − «+ compañera»; «Añadir Mira con enemigos exigidos» = E3 − «+ enemigos». `I = V(E3) − V(+enemigos) − V(+compañera) + V(E2)`. Umbral práctico de 7 puntos, que no es una prueba estadística.

| Grupo | comp. − E2 | enem. − E2 | E3 − E2 | Añadir enemigos con Mira exigida | Añadir Mira con enemigos exigidos | I |
|---|---|---|---|---|---|---|
| wolves_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| weak_warriors_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| forest_ambush | 0,0 (1,7) | +6,0 (1,4) | +4,7 (1,6) | +4,7 (1,6) | −1,3 (0,7) | −1,3 (1,8) |
| lair_alerted | +3,0 (2,5) | +4,0 (2,4) | +4,0 (2,4) | +1,0 (2,3) | 0,0 (2,2) | −3,0 (3,3) |
| lair_stealth | −7,3 (2,1) | +2,0 (1,2) | −0,3 (1,8) | +7,0 (2,3) | −2,3 (1,5) | +5,0 (2,5) |
| all (5 escenarios) | −0,9 (0,7) | +2,4 (0,6) | +1,7 (0,7) | +2,5 (0,7) | −0,7 (0,5) | +0,1 (0,9) |
| chain | +8,7 (4,1) | +9,0 (4,2) | +6,0 (4,0) | −2,7 (4,1) | −3,0 (3,9) | −11,7 (5,8) |
| nopot | +0,3 (1,5) | +14,0 (2,5) | +9,3 (2,1) | +9,0 (2,2) | −4,7 (2,6) | −5,0 (3,1) |

- **`nopot`:** exigir a los enemigos sube 14,0 puntos; exigir a Mira, 0,3.
- **`lair_stealth`:** exigir a Mira baja las victorias 7,3 puntos.
- **`chain`:** cada exigencia por separado sube unos 9 puntos y juntas 6,0. La interacción (−11,7, error 5,8) supera el umbral pero es demasiado incierta para sostener una conclusión.
- **`forest_ambush` y `all`:** las subidas al exigir a los enemigos quedan por debajo de 7 puntos (pequeñas o no concluyentes).

### 3.2 Rondas medias (en cadenas, total de la cadena)

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| wolves_3 | 6,6 | 7,1 | 6,6 | 7,1 |
| weak_warriors_3 | 7,6 | 8,0 | 7,6 | 8,1 |
| forest_ambush | 13,3 | 13,8 | 13,4 | 13,7 |
| lair_alerted | 14,4 | 15,1 | 15,7 | 16,0 |
| lair_stealth | 16,5 | 17,6 | 16,3 | 17,4 |
| all (5 escenarios) | 11,7 | 12,3 | 11,9 | 12,5 |
| chain | 26,6 | 27,4 | 29,6 | 30,3 |
| nopot | 19,1 | 19,7 | 23,4 | 23,6 |

| Grupo | comp. − E2 | enem. − E2 | E3 − E2 | Añadir enemigos con Mira exigida | Añadir Mira con enemigos exigidos | I |
|---|---|---|---|---|---|---|
| wolves_3 | +0,5 (0,1) | 0,0 (0,1) | +0,5 (0,1) | −0,1 (0,1) | +0,5 (0,1) | −0,1 (0,1) |
| weak_warriors_3 | +0,4 (0,1) | 0,0 (0,1) | +0,5 (0,1) | +0,1 (0,1) | +0,5 (0,1) | +0,1 (0,2) |
| forest_ambush | +0,5 (0,2) | +0,2 (0,2) | +0,5 (0,2) | 0,0 (0,2) | +0,3 (0,1) | −0,2 (0,2) |
| lair_alerted | +0,7 (0,2) | +1,2 (0,3) | +1,6 (0,3) | +0,9 (0,3) | +0,3 (0,3) | −0,4 (0,4) |
| lair_stealth | +1,1 (0,2) | −0,2 (0,2) | +0,9 (0,2) | −0,2 (0,2) | +1,1 (0,2) | −0,1 (0,3) |
| all (5 escenarios) | +0,6 (0,1) | +0,2 (0,1) | +0,8 (0,1) | +0,1 (0,1) | +0,5 (0,1) | −0,1 (0,1) |
| chain | +0,8 (0,4) | +3,0 (0,4) | +3,7 (0,4) | +2,9 (0,4) | +0,7 (0,3) | −0,1 (0,5) |
| nopot | +0,6 (0,2) | +4,3 (0,2) | +4,5 (0,2) | +3,9 (0,2) | +0,2 (0,2) | −0,4 (0,3) |

## 4. Ataques por turno (observado en eventos)

Un turno es un `action_result` final de un actor en una ronda. Es la medida preferida: los ataques por ronda dependen además de cuántos actores siguen activos.

### Enemigos

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| all | 0,854 | 0,858 | 0,729 | 0,738 |
| chain | 0,916 | 0,912 | 0,745 | 0,753 |
| nopot | 0,933 | 0,933 | 0,723 | 0,731 |

Respecto a E2, con E3: −13,6 % (`all`), −17,8 % (`chain`), −21,7 % (`nopot`).

### Protagonista

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| all | 0,912 | 0,915 | 0,916 | 0,919 |
| chain | 0,926 | 0,926 | 0,932 | 0,934 |
| nopot | 0,892 | 0,893 | 0,914 | 0,913 |

### Mira

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| all | 0,978 | 0,910 | 0,978 | 0,909 |
| chain | 0,949 | 0,913 | 0,949 | 0,909 |
| nopot | 0,938 | 0,886 | 0,946 | 0,901 |

## 5. En qué se van los turnos (% de los turnos del bando)

**Observado:** ataques, movimientos y reservas. **Deducido por muestreo:** «muestreado» (turno sin ataque en el que la muestra no ve a nadie a alcance). **Inferido:** «inferido» (turno saltado sin candidatas con stamina de 15 o más; se supone que lo que falta es un oponente a alcance). En E2, y en los bandos sin exigencia, la columna de alcance no aplica.

### Enemigos

| Grupo | Config. | Ataca | Se mueve y no ataca | Quieto sin alcance | quieto: muestreado | quieto: inferido | movido: muestreado | movido: inferido | Estado, huida, otro |
|---|---|---|---|---|---|---|---|---|---|
| all | E2 | 85,4 | 1,6 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 13,0 |
| all | + compañera | 85,8 | 1,2 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 13,0 |
| all | + enemigos | 72,9 | 7,8 | 6,0 | 2,5 | 3,5 | 5,7 | 1,4 | 13,3 |
| all | E3 | 73,8 | 7,2 | 5,3 | 2,2 | 3,2 | 5,4 | 1,3 | 13,7 |
| chain | E2 | 91,6 | 1,1 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 7,3 |
| chain | + compañera | 91,2 | 1,1 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 7,7 |
| chain | + enemigos | 74,5 | 9,8 | 8,6 | 3,6 | 4,9 | 7,0 | 2,4 | 7,2 |
| chain | E3 | 75,3 | 9,5 | 7,6 | 3,1 | 4,5 | 6,9 | 2,3 | 7,5 |
| nopot | E2 | 93,3 | 1,4 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 5,3 |
| nopot | + compañera | 93,3 | 1,4 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 5,4 |
| nopot | + enemigos | 72,3 | 11,9 | 10,0 | 4,3 | 5,7 | 8,5 | 3,0 | 5,8 |
| nopot | E3 | 73,1 | 11,6 | 9,0 | 3,7 | 5,3 | 8,4 | 2,8 | 6,4 |

### Mira

| Grupo | Config. | Ataca | Se mueve y no ataca | Quieto sin alcance | quieto: muestreado | quieto: inferido | movido: muestreado | movido: inferido | Estado, huida, otro |
|---|---|---|---|---|---|---|---|---|---|
| all | E2 | 97,8 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 2,2 |
| all | + compañera | 91,0 | 6,8 | 0,0 | 0,0 | 0,0 | 6,8 | 0,0 | 2,2 |
| all | + enemigos | 97,8 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 2,2 |
| all | E3 | 90,9 | 6,8 | 0,0 | 0,0 | 0,0 | 6,8 | 0,0 | 2,3 |
| chain | E2 | 94,9 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 5,1 |
| chain | + compañera | 91,3 | 3,9 | 0,0 | 0,0 | 0,0 | 3,9 | 0,0 | 4,8 |
| chain | + enemigos | 94,9 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 5,1 |
| chain | E3 | 90,9 | 4,3 | 0,0 | 0,0 | 0,0 | 4,3 | 0,0 | 4,8 |
| nopot | E2 | 93,8 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 6,1 |
| nopot | + compañera | 88,6 | 5,2 | 0,0 | 0,0 | 0,0 | 5,2 | 0,0 | 6,1 |
| nopot | + enemigos | 94,6 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 0,0 | 5,4 |
| nopot | E3 | 90,1 | 4,8 | 0,0 | 0,0 | 0,0 | 4,8 | 0,0 | 5,1 |

### Cambio del reparto de turnos enemigos, «+ enemigos» frente a E2 (puntos porcentuales)

| Grupo | Ataca | Quieto sin alcance | Se mueve y no ataca | Estado, huida, otro |
|---|---|---|---|---|
| all | −12,6 | +6,0 | +6,2 | +0,3 |
| chain | −17,1 | +8,6 | +8,6 | 0,0 |
| nopot | −21,0 | +10,0 | +10,5 | +0,5 |

Los turnos que dejan de acabar en ataque aparecen, en cantidades parecidas, como turnos quietos sin nadie a alcance y como turnos en que el enemigo se mueve y no ataca (categoría que **ya existía en E2**). **No es una descomposición causal de la pérdida de ataques:** son porcentajes de turnos de dos series distintas, con distinto número de turnos y combates que evolucionan de forma diferente.

Ninguna de las dos categorías es por sí misma un fallo, ni está libre de serlo:

- quieto puede ser aglomeración real o que el planificador solo intente llegar al oponente más cercano;
- moverse sin atacar puede ser falta de presupuesto o que hubiera casilla contra el otro oponente.

### Qué puede esconder «distancia inferida»

La regla (turno saltado, sin fila de muestra, con 15 o más de stamina) **no demuestra que faltara alcance**. Por lectura de código, también producen ese resultado:

- **enemigo aturdido** sin candidatas: el turno saltado no lleva la marca `staggered` y cae aquí en lugar de en «estado»;
- enemigo desarmado sin candidatas, por la misma razón (no he comprobado si algún escenario desarma).

Además, `basic_attack` no tiene coste ni cooldown, así que el umbral de stamina no filtra nada para los enemigos. Las columnas «inferido» no son una medición de oportunidades perdidas.

## 6. Daño recibido por combate o cadena (observado)

### Protagonista

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| all | 31,5 | 35,4 | 23,1 | 25,9 |
| chain | 106,8 | 107,5 | 95,9 | 100,2 |
| nopot | 74,7 | 74,8 | 72,0 | 73,0 |

### Mira

| Grupo | E2 | + compañera | + enemigos | E3 |
|---|---|---|---|---|
| all | 33,7 | 32,7 | 35,2 | 34,4 |
| chain | 88,9 | 89,9 | 84,0 | 82,7 |
| nopot | 74,6 | 74,7 | 73,3 | 74,2 |

En `nopot` casi todas las cadenas acaban en derrota, así que el daño total está limitado por la muerte y compara mal entre configuraciones.

## 7. Lectura del planificador (Fase 0)

Hechos, por lectura de `core/combat/combat_movement_planner.gd` y `core/ai/ai_decision_runner.gd`:

- el movimiento se decide antes de evaluar las acciones;
- el objetivo es un único oponente, el más cercano por Chebyshev (empate: menor id), y si no hay casilla útil contra él **no se prueba otro**;
- todas las acciones ofensivas de los actores afectados tienen alcance efectivo 1;
- presupuesto: Mira 4; protagonista, guerreros y lobos 3 (calculado a partir de datos, no medido).

Una réplica en Python de la lógica (no en Godot) construye una situación en la que el actor se queda quieto aunque podía atacar al otro oponente. Demuestra que puede ocurrir, **no su frecuencia**.

## 8. Recomendación: M-2D.1 (no implementada)

Pregunta: cuando un enemigo termina su turno sin atacar, ¿existía al inicio de su movimiento alguna casilla legal y alcanzable desde la que ejecutar una ofensiva válida contra cualquiera de sus oponentes?

- Observador pasivo en `test/tools/`, sin tocar producción.
- Captura antes del movimiento: semilla, ronda, actor, casilla, estado, presupuesto, acciones ofensivas disponibles (coste, cooldown, desarme), ocupación, y por cada oponente las casillas de ataque alcanzables por rutas legales.
- Captura después: objetivo del planificador, casilla final, acción y resultado.
- Clases separadas: había oportunidad y no se aprovechó; no había ninguna oportunidad legal. Aparte, turnos sin ofensiva disponible o bloqueados por estado.
- Control obligatorio: eventos y resultados idénticos con la traza activada y desactivada.
- Límite: una oportunidad no aprovechada no demuestra que atacar fuera la mejor decisión táctica.

La especificación de M-2D.1 (`docs/movimiento_m2d1_spec.md`) detalla y sustituye este esquema.

## 9. Hallazgos registrados, sin corregir

1. **Protagonista aturdido:** puede moverse. `Combat.request_move` no consulta `staggered`; la IA aturdida no se mueve (`ai_decision_runner.gd`, `_movement_step`). `sim_player.gd` se mueve antes de pedir la acción. Puede influir en `forest_ambush`. No observado en partida real.
2. Un comentario de `combat_system.gd` (hacia la línea 105) dice que `enforced_for` está vacío en producción; contiene `player`.

## 10. Límites y desviaciones

- Los contrastes de §3 se calcularon con un script propio en Python que replica el emparejado de `combat_compare` (incluida la semilla base de las cadenas), no con la herramienta.
- No hay escenarios sin Mira: los controles de identidad de la spec para «sin compañeros» no aplican.
- Las cifras de §4 a §6 no llevan error estándar.
- Con varios grupos y contrastes, alguna diferencia cercana a dos errores estándar puede deberse al azar.
- Todo es simulación con política de jugador `advance`; no hay validación en partida real.
