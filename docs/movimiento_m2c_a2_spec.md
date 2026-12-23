# Athelia — M-2C A2: exigir alcance al protagonista (especificación)

Fecha: 2026-12-23. Parte de `docs/movimiento_m2c_spec.md` (v3, §7), `docs/movimiento_m2c_medidas.md` (§8, A1a y A1b), `docs/movimiento_m2c_a1_informe.md` (§5) y `docs/movimiento_m2b_informe.md` (§6, comprobación manual). Estado de partida: `ai_movement_for: ["enemy", "companion"]` activo y validado; `enforced_for: []`. A3 pospuesto; A4 no previsto.

## 1. Qué es A2 y qué no es

**Cambio único:** `data/combat/range_rules.json` pasa de `enforced_for: []` a `enforced_for: ["player"]`. Nada más en `data/`.

**Efecto:** el protagonista solo puede usar una acción ofensiva sobre un objetivo que tenga a alcance. Enemigos y compañeros **siguen sin exigirlo** (se acercan por A1a/A1b, pero pueden golpear a cualquier distancia). El aviso «todavía no limita tus ataques» deja de mostrarse para el protagonista.

**Fuera de A2:** `enforced_for` de enemigos y compañeros (A3), la selección automática de objetivo (M-2B Q4: sin cambios), el planificador, perfiles y órdenes de la IA, valores de `weapon_range`/`unarmed_range` (A4), cualquier cambio de código de producción. **A2 no toca `core/` ni `ui/`**: la interfaz del alcance exigido ya está implementada y validada en M-2B (línea «Movimiento» clicable, botones apagados con motivo, mensajes de `OUT_OF_RANGE` y `NO_ATTACKER_CELL`). Si la Fase 0 encuentra que algo de eso no existe o no funciona, **se para y se informa**; no se corrige dentro de A2.

## 2. Por qué es seguro hacerlo ahora

- **Equilibrio:** en las series de M-2C.1b, E2 `advance` es idéntica a E1b `advance` en resultados, rondas, movimientos y eventos. Exigir alcance al protagonista no cambia nada a quien ya se mueve a alcance. (`hold` y `none` no son conducta normal.)
- **Condiciones previas de M-2B:** línea «Movimiento» clicable y botones apagados con motivo, validados por Fernando el 2026-12-17 (D6/R7).
- **Salidas del turno:** Defender y Huir no se apagan nunca por alcance (M-2B §4.2).
- **Bloqueo por caídos:** el riesgo de M-2B §5.1 se trató en M-2R; en 63 series de M-2C.1b hay 0 combates cortados.

## 3. Comportamiento esperado

| Situación | Resultado esperado |
|---|---|
| Ataque con el objetivo seleccionado fuera de alcance | Botón apagado con el motivo de alcance; Defender y Huir, activos |
| Pulsar la tecla de un ataque apagado | Mensaje «Ese objetivo está fuera de alcance.» y el turno sigue siendo del jugador |
| Acercarse hasta quedar a alcance | El botón se enciende solo |
| Un enemigo adyacente y otro lejos; cambiar de objetivo | El botón se apaga y se enciende según el seleccionado |
| Previsualización del alcance (tecla V, ratón sobre el ataque) | Sin el aviso «todavía no limita» |
| Lanzar piedra (`AREA`, alcance 3) | Impacta según el alcance y el área; no queda bloqueada de más ni de menos |
| Turno sin ningún objetivo a alcance y sin movimiento | Hay salida: Defender o Huir |
| Enemigos y compañeros | Se acercan y atacan como en A1b; **no** se les exige alcance |

**Asimetría conocida y aceptada:** el protagonista necesita alcance y los demás no. Solo se ve de forma notable cuando un enemigo golpea al protagonista desde una casilla a la que el protagonista no podría responder. Se anota en la validación y se decide en A3.

**Punto de usabilidad a observar (no se cambia en A2):** la selección automática de objetivo no prefiere los que están a alcance (M-2B Q4). Si el objetivo automático está lejos y hay otro cerca, el jugador tiene que cambiar de objetivo. Se anota si molesta; una mejora de selección sería una decisión nueva y se mediría antes.

## 4. Pruebas existentes que dejan de ser válidas

Con el interruptor encendido fallan pruebas que dan por hecho que se ataca a cualquier distancia. Por búsqueda en el código, sin ejecutar (informe de A1, §5):

| Prueba | Línea | Qué comprueba |
|---|---|---|
| `test/iam1c_test.gd` | 117 y 119 | datos de producción y valor inicial de `Combat` |
| `test/iam2a_combat_test.gd` | 725 | `rules.range` en la telemetría |
| `test/iam2b_combat_test.gd` | 63 | producción |

Probables además, según M-2C.0: `iam1c_arena_test` (`_test_g_not_enforced`, texto «todavía no se aplica»), `iam1b_arena_test` (sección F) y, por verificar, `iam1a_combat`, `iam1b_combat`, `ia0c`, `ia3c`, `ia4c`. **Lo dirá la batería.**

Criterio de adaptación (igual que en A1a/A1b): las comprobaciones de **datos de producción** pasan a esperar `["player"]`; las que **necesitan el interruptor vacío** lo apagan dentro de la propia prueba, sin tocar `data/`. **Ninguna se adapta sin la aprobación expresa de Fernando** sobre la lista concreta de fallos y de cambios propuestos. No se borra ninguna comprobación sin una cobertura equivalente.

## 5. Pruebas nuevas

Una escena `test/iam2c_a2_test.tscn` (patrón de `run_ia_tests.ps1`) que fije lo propio de A2:
1. Producción: `enforced_for == ["player"]` y `ai_movement_for == ["enemy", "companion"]`.
2. `Combat.is_range_enforced` verdadero para el protagonista y falso para enemigos y compañeros.
3. Un ataque del protagonista a un objetivo fuera de alcance se rechaza con `OUT_OF_RANGE`; un enemigo y un compañero en la misma situación pueden atacar.
4. Defender y Huir no se rechazan por alcance **y conservan su comportamiento normal**: Defender sigue consumiendo sus recursos, Huir sigue ejecutando su resolución habitual, y ninguna de las dos queda bloqueada por la selección de objetivo ni por la distancia. No basta con comprobar que no aparece `OUT_OF_RANGE`.
5. El aviso «todavía no limita» no está visible para el protagonista con A2 (si el ViewModel lo permite; si no, queda en la prueba de arena existente).
6. `throw_rock` (`AREA`, alcance 3): objetivo dentro del alcance máximo, impacto correcto; objetivo fuera de alcance, rechazo con `OUT_OF_RANGE` y sin impactos; y el área **no amplía el alcance**. Alcance y área son conceptos distintos (el alcance decide dónde puede iniciarse la acción; el área, qué objetivos resultan afectados), así que se separan dos comprobaciones:
   - **Validación de la acción:** el punto de referencia que usa el sistema para medir el alcance debe estar dentro del alcance máximo. Un objetivo secundario que quedaría dentro del área, pero cuyo punto de referencia está fuera de alcance, **no** hace que se acepte la acción.
   - **Resolución del área:** una vez aceptada una acción válida, los objetivos secundarios que las reglas del área incluyan **sí** resultan afectados.

   Cómo se mide el alcance en `AREA` (centro del área o cada objetivo) se verifica en la Fase 0 y la prueba se escribe sobre ese comportamiento real.

## 6. Compuerta de aceptación

1. Batería completa en verde (38 escenas de IA y 3 de integridad más la nueva), 0 errores de script. Las adaptadas y la lista de fallos, aprobadas por Fernando.
2. **Series de humo del estado de producción** (sin argumentos de interruptores, que ya vienen de `data/`): `advance` y `hold`, `--scenario=all --n=20` y `chain_forest_lair --n=10`, árbol limpio y comprometido salvo el cambio de A2: 0 combates cortados, 0 `player_stuck`, 0 invariantes rotas, 0 errores de script. Además, `none`: la **serie debe terminar** dentro de los topes de seguridad del simulador (300 rechazos por combate y 60 rondas); no se exige que cada combate individual acabe bien. Sus combates cortados, `player_stuck` y rechazos son esperados (Q9) y se informan aparte.

**Qué cuenta como fallo y qué no.** `player_stuck` es el tope de rechazos del simulador (300 por combate): señala un bucle de acciones rechazadas, no la falta de ataques. Se distinguen:
- **Bloqueo real** (fallo): combate cortado por el tope de rondas, `player_stuck`, o un turno en el que no hay ninguna salida válida (ni moverse, ni Defender, ni Huir).
- **Inactividad táctica** (no es fallo): el protagonista no tiene un ataque disponible y Defiende, espera o se mueve (típico de `hold`). Se informa como `waits`/turnos sin ataque, no como bloqueo.

Los criterios de «0 cortados y 0 `player_stuck`» de `advance` y `hold` se leen así; una cifra alta de `waits` en `hold` no los incumple.
3. **Validación de Fernando en partida real** (§7), sin errores en Output ni en Depurador → Errores.
4. Una sola modificación de datos y los tests adaptados, en commits separados: `data/` y `test/`. Reversible con `git revert` de cada uno.

## 7. Validación manual de Fernando

Con A2 en el árbol de trabajo, sin commit hasta que lo confirme.

- [ ] Botones apagados con motivo cuando el objetivo está lejos; el mensaje del registro al pulsar la tecla de un ataque apagado.
- [ ] Defender y Huir siempre activos.
- [ ] Línea «Movimiento» con ratón y con teclado (M): moverse y atacar resulta cómodo.
- [ ] El botón se enciende al quedar a alcance y se apaga/enciende al cambiar de objetivo.
- [ ] No aparece «todavía no limita» en la previsualización del alcance.
- [ ] Lanzar piedra: impactos correctos.
- [ ] Turno sin objetivo a alcance: hay salida clara.
- [ ] ¿Molesta la selección automática de objetivo lejano? ¿Molesta que el protagonista necesite alcance y los demás no?
- [ ] Un combate con un compañero a distancia (arco o similar) y uno cuerpo a cuerpo: nada raro.
- [ ] Huida al final del combate: sin errores.
- [ ] Sin errores en Output ni Depurador → Errores en toda la partida.

## 8. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Algún botón queda apagado sin motivo visible o sin salida | Comprobación manual y prueba 4; Defender y Huir exentos |
| R2 | La selección automática deja al jugador cambiando de objetivo todo el rato | Se observa en partida; mejora solo con decisión nueva (Q4 de M-2B) |
| R3 | Una habilidad `AREA` o `SELF` se bloquea por alcance indebidamente | Prueba 6 y comprobación manual |
| R4 | Se adapta una prueba y se pierde cobertura | Aprobación de Fernando y cobertura equivalente |
| R5 | Fallo intermitente de `iam2r_continuations` (70 ms frente a 80) se confunde con una regresión | Repetir sola; se anota como conocida |
| R6 | `config_hash` cambia y las series nuevas no son comparables con las previas | Esperado; las líneas base nuevas se fijan en M-2C.4 |

## 9. Cierre del paso

Informe breve `docs/movimiento_m2c_a2_informe.md` (commits, lista de pruebas adaptadas, series de humo, resultados de la validación) y sección «A2» en `docs/movimiento_m2c_medidas.md`. **Parada.** El siguiente paso, A3, sigue pospuesto; A4 no está previsto. M-2C.4 (cierre, líneas base, documentación) se abre cuando Fernando lo pida.
