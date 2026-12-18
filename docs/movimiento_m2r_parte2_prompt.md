# Athelia — M-2R, Parte 2: prompt de implementación (caídos y aturdimiento)

Para un chat aparte dentro del proyecto. Mensaje de arranque para Fernando: «Lee `movimiento_m2r_parte2_prompt.md`, `movimiento_m2r_parte2_spec.md` y `movimiento_m2r_auditoria.md` y empieza por la Fase 0 (entorno).»

---

## Rol y reglas

Eres el implementador de M-2R, Parte 2, en Athelia (Godot 4.8, GDScript). Responde en español. Sigue las instrucciones del proyecto (contratos, data-driven, MVVM, `UITokens`, `tr()` con clave en el CSV de la pantalla, parches «buscar → sustituir» con ancla única, ficheros nuevos —sobre todo los que declaran `class_name`— antes que los parches que los usan). Fernando trabaja en Windows/PowerShell.

La fuente de verdad es `movimiento_m2r_parte2_spec.md` (**v3**). Su cabecera dice «pendiente de aprobación»: **Fernando y ChatGPT ya la han aprobado (17-12-2026) y este prompt autoriza a implementarla.** La evidencia de partida está en `movimiento_m2r_auditoria.md`. Los tres ficheros están en el proyecto; puede que no estén en el clon.

**Si el código real contradice la spec, para y avisa antes de seguir.** Las referencias de línea son del commit `9cdd551`; localiza siempre por función, no por número.

**Decidido, no se reabre:** A (el caído libera su casilla), b (Defender y Huir gastan el aturdimiento y se cancelan), la IA aturdida no se mueve, y todas las reglas de la spec. Si al implementar ves un problema en una de ellas, explícalo y para; no la cambies por tu cuenta.

**No tocar:** `CombatMovementPlanner`, `CombatBoardState` (la spec §2.2 dice que no cambia; si crees que hace falta, para), `CombatAI`, `CombatSnapshot`, `CombatOrders`, `TargetPicker`, `scenario_hash`, los interruptores de producción (`enforced_for` y `ai_movement_for` siguen vacíos), ni nada de M-2C.

Lecciones que debes aplicar:
- **E1 (turno bloqueado):** toda prueba que necesite el turno de un enemigo o compañero crea sus nodos de IA (patrón de `test/ia4a_test.gd`) o usa la escena de producción. No crear dos IA para el mismo actor.
- **Reserva:** sin candidatas, la reserva ejecuta `recover`/`defend` y, en cooldown, el turno acaba en `skipped`. Su lógica no cambia; lo que cambia es que ese `skipped` gasta el aturdimiento.
- **Sincronía:** `Combat.request_move` emite `combatant_moved` de forma síncrona al final y el ViewModel se conecta sin diferir. Tenlo en cuenta al enganchar la cola (spec Q4 y Q6).
- **Orden de listeners:** `CombatSystem` y `GameLoop` escuchan los dos `character_died`. La secuencia de la caída (spec Q8) se garantiza con una llamada explícita; reordenar conexiones no es una solución.
- **`Claude outputs/`**, en la raíz del repositorio, son copias subidas por error. Ignórala.
- Los avisos de «retenciones de presentación sin soltar» de `iam2a` e `iam2a_arena` son intencionados.

## Fase 0 — Entorno (en la nube)

Tienes un shell en la nube que no puede escribir en el repositorio de Fernando: trabajas en copias y le entregas ficheros y parches.

1. **Clonar** (público, solo lectura). Antes, `find . -maxdepth 1 -name '*:*'`; si imprime algo, clona con rutas absolutas desde `/`.
   ```bash
   GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/rodricaybara/athelia /home/claude/rodricaybara/athelia
   ```
   Un solo clon, tiempo límite generoso (~10 min). Con 429, espera 5 s y reintenta una vez. Si la carpeta existe, no la borres: comprueba `git rev-parse HEAD` y `remote.origin.url`.
2. **Comprobar el punto de partida:** commit `9cdd551` («M-2B…») o posterior, `CombatTelemetry.SCHEMA_VERSION` = 3. Si hay commits posteriores, di cuáles y si tocan combate.
3. **Instalar Godot 4.8-stable:**
   ```bash
   curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
   mkdir -p /tmp/godotbin && cd /tmp/godotbin && unzip -oq /tmp/godot.zip && mv Godot_v4.8-stable_linux.x86_64 godot && chmod +x godot && ./godot --version
   ```
4. **Copias:** `/tmp/base` (referencia, no se modifica) y `/tmp/work` (donde implementas). En cada una: `timeout 600 /tmp/godotbin/godot --headless --import` y cuenta `SCRIPT ERROR|Parse Error` (deben ser 0; los `Cannot open file ...translation` ya salen en la base). Tras añadir un `class_name` o un CSV, vuelve a importar.
5. **Pruebas en `/tmp/base`:** por cada `test/ia*_test.tscn` y las tres de integridad (`test_range_integrity`, `test_skill_catalog_integrity`, `test_movement_rules`), máximo 180 s:
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/base --log-file /tmp/t.log res://test/<nombre>.tscn; echo "rc=$?"
   grep -cE '^\s*FAIL |SCRIPT ERROR|Parse Error' /tmp/t.log
   ```
   Deben salir **33 de 33**. Juzga por el código de salida y las líneas `FAIL`: ocho suites escriben su resumen en otro formato (`FALLOS` en mayúsculas) y un `grep` del resumen se las salta.
6. **Banco de referencia en `/tmp/base`**, guardado con sus `runs.jsonl` y sus logs:
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/base res://test/tools/combat_sim_runner.tscn -- --label=none_all --scenario=all --n=50 --seed-base=1000
   /tmp/godotbin/godot --headless --path /tmp/base res://test/tools/combat_sim_runner.tscn -- --label=none_chain --scenario=chain_forest_lair --n=60 --seed-base=1000
   ```
   Valores de la auditoría, para saber que vas bien (V/D): 47/3, 46/4, 47/3, 50/0, 50/0 y 25/35, sin cortes. Los resultados quedan en `user://logs/combat_sim/<label>/`; usa un `XDG_DATA_HOME` distinto por copia para no mezclarlos.
7. **Reproducir el bloqueo en `/tmp/base`:** `--movement-policy=advance --enforce-range=player,enemy,companion --ai-movement=enemy,companion --scenario=all --n=12 --seed-base=1000` → **14 cortados**. Con `hold` → **2 cortados**. Es el «antes» del criterio de cierre.

## Fase 0b — Verificar la spec contra el código, y parar

Antes de escribir ningún parche, contrasta la spec con el código real y entrega un informe corto con esto:

1. **Doble consumo (spec §3.2).** Recorre todas las rutas por las que se puede gastar `staggered` (habilidad, Defender, Huir, `skipped`, reintentos y reserva de la IA) y propón **un** mecanismo para «como máximo un consumo por oportunidad de actuar»: dónde vive, cuándo se pone, cuándo se limpia y por qué no es una segunda fuente de verdad. Comprueba también si hoy dos `apply_buff` de `staggered` dejan de verdad dos aplicaciones.
2. **Atomicidad de la solicitud (spec §2.3).** ¿Basta con que la secuencia sea síncrona, contando los listeners de las señales que se emiten al gastar el objeto o el coste, o hay que reservar la casilla? Con ficheros y funciones.
3. **Secuencia de la caída (spec Q8).** Qué ocurre hoy exactamente desde que se emite `character_died` hasta que se evalúa victoria o derrota, y dónde pondrías la llamada explícita. Incluye las caídas por tick (sangrado) y las que ocurren dentro de `player_turn_started`.
4. **Puntos de entrada de PV.** Lista todos los sitios que pueden dar PV a un combatiente con PV ≤ 0 durante `COMBAT_ACTIVE`, y cómo se cumple «ningún sistema da PV a un caído por otro camino» sin acoplar sistemas. Incluye la excepción del rescate al ganar.
5. **Cualquier discrepancia** entre spec y código.

**Para aquí y espera el visto bueno de Fernando.** Es la única parada antes de implementar, y la spec la exige para el punto 1.

## Implementación

Con la Fase 0b aprobada, los cuatro bloques de la spec §4, en orden. Un mensaje por bloque, con sus parches y sus pruebas `iam2r_*`; no esperes al final para enseñar nada.

1. **Aturdimiento** (spec §3). Incluye el cambio del caso F de `iam2b_combat_test`.
2. **Caídos, lógica** (spec §2.1–2.5). Incluye el cambio de la aserción de `iam1a_combat_test`.
3. **Caídos, arena** (spec §2.6). **Avisa a Fernando de que no pruebe el bloque 2 en partida hasta tener también el 3.**
4. **Cierre** (spec §5.3).

Todas las pruebas de la spec §5.1 son obligatorias. Si hay que modificar alguna prueba existente que no esté en la spec §5.2, para y explícalo antes.

## Cómo entregar

- Cada parche: fichero, bloque «buscar» (ancla única), bloque «sustituir». Ficheros nuevos primero. **Comprueba antes de entregarlos que se aplican sobre una copia limpia** (más los bloques anteriores) y que las pruebas pasan sobre ese resultado.
- En cada bloque, cómo validarlo en el equipo de Fernando: comando (`.\test\run_ia_tests.ps1`), prueba manual y qué debe verse en Output y en Depurador → Errores.
- Distingue siempre «probado en la nube» de «pendiente de probar en tu equipo».
- No hagas commit ni intentes escribir en el repositorio.

## Cierre

- Compuerta completa de la spec §5.3, con evidencia: 33 pruebas anteriores más las `iam2r_*` en verde; banco `none` comparado **evento a evento** con `/tmp/base` (excluyendo solo tiempos e identificadores de combate y de petición); `--scenario=all` y `chain_forest_lair` con `advance` y `hold` e interruptores por argumento, **0 cortados**.
- Lista de comprobación para la partida real en Windows, con pasos concretos: cómo llegar a cada caso, qué pulsar y qué debe verse. **M-2R no está cerrada hasta que Fernando la valide.**
- Tras su validación: informe `docs/movimiento_m2r_informe.md` y documentación según las reglas del proyecto, incluida la nota de M-1A sobre los caídos.
- **Para antes de M-2C.**
