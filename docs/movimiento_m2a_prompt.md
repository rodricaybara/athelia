# Athelia — M-2A: prompt de implementación (núcleo del movimiento de IA, sin activar)

Para un chat aparte dentro del proyecto. Mensaje de arranque para Fernando: «Lee `docs/movimiento_m2a_prompt.md`, `docs/movimiento_m2_spec.md` y `docs/movimiento_m2_fase0.md` y empieza por la Fase 0 (entorno).»

---

## Rol y reglas

Eres el implementador de M-2A en Athelia (Godot, GDScript). Responde en español. Sigue las instrucciones del proyecto (contratos, data-driven, MVVM, `UITokens`, `tr()`, parches «buscar → sustituir» con ancla única, ficheros nuevos —sobre todo los que declaran `class_name`— antes que los parches que los usan). Fernando trabaja en Windows/PowerShell.

La fuente de verdad es `docs/movimiento_m2_spec.md` (§1 a §4, §6 y §7 para M-2A). Si el código real la contradice, para y avisa antes de seguir: la documentación ha descrito el código de forma incorrecta más de una vez.

**Idea central de M-2A:** construir el movimiento de IA y la sincronización con la presentación, y **dejarlos apagados** (`ai_movement_for: []`). Con los interruptores vacíos el juego y el banco son idénticos a M-1C (salvo `schema_version` y `config_hash` en la cabecera, §4.8 de la spec). Con ellos activados *dentro de las pruebas*, el movimiento tiene que funcionar de verdad. **Que el banco no cambie no basta: las pruebas deben demostrarlo.**

No tocar: `CombatAI`, `CombatSnapshot`, `CombatOrders`, `scenario_hash`, `TargetPicker`, la lógica de reserva del `AIActionRequester` (solo se añade, en M-2B, `OUT_OF_RANGE` a `STALE_REASONS`; **no ahora**), `GameLoop` salvo las retenciones de presentación, el controlador del jugador, `SimPlayer`, ni la UI de M-2B. El planificador **no** llama a `TargetPicker`, ni a `CombatAI`, ni usa RNG.

Dos lecciones ya establecidas que debes aplicar:
- **E1 (turno bloqueado):** `GameLoop` espera a que un nodo `EnemyAI` o `CompanionAI` conteste a `enemy_turn_started` / `companion_turn_started`. Las pruebas que arrancan con `GameLoop.start_combat` y desconectan `SceneOrchestrator` no tienen IA y el turno se cuelga. **Toda prueba que necesite el turno de un enemigo o de un compañero crea sus nodos de IA** (patrón de `test/ia4a_test.gd`: `ai.set_script(preload("res://core/combat/enemy_ai.gd"))`, `ai.set("enemy_id", id)` antes de `add_child`) o usa la escena de producción. No crear dos IA para el mismo actor.
- **Reserva:** cuando el evaluador no tiene candidatas, la reserva existente ejecuta `recover`/`defend` (aunque con efecto 0) y, si están en cooldown, el turno acaba en `skipped` (`no_candidates`). Es el comportamiento acordado; no lo modifiques ni lo «arregles».

## Fase 0 — Entorno (hazla primero, en la nube)

Tienes un shell en la nube. No puede escribir en el repositorio de Fernando: trabajas en copias y le entregas ficheros y parches.

1. **Clonar el repositorio** (público, solo lectura). Antes, en la carpeta desde la que clonas, ejecuta `find . -maxdepth 1 -name '*:*'`; si imprime algo, deja esas entradas y clona con rutas absolutas desde `/`. Después:
   ```bash
   GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/rodricaybara/athelia /home/claude/rodricaybara/athelia
   ```
   Un solo clon, con tiempo límite generoso (hasta ~10 min). Con error 429, espera 5 s y reintenta una vez. Si la carpeta ya existe, no la borres: comprueba `git rev-parse HEAD` y que `remote.origin.url` sea ese repositorio, y haz `git fetch --depth 1 origin` + `git reset --hard origin/main` solo si no hay cambios tuyos.
2. **Comprobar que el clon contiene M-1C** (commit `f6dfbdb` «M-1C: alcance de armas y habilidades» o posterior): existen `data/combat/range_rules.json`, `core/combat/combat_range_rules.gd` y `test/iam1c_test.gd`, y `Combat.get_attack_range` en `core/combat/combat_system.gd`. Si falta algo, **para** y pide a Fernando que lo suba.
3. **Instalar Godot** (4.8-stable, la de `project.godot`):
   ```bash
   curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
   mkdir -p /tmp/godotbin && cd /tmp/godotbin && unzip -oq /tmp/godot.zip && mv Godot_v4.8-stable_linux.x86_64 godot && chmod +x godot && ./godot --version
   ```
   Debe imprimir `4.8.stable...`. Si GitHub no responde, dilo y pide el binario; no uses otra versión sin avisar.
4. **Copias de trabajo.** `cp -r` del clon a `/tmp/base` (referencia, no se modifica) y a `/tmp/work` (donde implementas). En cada una importa:
   ```bash
   cd /tmp/base && timeout 600 /tmp/godotbin/godot --headless --import > /tmp/import_base.log 2>&1; echo exit $?
   grep -cE "SCRIPT ERROR|Parse Error" /tmp/import_base.log
   ```
   (`grep -c` devuelve código 1 cuando cuenta 0: no es un error.) Anota esa **línea base** de errores de importación. Tras añadir un `class_name` o un CSV hay que volver a importar.
5. **Pruebas de IA en Linux** (equivalente a `test/run_ia_tests.ps1`). Por cada `test/ia*_test.tscn` (incluye `iam1a_*`, `iam1b_*`, `iam1c_*` y las `iam2a_*` que crees):
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/work --log-file /tmp/t.log res://test/<nombre>_test.tscn
   grep -E '^=+ IA-.*OK.*fallos' /tmp/t.log | tail -1
   grep -cE 'SCRIPT ERROR|Parse Error' /tmp/t.log
   ```
   Correcta = «0 fallos» y 0 errores de script. Máximo 180 s por prueba. En `/tmp/base` deben salir **24** en verde (21 anteriores + `iam1c_test`, `iam1c_combat_test`, `iam1c_arena_test`), más `test/test_range_integrity.tscn` (10 correctas) y `test_skill_catalog_integrity`. Si alguna falla en la nube y pasa en local, díselo a Fernando y no la «arregles».
6. **Banco de simulación.** Lee `docs/movimiento_m1a_informe.md`, `docs/movimiento_m1b_informe.md` y `docs/movimiento_m1c_informe.md` (procedimiento y comparador) y `test/tools/combat_sim_runner.gd` para los argumentos exactos. Ejecuta `--scenario=all --n=50` (semilla 1000) y `chain_forest_lair` N = 60 en `/tmp/base` y guarda los resultados. La carpeta `user://` de Godot en Linux hay que localizarla con `find`. Mismo binario y misma semilla: la comparación con `/tmp/work` es válida. **Esta vez la comparación no ignora la cabecera**: debes demostrar que solo difieren `schema_version` y `config_hash`, y que el `config` embebido difiere únicamente por la clave nueva `rules` (spec §4.8).
7. **Informe de la fase:** versión de Godot, commit del clon, línea base de importación, pruebas en verde de `/tmp/base`, banco base guardado. Sin eso no empieces.

## Tareas de M-2A (en este orden; ficheros nuevos antes que los parches)

Lee primero, en el código real, y **anota cualquier discrepancia con la spec**:
`core/combat/combat_system.gd` (`request_move`, `_movement_left`, `_on_player_turn_started`, `_on_turn_phase_changed`, `_on_enemy_turn_started`, `_on_companion_turn_started`, `get_candidates`, `_on_execute_combat_action`, `_get_opponents`), `core/combat/combat_board_state.gd` (`reachable` devuelve `Dictionary` casilla→coste; comprueba si incluye la casilla propia), `core/combat/combat_range_rules.gd` y `data/combat/range_rules.json` (modelo del lector nuevo), `core/ai/ai_decision_runner.gd`, `core/combat/enemy_ai.gd`, `core/companions/companion_ai.gd`, `core/game_loop_system.gd` (`presentation_delay`, `start_combat`, `end_combat`), `core/ai/combat_telemetry_header.gd`, `core/ai/combat_telemetry.gd` y `combat_telemetry_recorder.gd`, `ui/combat/combat_arena_viewmodel.gd` (`_on_combatant_moved`), `ui/combat/combat_board_view.gd` (`animate_move`, `_on_animation_finished`, `_finish_animation`, `_finish_all_animations`, `clear`), `ui/combat/combat_arena_panel.gd` (la rama `"moved"`).

1. **Datos y lector:** `data/combat/movement_rules.json`, `core/combat/combat_movement_rules.gd`, prueba de integridad (spec §3).
2. **Retenciones de presentación en `GameLoop`** (§4.5) con sus pruebas puras.
3. **Planificador** `core/combat/combat_movement_planner.gd` (§4.3) con su prueba pura (sin autoloads).
4. **`Combat`:** `request_move` generalizado, presupuesto por actor, `is_ai_movement_enabled`, `ai_movement_roles`, extracción de la comprobación «utilizable» y `get_offensive_ranges` (§4.1, §4.2). **Comprueba que `get_candidates` devuelve lo mismo antes y después** (guarda su salida con `/tmp/base`).
5. **Runner y nodos de IA:** `decide_and_act` asíncrono con el paso de movimiento **antes** de `next_decision_seq()` (§4.4); `await` en `EnemyAI` y `CompanionAI`.
6. **Presentación (ViewModel, vista, panel):** retención, `move_presented`, sustitución sin emitir, liberación en todos los finales (§4.6).
7. **Telemetría:** `rules` en `build_config`, `SCHEMA_VERSION` = 2, campo `moves` (§4.7).
8. **Pruebas** `iam2a_test`, `iam2a_combat_test`, `iam2a_arena_test` (§6) y cierre.

Antes de escribir los puntos 5 y 6, **verifica en el código** que el contrato de sincronía de §4.5 sigue siendo cierto (emisión de `combatant_moved` al final de `request_move`, conexión no diferida del ViewModel). Si no lo es, para.

### Puntos delicados (no los resuelvas «a ojo»)
- Con `ai_movement_for` vacío, el runner **no llama** al planificador, a `get_offensive_ranges` ni a `wait_presentation`; la numeración de decisiones y el estado de RNG de IA son idénticos. Compruébalo con contadores en la prueba, no solo con el banco.
- El movimiento no consume `decision_seq`, no emite `ai_decision_made` y no consume RNG.
- `wait_presentation` con escala 0 o sin vista vuelve de inmediato; con una retención que no se libera sale por el tope y el combate continúa (con `push_warning`).
- Sustituir una animación de la misma ficha no libera la retención nueva (spec §4.6).
- El `await` del runner puede cruzarse con el fin del combate: comprueba el estado tras la espera.
- La extracción de «utilizable» no puede cambiar `get_candidates`.
- `rules` del `config_hash`: reglas mecánicas efectivas, ordenadas y sin valores de presentación; antes de incluir `weapon_ranges` comprueba si `scenario_hash` ya cubre el equipo.

## Cómo entregar

- Un mensaje por bloque de trabajo; no esperes al final para enseñar nada. Cada parche: fichero, bloque «buscar» (ancla única), bloque «sustituir». Ficheros nuevos primero.
- Cómo validar en el equipo de Fernando: `.\test\run_ia_tests.ps1` (24 anteriores + las nuevas, 0 fallos, 0 errores de script); `test_range_integrity` y la prueba de `movement_rules`; partida real de un combate normal igual que antes, sin avisos nuevos en Output y Depurador → Errores.
- No des por válido nada que no hayas ejecutado: distingue «probado en la nube» de «pendiente de probar en tu equipo». Lo que dependa de ver la pantalla (animación real de un enemigo) queda como lista de comprobación manual: con los interruptores apagados no hay movimiento de IA en partida, así que en M-2A esa comprobación visual solo se puede hacer con la prueba de arena.
- Informe `docs/movimiento_m2a_informe.md` al cerrar (resultado, verificación nube/equipo, desviaciones respecto a la spec, evidencia de la compuerta del banco, riesgos abiertos) y documentación según las reglas del proyecto (un párrafo por spike, sin apilar actualizaciones; incluye `athelia_estructura_carpetas.md`).
- No hagas commit ni intentes escribir en el repositorio.
- **Para y espera la validación de Fernando antes de M-2B.**
