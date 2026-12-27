# Athelia — M-2D: alcance exigido a enemigos y compañeros (A3), diagnóstico previo (especificación)

Fecha: 2026-12-27. Parte de `docs/movimiento_m2c_informe.md` (cierre de M-2C, líneas base de producción `91fa30c`), `docs/movimiento_m2c_medidas.md` (P2: tres desenlaces) y `docs/movimiento_m2c2a_informe.md`. Estado de partida: `ai_movement_for: ["enemy", "companion"]` y `enforced_for: ["player"]`.

## 1. Qué es M-2D y qué no es

**M-2D** es la fase nueva que decidió D1 de M-2C: llevar el alcance exigido a enemigos y compañeros (el antiguo A3). Fernando la abre porque, mientras el alcance se exija solo al protagonista, el alcance de armas de enemigos y compañeros no significa nada.

Esta spec cubre solo **M-2D.0: diagnóstico**, que contesta una pregunta: **¿la subida de victorias del protagonista con el alcance exigido a todos (E3) viene de la regla o de una limitación de la IA de movimiento?** M-2C.2a no pudo separarlo (los enemigos hacen un 14 % menos de ataques por turno y el protagonista recibe un 27 % menos de daño).

**No es** una activación. M-2D.0 **no cambia `core/`, `ui/`, `data/` ni la IA.** No se activa ningún interruptor en producción. Las series usan interruptores solo por línea de comandos.

## 2. Decisiones adoptadas

| # | Decisión |
|---|---|
| D1 | Fernando acepta que, si el diagnóstico apunta al planificador de movimiento de la IA, se abra **una fase aparte con su propia spec** que cambie cómo la IA decide moverse con el alcance exigido. En esa fase se levanta, de forma expresa y solo para ella, la regla Q4 de M-2C («nunca tocar el planificador») |
| D2 | `kite` y A4 (valores de `weapon_range`/`unarmed_range`) siguen fuera |
| D3 | El `push` lo hace Fernando |

## 3. Alcance de M-2D.0 (pasos 1 y 2)

### Paso 1 — Fase 0 de código y datos (solo lectura)

Comprobar el código real, no lo que dicen los documentos. Resultado en la respuesta del agente, sin escribir ficheros:

1. Commit de partida, árbol limpio, historial local igual a `origin`, valores actuales de `range_rules.json` y `movement_rules.json`.
2. **Cómo decide la IA dónde moverse cuando el alcance está exigido para su rol:** qué módulo elige la casilla de destino; si usa el alcance del arma o de la skill (`weapon_range`, `unarmed_range`, `range_cells`) y la distancia de Chebyshev; qué hace si ninguna casilla alcanzable queda a alcance (se acerca lo más posible, se queda, pasa); en qué orden ocurren mover y actuar dentro del turno; con el alcance exigido, qué candidatas se descartan por `OUT_OF_RANGE` antes o después de mover; y de dónde salen los motivos `no_candidates` y la reserva por distancia. Señala cualquier punto donde la IA decide la acción **antes** de saber si podrá llegar.
   **Reconstruye la secuencia real del turno**, sin dar por buena esta lista: (a) estado del actor al empezar; (b) consulta de objetivos y acciones ofensivas; (c) selección de la casilla de movimiento; (d) movimiento efectivo y presupuesto consumido; (e) evaluación de candidatas de ataque; (f) selección y resolución de la acción, o reserva. Indica si el orden es ese o es otro. Comprueba en concreto: si el planificador deja de buscar al encontrar alcance para **cualquier** acción ofensiva aunque el evaluador prefiera después otra de menor alcance; si descarta prematuramente acciones que serían posibles tras moverse; y la diferencia entre «no puede llegar por falta de presupuesto» y «podría llegar pero no encuentra o no elige una ruta válida». Separa **hechos** (con fichero y línea) de **hipótesis**.
3. **Presupuesto de movimiento y escenarios** de enemigos y compañeros (`movement_points`, dónde se define, si varía por entidad). Para cada uno de los cinco escenarios, a partir de las posiciones y reglas reales, distingue: distancia inicial entre bandos, presupuesto por turno, alcance ofensivo efectivo y si se puede llegar en un turno considerando ocupación y obstáculos. La distancia de Chebyshev por sí sola no garantiza una ruta transitable. Si la distancia durante el combate no está registrada, dilo: no la estimes como si fuera una medición.
4. **Inventario de alcances**, en dos niveles:
   - **Actores afectados por la exigencia:** todos los enemigos y compañeros con acciones ofensivas sujetas a alcance, aunque su alcance sea 1 (hoy atacan desde cualquier casilla).
   - **Subconjunto con alcance efectivo mayor que 1.**
   Para cada acción ofensiva, el **alcance efectivo** de la acción (no solo el del arma equipada): `weapon_range`, `unarmed_range`, `range_cells` y cualquier habilidad que lo sobrescriba.
5. **Qué escenarios y cadenas incluyen compañeros** y cuáles solo al protagonista. `player,companion` solo informa donde hay compañeros; en los demás actúa como control (no debe cambiar nada).
6. **Herramientas existentes:** valores que acepta `--enforce-range`; la herramienta de comparación pareada de M-2C.1b; la de extracción de M-2C.2a (`iam2c2a_extract`, `run_m2c2a.ps1`) y qué métricas calcula; dónde están guardadas las series de M-2C.1b (E2 y E3 `advance`: `all`, `chain`, `nopot`) y si hay que descomprimirlas.
7. **Qué haría falta para clasificar los turnos perdidos** (no se implementa): qué datos tiene hoy el registro por turno de IA, qué no tiene (el muestreo se lee con el turno cerrado, según M-2C.2a) y qué enganches existen sin tocar código de producción. Propón el diseño de una traza de solo medición en `test/tools/`, con los campos y el modo de capturarlos.
8. **Hipótesis por lectura de código** de dónde podría haber una limitación del planificador, marcadas como hipótesis.

**Entrega de la Fase 0:** resumen por punto, qué no coincide con esta spec y si hay motivo para no seguir. **Parada y revisión de Fernando y ChatGPT.**

### Paso 2 — Series intermedias (solo tras la revisión de la Fase 0)

Con la configuración de producción y solo interruptores por argumentos. Semilla base 1000, muestreo activado, N=300, política `advance`, árbol limpio, sin `--allow-dirty`:

| Etiqueta | `--enforce-range` | Grupos |
|---|---|---|
| `m2d0_player_companion` | `player,companion` | `all`, `chain_forest_lair`, `chain_forest_lair_nopot` |
| `m2d0_player_enemy` | `player,enemy` | las mismas tres |

Son seis series. **Referencias existentes, sin repetir:** E2 `advance` (= producción, línea base de M-2C.4) y E3 `advance` de M-2C.1b (`player,enemy,companion`). El código es mecánicamente idéntico al de M-2C.1b (identidad verificada en M-2C.4). Si el agente encuentra un motivo para dudar, repite E3 en el mismo commit.

Las cuatro configuraciones forman un diseño factorial sencillo:

| Configuración | Protagonista | Enemigos | Compañeros |
|---|---|---|---|
| E2 (producción) | Sí | No | No |
| `player,companion` (nueva) | Sí | No | Sí |
| `player,enemy` (nueva) | Sí | Sí | No |
| E3 | Sí | Sí | Sí |

Comparación (herramienta pareada, por `escenario#índice`), en victorias y rondas, con la diferencia emparejada y su error estándar (no solo porcentajes agregados):
- cada serie nueva frente a E2 y frente a E3;
- **en las cadenas, la unidad de comparación es la cadena completa**, no cada combate como observación independiente;
- umbral práctico de 7 puntos, que no es una prueba estadística: lo menor se describe como **pequeño o no concluyente**, nunca como inexistente;
- **interacción**, sin asumir que los efectos suman: `I = V(E3) − V(player,enemy) − V(player,companion) + V(E2)`. Se calcula `I` **con su error estándar**, a partir de las cuatro observaciones emparejadas de cada escenario o cadena. Una estimación distinta de cero no basta para afirmar una interacción relevante: se considera su incertidumbre. No hace falta una batería estadística nueva ni cambiar el umbral de 7 puntos;
- **controles sin compañeros:** donde no los haya, se espera identidad mecánica entre E2 y `player,companion`, y entre `player,enemy` y E3. Si no se cumple, se detiene la interpretación de ese escenario y se comprueba la diferencia antes de atribuirla al alcance.

Mecanismo, con la herramienta de extracción de M-2C.2a (sin instrumentación nueva): ataques por turno de enemigos y compañeros, daño recibido por el protagonista y por los compañeros, y turnos sin ataque por reserva. El informe distingue el tipo de dato:

| Tipo de dato | Tratamiento |
|---|---|
| Ataques y daño registrados en eventos | Observados directamente |
| Reservas identificables en eventos | Observadas directamente |
| Motivos inferidos mediante muestreo | Deducidos, con sus supuestos |
| Turnos perdidos por falta de alcance antes de mover | No disponibles si no hay registro previo |

No se intenta una clasificación exhaustiva de turnos con datos que no la permiten.

Lo que se informa:
1. Qué bando provoca la subida de victorias (compañeros, enemigos o ambos), con la interacción `I`.
2. Si la pérdida de ataques enemigos aparece cuando solo se exige el alcance a los enemigos.
3. Si la asimetría (solo el protagonista necesita alcance) pesa algo en el equilibrio.
4. **Las series localizan el efecto, pero no demuestran su causa.** Si `player,enemy` reproduce casi toda la subida de E3, el efecto está en los enemigos, sin que eso pruebe que sea geometría legítima ni defecto del planificador. Una caída de ataques por turno mezcla acercarse (legítimo) con decisiones deficientes de la IA. Se mantiene el desenlace «no separable» aunque las diferencias de victorias sean grandes y claras.

**Parada y decisión.** Informe `docs/movimiento_m2d0_informe.md` con tablas y límites. La decisión (§4) se toma con Fernando y ChatGPT.

**Lo decisivo de la Fase 0:** saber si, con el alcance exigido, el planificador puede dejar al actor sin una acción ofensiva válida cuando sí existía una posición alcanzable desde la que atacar, distinguiéndolo del caso legítimo en que el presupuesto de movimiento aún no permite llegar. Si la lectura no permite saber con qué frecuencia ocurre cada caso, no es un defecto de la auditoría: basta con identificar qué dato falta y cómo capturarlo desde `test/tools/`, sin implementar la traza.

## 4. Qué se decide después

Con la Fase 0 y las series, se vuelve a los tres desenlaces de P2 (M-2C.2):

| Desenlace | Siguiente paso |
|---|---|
| El efecto es de la regla (geometría legítima) | Activar A3 por pasos, con validación en partida y líneas base nuevas |
| El efecto viene de turnos perdidos por la IA | Fase aparte de IA de movimiento con alcance exigido (D1), y después A3 |
| No se puede separar con estos datos | Traza de solo medición (diseño del paso 1.7) como M-2D.1; sin activar nada |

## 5. Compuerta de M-2D.0

1. Fase 0 entregada y revisada.
2. Seis series válidas (sin `git_dirty`, sin errores de script), 0 combates cortados, 0 invariantes rotas.
3. Comparaciones y mecanismo tabulados, con los límites declarados.
4. Informe escrito; commit de documentación separado; sin `push`.
5. **Parada.** M-2D.1 (traza o fase de IA) solo si Fernando lo pide.

## 6. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | `player,companion` no informa si el escenario no tiene compañeros | Fase 0 punto 5; se interpreta solo donde los hay |
| R2 | Las métricas de mecanismo no separan geometría de planificador | Se declara; entonces M-2D.1 (traza) |
| R3 | Series con `git_dirty` o error de script | No cuentan; se repiten |
| R4 | Una diferencia pequeña se presenta como efecto | Umbral de 7 puntos y marca «no concluyente» |
| R5 | El agente propone arreglar la IA durante el diagnóstico | Prohibido: se registra y se espera la decisión |
| R6 | Asumir que los efectos de enemigos y compañeros suman | Se calcula la interacción `I`; no se asume aditividad |
| R7 | Forzar una decisión de activación sin evidencia de causa | Se admite «no separable» y se propone M-2D.1 |
| R8 | Tratar cada combate de una cadena como observación independiente | La unidad de comparación en cadenas es la cadena completa |

**Autorizado ahora:** Fase 0 de lectura, inventarios y diseño (sin implementar) de la traza. **Después de revisar la Fase 0:** las seis series. **No autorizado:** implementar la traza, modificar el planificador, activar A3 en producción, A4, `kite`.
