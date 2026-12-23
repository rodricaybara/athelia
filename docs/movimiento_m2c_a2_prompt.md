# Athelia — M-2C A2: exigir alcance al protagonista (prompt de implementación)

Lee primero `docs/movimiento_m2c_a2_spec.md`, `docs/movimiento_m2c_a1_informe.md` y `docs/movimiento_m2c_medidas.md` (§8, A1a y A1b). Responde en español. Fernando trabaja en Windows/PowerShell.

## Alcance

El único cambio de producción es una línea de datos: `data/combat/range_rules.json` → `enforced_for: ["player"]`. **No se modifica `core/`, `ui/`, la IA ni otros ficheros de `data/`.** Si algo de la interfaz del alcance exigido no existe o no funciona, **para y avisa**: no se corrige dentro de A2. A3 y A4 quedan fuera. No hagas `push`. No hagas `commit` de `data/` hasta que Fernando confirme la validación en partida.

## Qué hacer ahora

**Empieza exclusivamente por el paso 1 (Fase 0) y para.** En la Fase 0 no modificas ningún fichero, no activas A2 ni siquiera en una copia, y no ejecutas la batería con el interruptor encendido. Entrega la auditoría y espera.

Después de que Fernando y ChatGPT revisen la auditoría y confirmen que el cambio se puede aplicar sin tocar código de producción, el orden es: paso 2 (activar solo en una copia y pasar la batería sin adaptar nada, para obtener la lista real de fallos) → **parada y revisión conjunta** de cada fallo, su causa y la adaptación propuesta → pasos 3 y 4 (adaptaciones aprobadas, `iam2c_a2_test`, series de humo) → paso 5 (validación manual de Fernando, sin commit definitivo hasta que confirme) → paso 6 (cierre, sin activar A3).

## Pasos

### 1. Fase 0 (comprobar el código real, no la documentación)

Con búsquedas, y dando el resultado en tu respuesta (sin escribir ficheros; irá después al informe):
1. Commit de partida, árbol limpio, y los valores actuales de `range_rules.json` y `movement_rules.json`.
2. Qué lee `enforced_for` y cómo se resuelve `is_range_enforced` por rol (`Combat`).
3. En el ViewModel y la vista: dónde se apaga el botón ofensivo por alcance (`COMBAT_REASON_RANGE` o el nombre real), de dónde salen los mensajes `OUT_OF_RANGE` y `NO_ATTACKER_CELL`, y la condición exacta del aviso «todavía no limita». Confirma que Defender y Huir no dependen del alcance.
4. Cómo se comporta `throw_rock` (`AREA`, alcance 3) y las habilidades `SELF` con el alcance exigido. En concreto, **cómo se mide el alcance en `AREA`** (centro del área o cada objetivo) y si el área puede ampliar el alcance de forma indebida; la prueba del paso 3 se escribe sobre ese comportamiento real.
5. Qué pruebas del repositorio comprueban que `enforced_for` esté vacío o que se ataque a cualquier distancia. Empieza por las del informe de A1 (`iam1c_test` 117 y 119, `iam2a_combat_test` 725, `iam2b_combat_test` 63) y busca las demás (`iam1c_arena_test`, `iam1b_arena_test`, `iam1a_combat`, `iam1b_combat`, `ia0c`, `ia3c`, `ia4c`). Es una lista de hipótesis por lectura de código, no definitiva.
6. Qué hacen hoy Defender y Huir (recursos que consumen, resolución, dependencia de objetivo o distancia), para que la prueba nueva compruebe su comportamiento normal y no solo la ausencia de `OUT_OF_RANGE`.

**Entrega de la Fase 0:** un resumen con lo encontrado en cada punto, si la interfaz de M-2B responde como se espera con el interruptor encendido (por lectura de código, sin ejecutarlo), y si ves algún motivo para no aplicar A2 sin tocar código de producción. **Para aquí.**

### 2. Activar en una copia y pasar la batería (solo tras la revisión de la Fase 0)

Trabaja en una copia fuera de la carpeta de Fernando. Aplica la línea de A2 y ejecuta las 38 escenas de IA y las 3 de integridad. **Entrega a Fernando la lista de pruebas que fallan**, con el motivo de cada una (qué dato de producción esperan, o qué asunción de «se ataca a cualquier distancia» rompe), la adaptación propuesta y qué cobertura equivalente queda. **Para y espera su aprobación.** Distingue un fallo real del intermitente conocido de `iam2r_continuations` (medida de 70 ms frente a 80; repetida sola suele pasar).

### 3. Adaptar y añadir pruebas (con la aprobación de Fernando)

- Las comprobaciones de producción pasan a esperar `["player"]` (y `["enemy", "companion"]` para el movimiento, ya adaptado en A1).
- Las que necesitan el interruptor vacío lo apagan dentro de la propia prueba, no en `data/`.
- No borres ninguna comprobación sin cobertura equivalente.
- Añade `test/iam2c_a2_test.tscn` con las pruebas de la spec §5 (en `throw_rock`, separa validación de la acción y resolución del área; en Defender y Huir, comprueba su comportamiento normal), y regístrala en `run_ia_tests.ps1` si procede.

### 4. Series de humo (estado de producción)

Árbol limpio salvo el cambio de A2. Sin argumentos de interruptores (vienen de `data/`). Misma semilla de siempre (1000).
- `--movement-policy=advance` y `hold`: `--scenario=all --n=20` y `chain_forest_lair --n=10`.
- `--movement-policy=none`: una serie corta. Se exige que **la serie termine** dentro de los topes de seguridad, no que cada combate acabe bien; sus cortados, `player_stuck` y rechazos son esperados y van aparte.
- Criterio: 0 combates cortados, 0 `player_stuck`, 0 invariantes rotas, 0 errores de script en `advance` y `hold`. **Distingue bloqueo real de inactividad táctica** (spec §6): `player_stuck` es el tope de 300 rechazos por combate; que `hold` no ataque porque no tiene objetivo a alcance y se quede en Defender o espera no es un bloqueo. Informa `waits` y turnos sin ataque aparte.
- No uses `--allow-dirty` en ninguna serie que cuente; si el runner rechaza el árbol por el cambio de A2, di cómo lo has resuelto (por ejemplo, serie sobre una copia con el cambio comprometido solo en esa copia).

### 5. Validación de Fernando

Entrega la lista de la spec §7 lista para marcar. **No comprometas el cambio de `data/`** hasta que Fernando confirme. Cuando confirme, haz dos commits separados (`data/` y `test/`); sin `push`.

### 6. Informe y cierre

Escribe `docs/movimiento_m2c_a2_informe.md` (en el repositorio, compromételo) con: commit de partida, resultados de la Fase 0, lista de pruebas adaptadas y su motivo, series de humo, resultados de la validación de Fernando, observaciones de usabilidad (selección automática de objetivo, asimetría con enemigos y compañeros) y pendiente. Añade la sección «A2» a `docs/movimiento_m2c_medidas.md` siguiendo el formato de A1a y A1b. **Para.** No abras A3 ni A4 ni M-2C.4.

## Reglas

- Una sola modificación relevante por paso; reversible con `git revert` (o `git restore` mientras no esté comprometida).
- Distingue siempre «probado en tu entorno» de «pendiente en Windows».
- Termina cada mensaje con lo que quede pendiente en Windows y, si procede, con una petición expresa a Fernando.
