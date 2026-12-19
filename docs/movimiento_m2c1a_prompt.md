# Athelia — M-2C.1a: herramientas de medición (prompt de implementación)

Lee primero `docs/movimiento_m2c_spec.md` (v3), `docs/movimiento_m2c0_informe.md` (la auditoría de M-2C.0, ya aprobada) y las decisiones Q8–Q11 de abajo. Responde en español. Los conteos dicen siempre si cuentan **cadenas**, **combates** o **eventos**.

## Alcance

Solo se toca `test/tools/` y `test/`. **No se modifica** `core/` (ni `Combat`, ni `GameLoop`, ni telemetría), `data/`, interruptores en ficheros, pruebas existentes (salvo lo que pida explícitamente la sección 8) ni la IA. No se añaden eventos de juego. Trabaja en copias, sin commit ni push. No se ejecuta aún la matriz N=300 (M-2C.1b). Para en el informe.

## Decisiones aprobadas

- **Q8:** el 79 % y el rango 75–90 % dejan de ser criterio. La referencia es E0 con interruptores apagados. Ya medido en M-2C.0: 131 victorias de 300 cadenas (43,7 %). M-2C.1b repetirá E0 con N=300. En §5.6 cada etapa se compara con su E0 emparejado y 7 puntos es la referencia práctica.
- **Q9:** se corrige el bucle de `none` en el simulador y se conserva `none` en E2 y E3.
- **Q10:** se amplía el simulador y `CombatReport`, sin eventos nuevos de juego.
- **Q11:** se mantienen los alcances 1, 2, 4 y 8. El 2 es una comparación controlada (mismo héroe, mismo daño base). El 4 y el 8 son condicionadas: cambian de profesión y de habilidades, y no se presentan como un experimento aislado del alcance.

## Tareas

### 1. Corregir el contador de intentos de `SimPlayer`

Hoy `_attempts = 0` se reinicia al entrar en `PLAYER_ACTION_RESOLVE` (`sim_player.gd:105-106`), así que un `OUT_OF_RANGE` nunca llega a `max_retries_per_turn` y el simulador entra en un bucle sin fin. Ya estaba en la base `9cdd551`. Corrige:
- El contador se reinicia solo al empezar una **oportunidad real** del protagonista. Comprueba si `get_turn_step_id()` es la clave adecuada (que no cambie con un rechazo). Si no lo es, propón otra.
- Un rechazo incrementa el contador, y al superar `max_retries_per_turn` se usa el fallback (Defender). El fallback no debe generar otro ciclo.
- **Tope de seguridad:** un máximo de rechazos por combate (valor en datos del simulador). Al alcanzarlo, el combate se corta con `cut_reason = "player_stuck: …"` en `runs.jsonl`.
- `retries` y `fallbacks` de `runs.jsonl` deben reflejar la realidad.
- Con el alcance sin exigir al protagonista, el comportamiento debe ser **idéntico** al anterior.

### 2. Política `kite` (spec §5.3, tal como está aprobada)

Conserva el objetivo que ya elige el simulador, elige la casilla alcanzable que mantiene a ese objetivo a alcance y maximiza la distancia Chebyshev (desempates como en la spec), y si ninguna casilla lo mantiene se comporta como `advance`. Es determinista, no consume RNG, no predice los movimientos enemigos y se documenta como política de prueba. Métricas propias: turnos en que se aleja y ataca, turnos en que se aleja y no puede atacar, daño recibido en esos turnos, combates ganados sin recibir daño. Se añade a `MOVEMENT_POLICIES` y al argumento `--movement-policy`.

### 3. Equipar armas desde el simulador

Un argumento `--weapon=<item_id>` (y/o un campo en `creation_bank.json`) que equipe el arma con `Equipment.equip_item`, **sin modificar datos de producción**. Debe rechazar con un error claro lo incompatible (el arma no es de la habilidad del héroe: lo que daría `WRONG_WEAPON`) y no forzar nada. Casos a cubrir:
- Alcance 1: `warrior` con `iron_sword`.
- Alcance 2: `warrior` con `enchanted_spear` (comparación controlada).
- Alcance 4: héroe `herder_throw`, nuevo en el banco, con `choices.ranged = "throw"` y jabalina.
- Alcance 8: `hunter`.

El arma queda registrada en `version` o `config` del registro de la serie. (El banco tiene 10 héroes, incluido `artist_weak`.)

### 4. Ampliar `CombatReport` (solo con los eventos actuales)

- Leer `move`: movimientos y celdas por bando y por combate.
- Primer ataque: ronda del primer `action_result` OK con etiqueta `attack`, y quién lo hace (protagonista, compañero o enemigo).
- Daño por ronda, melé frente a distancia (por `skill_tags`), y tasa de incapacitados.
- Reservas de la IA (`reserve`) y `SKIPPED` por `reason_code`.
- Un combate cortado por tope se informa por separado.

### 5. Muestreo observacional desde el simulador

Para lo que los eventos no dan (turnos sin objetivo a alcance y su motivo, reservas por distancia frente a falta de acción ofensiva, invariantes del tablero). El muestreo solo lee `Combat` por su API pública, se engancha al final de cada cambio de fase, y **no modifica** turnos, RNG, costes, decisiones, orden de ejecución ni eventos. Se guarda en un fichero lateral por combate (o en `runs.jsonl`), nunca en los `.jsonl` de eventos.
- Por turno de un actor con movimiento habilitado: casilla, presupuesto restante, oponentes a alcance, acciones ofensivas utilizables y motivo según §5.4 de la spec.
- Instantánea compacta del tablero al inicio y al final de cada combate, y tras cada movimiento solo para comprobar las invariantes (dos fichas en una casilla, un actor vivo sin casilla). No se guarda el estado completo en cada fotograma.
- Debe poder desactivarse. Con las series de E0, **con el muestreo activado y desactivado**, los eventos tienen que ser idénticos.

### 6. Comprobar que el árbol está limpio y comprometido

`git_dirty` solo mira `core/ai`, `core/combat`, `data/ai`, `data/characters` y `data/skills`. El runner registra además el resultado de un `git status --porcelain` completo y el commit, y avisa (o se niega a empezar una serie) si hay cambios sin comprometer. No se toca `core/ai`.

### 7. Pruebas nuevas

Una escena `iam2c1a_*_test` (sigue el patrón de `run_ia_tests.ps1`). Debe cubrir al menos:
1. `OUT_OF_RANGE` incrementa el contador de la oportunidad.
2. El cambio de fase no lo reinicia.
3. Al llegar al límite se ejecuta el fallback.
4. El fallback no genera otro ciclo infinito.
5. El contador se reinicia en la siguiente oportunidad real.
6. `none` con el alcance sin exigir conserva exactamente su comportamiento.
7. Tope de seguridad de rechazos por combate.
8. `kite`: caso conocido con resultado esperado, determinismo y caída a `advance`.
9. Equipar armas: compatible, incompatible rechazada y alcance resultante 1, 2, 4 y 8.
10. El muestreo no altera los eventos (muestreo activado y desactivado, mismos eventos).
11. `CombatReport` sobre datos sintéticos conocidos.

Añade la escena a la lista de `run_ia_tests.ps1` si es necesario.

### 8. Compuerta de aceptación

- Las 37 pruebas anteriores siguen en verde. Si alguna existente hay que tocarla, no lo hagas: describe por qué.
- E0: `--scenario=all --n=50` y `chain_forest_lair --n=60`, semilla 1000, interruptores vacíos, sobre el árbol limpio y comprometido, **idéntico a la compuerta de M-2C.0** (28.397 + 17.374 = 45.771 eventos, 0 combates con diferencias respecto a `9cdd551`).
- Serie corta (n pequeño) con `none` + `--enforce-range=player --ai-movement=enemy,companion`: termina, con `retries`/`fallbacks` > 0 y sin tope de seguridad. Para `none` en E2/E3 es esperable que haya combates largos o cortados por el tope de 60 rondas: se documentan como esperados.
- Series cortas de `advance`, `hold` y `kite`: sin errores de script, avisos nuevos, ni invariantes rotas.

## Entrega

Un informe `docs/movimiento_m2c1a_informe.md` en el texto de tu respuesta (no escribas en el repositorio) con: lo cambiado fichero a fichero, tabla de pruebas, resultados de la compuerta, qué métricas de §5.4 ya se pueden calcular y cuáles no, incidencias y recomendación. Termina con lo pendiente en Windows. Parada tras el informe.
