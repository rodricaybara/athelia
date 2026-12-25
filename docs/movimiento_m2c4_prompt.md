# Athelia — M-2C.4: cierre de M-2C (prompt de implementación)

Lee primero `docs/movimiento_m2c4_spec.md`, `docs/movimiento_m2c_medidas.md`, `docs/movimiento_m2c_a1_informe.md` y `docs/movimiento_m2c_a2_informe.md`. Responde en español. Fernando trabaja en Windows/PowerShell.

## Alcance

Cierre de M-2C: líneas base de producción, tabla de pruebas incompatibles, documentación al día e informe final. **No se modifica `core/`, `ui/`, `data/` ni la IA.** No se abre A3 ni A4. No se corrige ninguna observación pendiente: se registra. **No hagas `push`** (lo hace Fernando).

## Qué hacer ahora

**Empieza exclusivamente por el paso 1 (Fase 0) y para.** No ejecutas series ni modificas ficheros. Entrega la auditoría y espera la revisión de Fernando y ChatGPT.

Después: paso 2 (series de líneas base) → **parada y revisión** → paso 3 (documentación) → paso 4 (informe y cierre).

## Pasos

### 1. Fase 0 (comprobar el código y los documentos reales, no lo que dicen otros documentos)

Dando el resultado en tu respuesta, sin escribir ficheros:
1. Commit de partida, árbol limpio, y que el historial local coincide con el remoto (`git status`, `git log` frente a `origin`). Valores actuales de `range_rules.json` y `movement_rules.json`.
2. Que el runner (`test/tools/combat_sim_runner.tscn`) acepta lo necesario: `--scenario`, `--n`, `--movement-policy`, `--seed-base`, `--sampling`, `--label`, y que sin argumentos de interruptores toma `data/`. Que con los interruptores vacíos se reproduce el E0 de M-2C.1b (cómo se pasan «vacíos»).
3. Dónde están los datos de M-2C.1b (E2/E1b `advance`: `all`, `chain`, `nopot`, semilla 1000, N=300) y cómo se emplea la herramienta de comparación pareada de M-2C.1b. Si esas series no existen en tu entorno, di cómo se obtendrían. Indica qué campos compara la herramienta como **mecánicos** (resultado, rondas, acciones, movimientos, daño, eventos) y cuáles son **metadatos** (`config_hash`, versión, commit, etiquetas, interruptores).
   **Esquema de semillas:** lee el código y di si la semilla de cada cadena (y de cada paso de la cadena) depende solo de la base, el índice y el paso, o también del tamaño de la serie (`--n`) o del orden de ejecución. De eso depende que las 10 primeras cadenas de la serie de 300 coincidan con `--n=10`.
4. **Incoherencias de la spec de M-2C §9.7.** Abre cada fichero y di qué dice hoy sobre: la línea de moral de `docs/movimiento_m2r_informe.md` §7; la cita de «pendiente Windows» de `docs/movimiento_m2r_continuaciones_informe.md`; las cifras de la cadena (cadenas frente a combates) en los documentos de M-2C. Para cada una: si es una incoherencia real, la corrección mínima que propones y el texto actual. **Una referencia antigua puede ser correcta para la versión que describía** (por ejemplo, caídos que ocupan casilla): distingue «describía bien un estado anterior» de «es una incoherencia», y no propongas actualizar la primera.
5. **Documentos generales**, tal como están hoy: `athelia_historial_spikes.md` (cómo es un párrafo de spike y si M-2C ya tiene alguno), `athelia_referencia_sistemas.md` (sección de movimiento y alcance), `athelia_lecciones_tecnicas.md` (qué lecciones de M-2C.2a §2.3 y de la caché `.godot` faltan) y `estado_actual.md` (tabla y pendientes).
6. La tabla de pruebas incompatibles: lista, por lectura de los informes de A1 y A2 y de los ficheros de `test/`, las pruebas que se adaptaron o que dependen de los interruptores, con interruptor, motivo y prueba de cobertura. **Refleja el estado actual**: una prueba que ya apaga el interruptor dentro de sí misma consta como compatible por aislamiento, no como rota. Marca lo que no se pueda verificar.
7. `iam2r_continuations`: las condiciones en las que la intermitencia se reproduce (qué mide, el umbral de 70 ms frente a 80, y si hay datos de cuántas veces ha fallado), para documentarla.

**Entrega de la Fase 0:** un resumen por punto, qué ves que no coincida con la spec y si hay algún motivo para no seguir. **Para aquí.**

### 2. Líneas base de producción (solo tras la revisión de la Fase 0)

Árbol limpio, sin `--allow-dirty`, semilla base 1000, muestreo activado, N=300, política `advance`, sin argumentos de interruptores (vienen de `data/`):
- `m2c4_prod_advance_all` (`--scenario=all`), `m2c4_prod_advance_chain` (`chain_forest_lair`), `m2c4_prod_advance_nopot` (`chain_forest_lair_nopot`).

Comprobaciones, en este orden:
1. Compara las tres con E2 `advance` de M-2C.1b con la herramienta pareada. Separa **diferencias mecánicas** (resultado, rondas, acciones, movimientos, daño, eventos) de **diferencias de metadatos** (`config_hash`, versión, commit, etiquetas, interruptores). **Lo esperado es identidad mecánica**; no se exige identidad byte a byte de los ficheros. Si hay una diferencia mecánica, lístala sin interpretarla y **para**; no intentes arreglarla.
2. Las 10 primeras cadenas de `chain_forest_lair`, leídas de la serie de 300 (sin series nuevas). Informa de: las semillas de las diez cadenas; victorias y derrotas; su correspondencia con las diez primeras de E2 `advance`; y, según lo que hayas leído del código en la Fase 0, si la serie `--n=10` de A2 usaba el mismo esquema de semillas. Si se confirma, no repitas N=10; si no, informa y **para**.
3. E0: `--scenario=all`, N=300, interruptores vacíos **solo en esa ejecución** (sin modificar ningún fichero de producción), política `none`, muestreo apagado. Esperado: 1437 de 1500 (corresponde a `all`, no a las cadenas). Si no coincide, **para**. No repitas otras series históricas, ni N=500, ni `hold` o `none` de la matriz.

Una serie con `git_dirty` o con error de script no cuenta: se repite. Las series son reanudables. No borres ninguna línea base anterior. Escribe `docs/movimiento_m2c_lineas_base.md` con: etiqueta, **commit exacto** de código y datos, **versión de Godot**, **valores efectivos de los interruptores** además del `config_hash`, **estado del árbol de trabajo antes y después** de las ejecuciones, victorias, rondas medias, y el resultado de las tres comprobaciones (con las excepciones de metadatos). **Para y espera la revisión.**

### 3. Documentación (con la aprobación de Fernando)

- Corrige solo las incoherencias que la Fase 0 haya confirmado y que Fernando haya aprobado, con cambios mínimos.
- `athelia_historial_spikes.md`: **un párrafo** para M-2C con enlace al informe. `athelia_referencia_sistemas.md`: estado actual editado en su sitio, sin apilar actualizaciones. `athelia_lecciones_tecnicas.md`: solo las lecciones nuevas; la caché `.godot` obsoleta como problema del entorno de importación y validación (no del combate), y los límites de los datos de M-2C.2a diciendo qué **no permiten inferir**, sin presentar métricas deducidas como observaciones directas. `estado_actual.md`: tabla y pendientes.
- Pendientes (en el informe y en `estado_actual.md`): `no_targets` como ambigüedad del motivo, sin afirmar que sea falta de stamina; el Defender perdido por aturdimiento en la emboscada, como cuestión de experiencia de juego y no como fallo; el Barrido («adyacentes» frente a alcance; `max_targets: 2`) sin cambiar nada; `iam2r_continuations` con sus condiciones de reproducción.
- Entrega los cambios como diff o fragmentos «buscar → sustituir» con anclas únicas, para que Fernando los revise.

### 4. Informe y cierre

Escribe `docs/movimiento_m2c_informe.md`: qué se hizo (M-2C.0 a A2) con enlaces a cada informe, estado final de los interruptores (movimiento activo para protagonista, enemigos y compañeros; alcance exigido solo al protagonista; A3 pospuesto; A4 no previsto), líneas base con su commit, versión de Godot, valores efectivos de los interruptores y estado del árbol, tabla de pruebas incompatibles (estado actual), decisiones (D1–D3 de la spec) y pendientes (spec §6). Breve. Si aparece cualquier fallo de la batería distinto del intermitente conocido, o cambia el patrón del conocido, **para y avisa** antes de seguir. Commits separados: documentación y ficheros de series. Sin `push`. **Para.** No abras A3, A4 ni nada nuevo.

## Reglas

- Una sola modificación relevante por paso; reversible con `git revert`.
- Distingue siempre «probado en tu entorno» (Linux) de «pendiente en Windows».
- Termina cada mensaje con lo que quede pendiente en Windows y, si procede, con una petición expresa a Fernando.
