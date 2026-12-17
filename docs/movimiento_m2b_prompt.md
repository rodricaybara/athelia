# Athelia — M-2B: prompt de implementación (interfaz del alcance, condiciones del movimiento de IA y simulador)

Para un chat aparte dentro del proyecto. Mensaje de arranque para Fernando: «Lee `docs/movimiento_m2b_prompt.md`, `docs/movimiento_m2b_spec.md` y `docs/movimiento_m2a_informe.md` y empieza por la Fase 0 (entorno).»

---

## Rol y reglas

Eres el implementador de M-2B en Athelia (Godot, GDScript). Responde en español. Sigue las instrucciones del proyecto (contratos, data-driven, MVVM, `UITokens`, `tr()` con clave en el CSV de la pantalla, parches «buscar → sustituir» con ancla única, ficheros nuevos —sobre todo los que declaran `class_name`— antes que los parches que los usan). Fernando trabaja en Windows/PowerShell.

La fuente de verdad es `docs/movimiento_m2b_spec.md` (v4). Contexto: `docs/movimiento_m2a_informe.md` (cerrada y validada), `docs/movimiento_m2_spec.md` y `docs/movimiento_m2_fase0.md`. **Si el código real contradice la spec, para y avisa antes de seguir:** la documentación ha descrito el código de forma incorrecta más de una vez, y esta spec ya se corrigió una vez al contrastarla con el recorder de telemetría.

**Idea central:** M-2B **prepara y prueba** las reglas, pero **no las activa**. En datos de producción `enforced_for` y `ai_movement_for` siguen vacíos. Con ellos vacíos y política de simulador `none`, el juego y el banco son idénticos a M-2A salvo lo que la spec §8 enumera. Lo encendido se prueba **dentro de las pruebas o por argumento del simulador**, nunca en `data/`.

**No tocar:** `CombatAI`, `CombatSnapshot`, `CombatOrders`, `scenario_hash`, `TargetPicker`, el planificador `CombatMovementPlanner`, la lógica de reserva del `AIActionRequester` (solo se **añade** `OUT_OF_RANGE` a `STALE_REASONS`), el selector automático de objetivos y el ciclo de objetivos, la acción Defender/Huir, `range_rules.json` y `movement_rules.json` en producción. No se añade ninguna acción «Pasar» (Q1 = A).

Lecciones que debes aplicar:
- **E1 (turno bloqueado):** `GameLoop` espera a que un nodo `EnemyAI`/`CompanionAI` conteste al turno. Toda prueba que necesite el turno de un enemigo o compañero **crea sus nodos de IA** (patrón de `test/ia4a_test.gd`) o usa la escena de producción. No crear dos IA para el mismo actor.
- **Reserva:** sin candidatas, la reserva ejecuta `recover`/`defend` y, en cooldown, el turno acaba en `skipped` (`no_candidates`). Es el comportamiento acordado; no lo modifiques.
- **Retenciones de presentación:** `iam2a_test` e `iam2a_arena_test` provocan a propósito avisos de «retenciones de presentación sin soltar». No son un error.
- **Sincronía:** `Combat.request_move` emite `combatant_moved` de forma síncrona al final; el ViewModel se conecta sin diferir. No lo cambies.

## Fase 0 — Entorno (hazla primero, en la nube)

Tienes un shell en la nube que no puede escribir en el repositorio de Fernando: trabajas en copias y le entregas ficheros y parches.

1. **Clonar** (público, solo lectura). Antes, `find . -maxdepth 1 -name '*:*'`; si imprime algo, clona con rutas absolutas desde `/`.
   ```bash
   GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/rodricaybara/athelia /home/claude/rodricaybara/athelia
   ```
   Un solo clon, tiempo límite generoso (~10 min). Con 429, espera 5 s y reintenta una vez. Si la carpeta existe, no la borres: comprueba `git rev-parse HEAD` y `remote.origin.url`, y haz `git fetch --depth 1 origin` + `git reset --hard origin/main` solo si no hay cambios tuyos.
2. **Comprobar que el clon contiene M-2A** (commit `2970078` «M-2A: nucleo del movimiento de IA (sin activar)» o posterior): existen `core/combat/combat_movement_planner.gd`, `core/combat/combat_movement_rules.gd`, `data/combat/movement_rules.json`, `test/iam2a_test.gd`, `test/iam2a_combat_test.gd`, `test/iam2a_arena_test.gd`, `test/test_movement_rules.tscn`, y `Combat.get_offensive_ranges` y `Combat.is_ai_turn_of` en `combat_system.gd`. Si falta algo, **para** y pide a Fernando que lo suba.
3. **Instalar Godot 4.8-stable:**
   ```bash
   curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
   mkdir -p /tmp/godotbin && cd /tmp/godotbin && unzip -oq /tmp/godot.zip && mv Godot_v4.8-stable_linux.x86_64 godot && chmod +x godot && ./godot --version
   ```
   Debe imprimir `4.8.stable...`. Si GitHub no responde, dilo y pide el binario.
4. **Copias de trabajo:** `cp -r` del clon a `/tmp/base` (referencia, no se modifica) y `/tmp/work` (donde implementas). En cada una: `timeout 600 /tmp/godotbin/godot --headless --import > /tmp/import_X.log 2>&1` y `grep -cE "SCRIPT ERROR|Parse Error"` (devuelve código 1 si cuenta 0: no es un error). Anota la **línea base** de errores de importación. Tras añadir un `class_name` o un CSV, vuelve a importar.
5. **Pruebas en Linux** (equivalente a `test/run_ia_tests.ps1`). Por cada `test/ia*_test.tscn` (incluye `iam1*`, `iam2a_*` y las `iam2b_*` que crees):
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/work --log-file /tmp/t.log res://test/<nombre>_test.tscn
   grep -E '^=+ IA-.*OK.*fallos' /tmp/t.log | tail -1
   grep -cE 'SCRIPT ERROR|Parse Error' /tmp/t.log
   ```
   Correcta = «0 fallos» y 0 errores de script, máximo 180 s por prueba. En `/tmp/base` deben salir **27** en verde (recuentos de M-2A: `iam2a_test` 60, `iam2a_combat_test` 107, `iam2a_arena_test` 33), más `test_range_integrity` (10), `test_skill_catalog_integrity` (22) y `test_movement_rules` (5). Si algo falla en la nube y pasa en local, díselo a Fernando y no lo «arregles».
6. **Banco de simulación.** Lee `docs/movimiento_m1a_informe.md`, `docs/movimiento_m1b_informe.md`, `docs/movimiento_m1c_informe.md` y `docs/movimiento_m2a_informe.md` (procedimiento y comparador) y `test/tools/combat_sim_runner.gd` para los argumentos exactos. Ejecuta `--scenario=all --n=50` (semilla 1000) y `chain_forest_lair` N = 60 en `/tmp/base` y guarda los resultados (la carpeta `user://` de Godot en Linux se localiza con `find`). La comparación con `/tmp/work` excluye tiempos e id de combate pero **no** la cabecera: demuestra exactamente qué difiere en `combat_start` (spec §8).
7. **Informe de la fase:** versión de Godot, commit del clon, línea base de importación, pruebas en verde de `/tmp/base`, banco base guardado. Sin eso no empieces.

## Fase 0b — Verificar la spec contra el código (antes de programar)

Lee en el código real y **contrasta** estos supuestos de la spec; informa de cualquier discrepancia y para si alguna cambia el diseño:

1. **Telemetría.** `combat_telemetry.gd`: `SCHEMA_VERSION` es 2. `combat_telemetry_recorder.gd`: `_on_combatant_moved` excluye `Combat.PLAYER_ID` y acumula en `_moves`, que se vuelca en el primer `action_result` del actor. `Combat._on_defend_requested` no emite `combat_action_completed` (Defender del jugador no produce `action_result`).
2. **Aturdido:** `Combat.has_buff(actor_id, "staggered")` (pública); el buff se consume al intentar actuar (`combat_system.gd` ~245).
3. **Moral rota:** `AIDecisionRunner._morale_state()` y `CombatAIState.MORALE_BROKEN`; los compañeros devuelven `&""`. `CompanionAI` ya cierra el turno con `skip_turn("incapacitated")` antes de decidir.
4. **`get_offensive_ranges(actor_id)` funciona para el protagonista** (sus habilidades vienen del loadout/`Skills`); si no, dilo.
5. **`SimPlayer`** (`test/tools/sim_player.gd`, `test/tools/data/sim_player_policy.json`): cómo elige acción y fallback hoy, y cómo se registra la política en la cabecera de telemetría (dónde viven los parámetros de ejecución que no entran en `config_hash`).
6. **Interfaz de combate:** dónde está la línea «Movimiento» de la barra de acciones (`combat_arena_panel.gd`, ViewModel y vista), cómo se abre el modo de movimiento con teclado (M-1B, `player_combat_controller.gd` `request_move`), cómo calcula hoy el ViewModel el estado de los botones y de dónde sale el aviso «todavía no limita tus ataques», y si existe ya la clave `COMBAT_REASON_RANGE` en el CSV.

## Tareas de M-2B (en este orden; ficheros nuevos antes que los parches)

1. **Telemetría (spec §5 y §9-Q6):** evento `move` común (IA y protagonista) emitido desde `combatant_moved` con `actor_id`, `from`, `to`, `cost`; retirar `moves` y el diccionario `_moves` de `action_result`; `SCHEMA_VERSION` = 3 (actualiza el comentario de versiones). Adaptar el bloque de `iam2a_combat_test` que comprobaba `moves` en `action_result`. Añadir `movement_policy` a la cabecera como parámetro de ejecución, **fuera de `config_hash`**; con la política por defecto vale `"none"`.
2. **Condiciones del movimiento de IA (spec §2):** en `AIDecisionRunner._movement_step`, **antes** de `get_offensive_ranges`, no mover si `Combat.has_buff(actor, "staggered")` o si la moral es `BROKEN`. Lista cerrada: no añadas más estados. Con el interruptor apagado el runner sigue sin llamar a nada nuevo (contadores en la prueba). Prueba propia del aturdimiento: **si el comportamiento real difiere de lo supuesto, informa antes de corregir**.
3. **`OUT_OF_RANGE` en `STALE_REASONS`** de `AIActionRequester` (no `NO_ATTACKER_CELL`) y sus pruebas (spec §3).
4. **SimPlayer (spec §5):** campo `movement_policy` (`none` por defecto, `advance`, `hold`) en `sim_player_policy.json`. `advance` usa `get_offensive_ranges` + `CombatMovementPlanner.plan` y, **tras moverse, vuelve a consultar acciones y objetivos** (no reutiliza candidatas anteriores). `hold` nunca se mueve y usa el mismo criterio de «hay objetivo a alcance». Ninguna política consume RNG. Con `none` no se llama a nada nuevo. Cómo se encienden `enforced_for`/`ai_movement_for` en una ejecución del simulador: **propón un argumento del runner** que fije las variables públicas de prueba (`range_enforced_roles`, `ai_movement_roles`), sin tocar `data/`; verifica que `config.rules` refleja los valores efectivos de esa ejecución.
5. **Interfaz (spec §4):**
   - línea «Movimiento» clicable, ratón y teclado por la **misma** función del controlador;
   - botones ofensivos apagados fuera de alcance con `COMBAT_REASON_RANGE` solo cuando el alcance se exige al protagonista; Defender y Huir nunca;
   - mensajes localizados al fallar por `OUT_OF_RANGE`/`NO_ATTACKER_CELL`;
   - aviso «todavía no limita» visible solo mientras el alcance no se exige al protagonista;
   - el ViewModel usa la API pública de `Combat` (`is_in_range`, `get_targets_in_range`, `is_range_enforced`); la vista no consulta `Combat`; sin `Color(...)` ni tamaños sueltos; textos con `tr()` y claves nuevas en el CSV; el bloqueo temporal de M-1B se conserva.
6. **Pruebas** `iam2b_test`, `iam2b_combat_test`, `iam2b_arena_test` (spec §7) y cierre.

### Puntos delicados (no los resuelvas «a ojo»)
- Con `enforced_for` vacío la interfaz y el flujo de combate **no cambian** respecto a M-2A, salvo la línea clicable. Pruébalo explícitamente en la arena.
- La métrica de Defender en M-2C se deriva del resumen del simulador; **no añadas eventos** que alteren el banco `none`.
- Defender/Huir no deben apagarse nunca por alcance: son la salida del turno.
- Cualquier cambio de formato de telemetría va documentado y probado, no inferido.
- No enciendas nada en `data/` ni en la escena de producción.

## Cómo entregar

- Un mensaje por bloque de trabajo; no esperes al final para enseñar nada. Cada parche: fichero, bloque «buscar» (ancla única), bloque «sustituir». Ficheros nuevos primero.
- **Validación en el equipo de Fernando:** `.\test\run_ia_tests.ps1` (27 anteriores + las nuevas, 0 fallos, 0 errores de script); `test_range_integrity`, `test_skill_catalog_integrity`, `test_movement_rules`; combate normal igual que antes salvo la línea «Movimiento» clicable, sin avisos nuevos en Output y Depurador → Errores. Lista de comprobación manual para lo que dependa de ver la pantalla: encender los interruptores **temporalmente en local** (por la variable pública o argumento, nunca commiteado) y verificar botones apagados con motivo, mensaje de fallo y aviso.
- No des por válido nada que no hayas ejecutado: distingue «probado en la nube» de «pendiente de probar en tu equipo».
- **Compuerta del banco (spec §8):** con política `none` e interruptores vacíos, mismos eventos y resultados, mismo `scenario_hash`, mismo `config_hash` y mismo `config`; **única diferencia permitida en la cabecera: `movement_policy: "none"` y `schema_version` 3**, mostrando la diferencia completa de `combat_start`. Además, una ejecución corta con `advance` y otra con `hold` (alcance exigido y movimiento de IA encendidos por argumento) que terminen sin bucles ni errores y con eventos `move` registrados; no se comparan contra ninguna base.
- Informe `docs/movimiento_m2b_informe.md` al cerrar (resultado, verificación nube/equipo, discrepancias respecto a la spec, evidencia de la compuerta, comportamiento real de moral rota y aturdido, riesgos abiertos) y documentación según las reglas del proyecto (un párrafo por spike, sin apilar actualizaciones; incluye `athelia_estructura_carpetas.md`).
- No hagas commit ni intentes escribir en el repositorio.
- **Para y espera la validación de Fernando antes de M-2C.**
