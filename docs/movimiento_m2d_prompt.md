# Athelia — M-2D.0: diagnóstico del alcance exigido a enemigos y compañeros (prompt)

Lee primero `docs/movimiento_m2d_spec.md`, `docs/movimiento_m2c_medidas.md` (§4 A3, §6, §8), `docs/movimiento_m2c2a_informe.md`, `docs/movimiento_m2c1b_informe.md` y `docs/movimiento_m2c_informe.md`. Responde en español. Fernando trabaja en Windows/PowerShell.

## Alcance

Diagnóstico: contestar si la subida de victorias con el alcance exigido a todos (E3) viene de la regla o de una limitación de la IA de movimiento. **No se modifica `core/`, `ui/`, `data/` ni la IA, y no se activa ningún interruptor en producción.** Las series usan interruptores solo por argumentos. No arregles nada que encuentres: regístralo. **No hagas `push`.**

## Qué hacer ahora

**Empieza exclusivamente por el paso 1 (Fase 0) y para.** No ejecutas series ni escribes ficheros. Entrega la auditoría y espera la revisión de Fernando y ChatGPT. Después: paso 2 (series) → parada → paso 3 (informe).

## Pasos

### 1. Fase 0 (comprobar el código y los datos reales, no los documentos)

Resultado en tu respuesta, sin escribir ficheros:
1. Commit de partida, árbol limpio, historial local igual a `origin`, y valores actuales de `range_rules.json` y `movement_rules.json`.
2. **Cómo decide la IA dónde moverse cuando el alcance está exigido para su rol.** Qué módulo elige la casilla de destino; si usa `weapon_range`, `unarmed_range` o `range_cells` y la distancia de Chebyshev; qué hace si ninguna casilla alcanzable queda a alcance; el orden de mover y actuar dentro del turno; qué candidatas se descartan por `OUT_OF_RANGE` y en qué momento; de dónde salen `no_candidates` y la reserva por distancia. Señala cualquier punto donde la IA decide la acción **antes** de saber si podrá llegar. Cita fichero y línea.
   **Reconstruye la secuencia real del turno** sin dar por buena esta lista: (a) estado del actor al empezar; (b) consulta de objetivos y acciones ofensivas; (c) selección de la casilla de movimiento; (d) movimiento efectivo y presupuesto consumido; (e) evaluación de candidatas de ataque; (f) selección y resolución de la acción, o reserva. Di si el orden es ese. Comprueba si el planificador deja de buscar al encontrar alcance para cualquier acción ofensiva aunque el evaluador prefiera después otra de menor alcance, y si descarta prematuramente acciones que serían posibles tras moverse. Distingue «no puede llegar por falta de presupuesto» de «podría llegar pero no encuentra o no elige una ruta válida». Separa **hechos** (fichero y línea) de **hipótesis**.
3. **Presupuesto de movimiento y escenarios** de enemigos y compañeros: dónde se define y si varía por entidad. Para cada uno de los cinco escenarios, a partir de las posiciones y reglas reales: distancia inicial entre bandos, presupuesto por turno, alcance ofensivo efectivo y si se puede llegar en un turno considerando ocupación y obstáculos. Chebyshev no garantiza una ruta transitable. Si la distancia durante el combate no está registrada, dilo: no presentes estimaciones como mediciones.
4. **Inventario de alcances**, en dos niveles: (i) **todos los enemigos y compañeros afectados por la exigencia** (con acciones ofensivas sujetas a alcance, aunque sea 1); (ii) el subconjunto con alcance efectivo mayor que 1. Para cada acción ofensiva, el alcance **efectivo** de la acción (no solo el del arma): `weapon_range`, `unarmed_range`, `range_cells` y cualquier habilidad que lo sobrescriba.
5. Qué escenarios y cadenas incluyen compañeros y cuáles solo al protagonista (`player,companion` actúa como control donde no hay compañeros).
6. **Herramientas:** valores que acepta `--enforce-range`; la herramienta de comparación pareada de M-2C.1b; la de extracción de M-2C.2a (`iam2c2a_extract`, `run_m2c2a.ps1`) y sus métricas; dónde están las series de M-2C.1b (E2 y E3 `advance`: `all`, `chain`, `nopot`) y si hay que descomprimirlas. Si no existen en tu entorno, di cómo obtenerlas.
7. **Qué haría falta para clasificar los turnos perdidos** (sin implementarlo): qué datos tiene hoy el registro por turno de IA y cuáles no; qué enganches hay sin tocar código de producción; diseño propuesto de una traza de solo medición en `test/tools/`, con campos (casilla de partida, objetivo, distancia, presupuesto, si existía una casilla alcanzable desde la que atacar, acción y resultado) y cómo capturarlos.
8. **Hipótesis** de dónde podría haber una limitación del planificador, marcadas expresamente como hipótesis.

Lo decisivo: saber si, con el alcance exigido, el planificador puede dejar al actor sin acción ofensiva válida cuando sí existía una posición alcanzable desde la que atacar, frente al caso legítimo de presupuesto insuficiente. Si la lectura no permite saber con qué frecuencia ocurre cada caso, no es un fallo de la auditoría: indica qué dato falta y cómo capturarlo desde `test/tools/`, sin implementar la traza.

**Entrega de la Fase 0:** un resumen por punto, qué no coincide con la spec y si hay algún motivo para no seguir. **Para aquí.**

### 2. Series intermedias (solo tras la revisión de la Fase 0)

Árbol limpio, sin `--allow-dirty`, semilla base 1000, muestreo activado, N=300, política `advance`, solo interruptores por argumentos:
- `m2d0_player_companion`: `--enforce-range=player,companion`.
- `m2d0_player_enemy`: `--enforce-range=player,enemy`.
Cada una con `--scenario=all`, `chain_forest_lair` y `chain_forest_lair_nopot` (seis series). Una serie con `git_dirty` o con error de script no cuenta: se repite. Las series son reanudables. No repitas E2 ni E3 salvo motivo declarado.

Compara con la herramienta pareada cada serie contra E2 y contra E3: victorias y rondas, con la diferencia emparejada y su error estándar. **En las cadenas, la unidad es la cadena completa.** Las diferencias menores de 7 puntos son **pequeñas o no concluyentes** (nunca «inexistentes»); el umbral no es una prueba estadística. Calcula la **interacción** `I = V(E3) − V(player,enemy) − V(player,companion) + V(E2)` y no asumas que los efectos suman. Calcula `I` **con su error estándar** a partir de las cuatro observaciones emparejadas de cada escenario o cadena: una estimación distinta de cero no basta para afirmar una interacción relevante. **Controles sin compañeros:** donde no los haya, espera identidad mecánica entre E2 y `player,companion`, y entre `player,enemy` y E3; si no se cumple, detén la interpretación de ese escenario y comprueba la diferencia antes de atribuirla al alcance.

Extrae los mecanismos con la herramienta de M-2C.2a y clasifica cada dato: **observado directamente** (ataques, daño y reservas identificables en eventos), **deducido** (motivos inferidos por muestreo, con sus supuestos) o **no disponible** (turnos perdidos por falta de alcance antes de mover, si no hay registro). Cita los límites de M-2C.2a: el muestreo de IA se lee con el turno cerrado y el `defend` del protagonista no genera `action_result`. No intentes una clasificación exhaustiva de turnos con datos que no la permiten.

Informa de qué bando provoca la subida, la interacción, si la pérdida de ataques enemigos aparece solo con los enemigos exigidos y cuánto pesa la asimetría. **Las series localizan el efecto, pero no demuestran su causa:** si los datos no separan geometría de planificador, el desenlace es «no separable» aunque las diferencias de victorias sean grandes, y se propone M-2D.1. **Para y espera la revisión.**

### 3. Informe (con la aprobación de Fernando)

Escribe `docs/movimiento_m2d0_informe.md`: Fase 0, entorno (commit, versión de Godot, valores efectivos de los interruptores, estado del árbol antes y después), tablas de las series, mecanismos con sus límites y la clasificación de los tres desenlaces (spec §4), sin decidir. Commit de documentación aparte; sin `push`. **Para.** No abras M-2D.1 ni actives nada.

## Reglas

- Distingue «probado en tu entorno» (Linux) de «pendiente en Windows».
- No presentes como observación directa una métrica deducida.
- Termina cada mensaje con lo pendiente en Windows y, si procede, con una petición expresa a Fernando.
