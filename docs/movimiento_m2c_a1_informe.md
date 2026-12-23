# Athelia — M-2C (A1): activación del movimiento de IA (informe de cierre)

Fecha: 2026-12-23. Cubre M-2C.2a y los pasos A1a y A1b de M-2C.3. M-2C sigue abierto: A2 pendiente, A3 pospuesto, A4 no previsto.

## 1. Estado que queda

| Interruptor | Fichero | Valor |
|---|---|---|
| Movimiento de IA | `data/combat/movement_rules.json` | `ai_movement_for: ["enemy", "companion"]` |
| Alcance exigido | `data/combat/range_rules.json` | `enforced_for: []` |

Enemigos y compañeros se acercan antes de actuar. Cualquiera puede seguir atacando a cualquier distancia. Planificador, perfiles de IA, órdenes y alcances no se han tocado.

| Commit | Contenido |
|---|---|
| `e6b6641` | M-2C.2a: extracción de métricas de las series existentes (solo `test/` y `docs/`) |
| `f59a123` | A1a: se mueven los enemigos; tres pruebas adaptadas |
| `2f23415` | A1b: se mueven los compañeros; dos comprobaciones adaptadas |

## 2. Decisiones

- **A3 se pospone** (tercer desenlace de P2): la subida de victorias coincide con turnos de ataque que pierden enemigos y compañeros, y con los datos no se separa la geometría de la regla de una limitación del planificador (`docs/movimiento_m2c2a_informe.md`).
- **A1a, A1b y A2** se activan de uno en uno, con validación en partida y parada entre pasos (`docs/movimiento_m2c_medidas.md`).

## 3. Validación

- Windows, con A1b: `run_ia_tests.ps1`, 38 escenas en verde y 0 errores de script.
- Linux, con A1b: las 38 escenas y las 3 de integridad sin fallos.
- Partidas de Fernando: resultados por comprobación en `docs/movimiento_m2c_medidas.md` (A1a y A1b). Movimiento, ritmo, cadáveres bajo fichas vivas, Mira en `defensive` y huida, correctos; sin errores en Output ni en el Depurador.

**Sin ver en partida:** enemigo aturdido o `BROKEN`, emboscada con todo el grupo aturdido (los dos primeros cubiertos por `iam2b_combat`) y un combate sin mover al protagonista.

## 4. Comportamiento esperado que conviene no confundir con un fallo

- Un actor camina hacia un enemigo y puede golpear a otro que está lejos (el alcance no se exige). Se nota poco.
- Quien ya tiene un oponente a alcance no se mueve.
- Las órdenes no influyen en el movimiento: `protect` bonifica atacar al último que dañó al protagonista y `defensive` favorece defenderse y recuperarse.
- Un cadáver queda oculto bajo una ficha viva y reaparece cuando esta se va o muere.

## 5. Traspaso: A2 (`enforced_for: ["player"]`)

**Cambio:** una línea en `data/combat/range_rules.json`. Deshacer: `git restore data/combat/range_rules.json`.

**Antes de tocar la carpeta de Fernando:** activar en una copia, pasar la batería y darle la lista de pruebas que fallan; no se adaptan sin su aprobación. Por búsqueda en el código (sin ejecutar) esperan el interruptor vacío:

| Prueba | Línea | Qué comprueba |
|---|---|---|
| `test/iam1c_test.gd` | 117 y 119 | datos de producción y valor inicial de `Combat` |
| `test/iam2a_combat_test.gd` | 725 | `rules.range` en la telemetría |
| `test/iam2b_combat_test.gd` | 63 | producción |

Puede haber otras que den por hecho que se ataca a cualquier distancia: lo dirá la batería.

**Validación en partida** (spec §7):
- [ ] Botones apagados con motivo fuera de alcance, y mensajes.
- [ ] Línea «Movimiento» con ratón y teclado; moverse y atacar resulta cómodo.
- [ ] Defender y Huir siempre disponibles.
- [ ] Desaparece el aviso de que el alcance todavía no limita.
- [ ] Lanzar piedra (`AREA`, alcance 3): impactos correctos.
- [ ] Turno sin ningún objetivo a alcance: hay salida (moverse, Defender).
- [ ] Molesta o no que el protagonista necesite alcance y los demás no.

En las series de M-2C.1b, E2 `advance` coincide con E1b `advance`: A2 no cambia el equilibrio para quien se mueve.

**Para abrir el otro chat:** «Seguimos con A2 de M-2C. Lee `docs/movimiento_m2c_a1_informe.md`.»
