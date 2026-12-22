# Athelia — M-2C.2a: extracción de métricas de los datos existentes (prompt de implementación)

Lee primero `docs/movimiento_m2c_spec.md` (v3, §5.4–§5.6), `docs/movimiento_m2c1b_informe.md` y `docs/movimiento_m2c_medidas.md` (§4, §6 y §8). Responde en español. Los conteos dicen siempre si cuentan **cadenas**, **combates**, **turnos** o **eventos**.

## Qué se decide con esto

M-2C.2 dejó una pregunta abierta (P1/P2) que condiciona A3 (`enforced_for: [player, enemy, companion]`): en E3 con `advance` el protagonista gana más (cadena +9,3 ±3,9; `nopot` +10,3 ±2,3; `forest_ambush` +4,0 ±1,5). ¿De dónde viene?

- **Efecto táctico:** el protagonista y los compañeros se mueven, aprovechan el alcance y resuelven mejor los enfrentamientos.
- **Efecto indirecto de la IA:** los enemigos pierden oportunidades de actuar (reservas, turnos sin acción ofensiva utilizable, sin objetivo a alcance) y eso infla la ventaja del protagonista.

Este encargo aporta los datos para separarlos. **No decide A3**: eso es de Fernando y ChatGPT, con parada.

## Alcance y límites (estrictos)

- **Solo datos ya recogidos** en `%APPDATA%\Godot\app_userdata\Athelia_Desa\logs\combat_sim\` (series `m2c1b_*`, `sampling.jsonl`, `runs.jsonl`, `combat_*.jsonl`, `compare.json`). Los `combat_*.jsonl` están comprimidos (`-Fase Comprimir`): descomprime solo lo que necesites, en una carpeta de trabajo aparte, sin tocar las originales.
- **No se ejecutan series nuevas, no se modifica el juego** (`core/`, `data/`, IA, telemetría), **no se añaden eventos ni instrumentación**. Solo `test/tools/` y `test/` para el análisis, con sus pruebas, y el informe en `docs/`.
- Si una métrica no se puede obtener de los datos existentes, queda como **«no disponible»** con el motivo. No se sustituye por una estimación ni se propone instrumentación nueva en esta fase.
- **Excepción única:** si sin una serie corta de E0 con `--sampling=on` la pregunta de P1 no se puede responder (E0 se ejecutó con muestreo apagado), **para y pregúntale a Fernando antes de ejecutarla**. No la lances por tu cuenta.

## Comprobaciones previas

1. Árbol limpio y comprometido; anota el commit. La batería de 36 escenas de IA y las 3 de integridad debe seguir en verde al terminar.
2. **Verifica los datos de entrada**: reproduce con tu extracción las victorias de M-2C.1b para E0, E1b `advance`, E3 `advance` y E3 `hold` (por escenario y en cadenas) y los totales de movimientos. Si no coinciden, para y avisa.
3. Aclara qué cubre `sampling.jsonl` (qué series, qué campos por turno, qué motivos) y qué se puede derivar solo de los eventos (`decision`, `action_result` con `reserve`/`skipped`/`reason_code`, `move`). Documenta que E0 no tiene muestreo y cómo afecta a las comparaciones.

## Métricas a calcular

Series de interés: E0 `none`; E1a `advance`; E1b `advance` y `hold`; E2 `advance`; E3 `advance`, `hold` y `none`. Grupos `all` (por escenario), `chain` y `nopot`. Todas las métricas **por bando** (protagonista, compañeros, enemigos) y, cuando se pueda, emparejadas por la clave `escenario#índice` de `combat_compare`.

**A. Oportunidades de actuar de los enemigos (la pregunta principal).** Para cada turno de un enemigo, una de estas categorías (excluyentes): ataque efectuado; se mueve y ataca; se mueve y no ataca; reserva por distancia (sin oponente a alcance y con acciones ofensivas utilizables); reserva por falta de acción ofensiva utilizable; omitido por estado (aturdido, `BROKEN`); huida; otro. Muestra, por serie y escenario:
- Turnos enemigos por combate y fracción en cada categoría.
- **Ataques enemigos por combate y por ronda.**
- Comparación E3 frente a E0 (con eventos si E0 no tiene muestreo) y frente a E1b/E2.

**B. Lo que hace el protagonista y los compañeros.** Turnos por categoría (ataca, se mueve y ataca, solo se mueve, reserva), turnos de aproximación antes del primer ataque, ronda del primer ataque y quién lo hace; ataques por combate.

**C. Daño y supervivencia.** Daño infligido y recibido **por ronda** (no total) por bando; incapacitados por combate del protagonista y de los compañeros; melé frente a distancia por `skill_tags`.

**D. Descomposición de los combates que cambian de desenlace** (pares de `compare.json`, E3 `advance` frente a E0): en los que pasan de derrota a victoria y en los que se mantienen, comparar ataques enemigos, turnos enemigos perdidos, daño recibido y rondas. ¿Los cambios se explican por menos acción enemiga, por más acción del protagonista o por ambas?

**E. Cadenas.** Para E3 `advance` frente a E0: aporte del primer combate y del segundo al +9,3 (nivel `first`/`second` de `compare.json`), con los pares y la condición «segundo solo si el primero acabó igual».

**F. Hipótesis anteriores, una a una, con «confirmada / refutada / no concluyente / no disponible»:**
1. E1b `hold`: ¿el protagonista pasivo se queda sin objetivo a alcance cuando los compañeros avanzan? (turnos sin objetivo y su motivo).
2. E1a `advance` frente a E0 sin exigir alcance: ¿el protagonista gasta turnos moviéndose y pierde el primer ataque?
3. `kite` con `iron_sword`: lee `sim_player.gd` y confirma o no que el criterio secundario (distancia mínima a otros oponentes) explica los 1853 movimientos con 0 retiradas. Es lectura de código, no ejecución.
4. Combates sin ningún ataque y cualquier señal de §5.6 que no se tabuló en M-2C.1b.

## Herramienta

Amplía `CombatReport`/`combat_metrics` o añade un fichero nuevo en `test/tools/` con CLI (por ejemplo `combat_extract_cli.gd` y su `.ps1` si ayuda en Windows), reproducible y reanudable, que escriba tablas `.md` y `.json` en una carpeta propia (`…\combat_sim\_m2c2a\`). Pruebas `test/iam2c2a_*_test.tscn` con eventos y muestreo sintéticos conocidos (cada categoría de A, descomposición de D, series de tamaños distintos); añádelas a `run_ia_tests.ps1` si procede. No dupliques la lógica de `combat_compare`.

## Informe

`docs/movimiento_m2c2a_informe.md` (escríbelo en el repositorio y compromételo; no hagas push), con:

1. Commit, comprobaciones previas (incluida la verificación de cifras contra M-2C.1b) y tests.
2. Tabla de cobertura: cada métrica de A–F, disponible o no, fuente (eventos o muestreo) y motivo si no está.
3. Resultados de A–F con tablas por serie y escenario, y los pares de D y E.
4. **Qué lectura respaldan los datos**: «predomina el efecto táctico», «predomina la pérdida de turnos enemigos», «ambos o no separable», con la evidencia que lo sostiene. Es una lectura de los datos, **no** la decisión de A3. No fijes un umbral porcentual arbitrario: muestra las cifras y razona.
5. Límites: lo no disponible, la falta de muestreo en E0, posibles sesgos de la política `advance`.
6. Dónde están las tablas y cómo reproducirlas.

Termina con lo que quede pendiente en Windows y **para**. No actives ningún interruptor ni modifiques datos de combate.
