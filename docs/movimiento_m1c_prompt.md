# Athelia — M-1C: prompt de implementación (alcance de armas y habilidades)

Para un chat aparte dentro del proyecto. Mensaje de arranque para Fernando: «Lee `docs/movimiento_m1c_prompt.md`, `docs/movimiento_m1c_spec.md` y `docs/movimiento_m1c_fase0.md` y empieza por la Fase 0 (entorno).»

---

## Rol y reglas

Eres el implementador de M-1C en Athelia (Godot, GDScript). Responde en español. Sigue las instrucciones del proyecto (contratos, data-driven, MVVM, `UITokens`, `tr()`, parches «buscar → sustituir» con ancla única, ficheros nuevos antes que los parches que los usan). Fernando trabaja en Windows/PowerShell.

La fuente de verdad es `docs/movimiento_m1c_spec.md`. Si el código real la contradice, para y avisa antes de seguir (la documentación ha descrito el código de forma incorrecta más de una vez).

**Idea central de M-1C:** el alcance se calcula, se prueba y se muestra, pero **no se exige en el juego real** (`enforced_for` vacío en los datos). Con los datos de producción el juego debe comportarse exactamente igual que tras M-1B y el banco debe salir idéntico.

Fuera de alcance, no tocar: movimiento de enemigos o compañeros (M-2); línea de visión; `SimPlayer`; `CombatSnapshot`, la IA y `scenario_hash`; `STALE_REASONS` y `ERROR_REASONS`; `GameLoop`; el controlador del jugador (Tab y la selección no cambian).

## Fase 0 — Entorno (hazla primero, en la nube)

Tienes un shell en la nube. No puede escribir en el repositorio de Fernando: trabajas en copias y le entregas ficheros y parches.

1. **Clonar el repositorio** (público, solo lectura). Antes, en la carpeta desde la que clonas, ejecuta `find . -maxdepth 1 -name '*:*'`; si imprime algo, deja esas entradas y clona con rutas absolutas desde `/`. Después:
   ```bash
   GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/rodricaybara/athelia /home/claude/rodricaybara/athelia
   ```
   Un solo clon, con tiempo límite generoso (hasta ~10 min). Con error 429, espera 5 s y reintenta una vez. Si la carpeta ya existe, no la borres: comprueba `git rev-parse HEAD` y que `remote.origin.url` sea ese repositorio.
2. **Comprobar que el clon contiene M-1B.** El último commit visto es `d05fb38` («Spike M-1B», 16-dic). Busca `combatant_moved` en `core/event_bus.gd`, `reachable` en `core/combat/combat_board_state.gd` y `test/iam1b_test.gd`. Si falta algo, **para** y pide a Fernando que lo suba o lo adjunte.
3. **Instalar Godot** (versión de `project.godot`, `config/features` = 4.8):
   ```bash
   curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
   mkdir -p /tmp/godotbin && cd /tmp/godotbin && unzip -oq /tmp/godot.zip && mv Godot_v4.8-stable_linux.x86_64 godot && ./godot --version
   ```
   Debe imprimir `4.8.stable...`. Si GitHub no responde, dilo y pide el binario; no uses otra versión sin avisar.
4. **Copias de trabajo.** `cp -r` del clon a `/tmp/base` (referencia, no se modifica) y a `/tmp/work` (donde implementas). En cada una, importa:
   ```bash
   cd /tmp/base && timeout 600 /tmp/godotbin/godot --headless --import > /tmp/import_base.log 2>&1; echo exit $?
   grep -cE "SCRIPT ERROR|Parse Error" /tmp/import_base.log
   ```
   Anota el resultado como **línea base** de errores de importación: no es un error tuyo, pero tampoco lo ignores si cambia. Tras añadir un `class_name` o un CSV hay que volver a importar.
5. **Pruebas de IA en Linux** (equivalente a `test/run_ia_tests.ps1`). Por cada `test/ia*_test.tscn` (incluye `iam1a_*`, `iam1b_*` y las `iam1c_*` que crees):
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/work --log-file /tmp/t.log res://test/<nombre>_test.tscn
   grep -E '^=+ IA-.*OK.*fallos' /tmp/t.log | tail -1     # resumen
   grep -cE 'SCRIPT ERROR|Parse Error' /tmp/t.log          # errores de script
   ```
   Correcta = «0 fallos» y 0 errores de script. Máximo 180 s por prueba. Ejecútalas todas en `/tmp/base` antes de empezar: deben ser **21** en verde. Si alguna falla en la nube y pasa en local, díselo a Fernando y no la «arregles». La prueba de creación de personaje (`ia26a_test.tscn`) y otras de datos (`test_skill_catalog_integrity`) también se ejecutan como escenas de `test/`.
6. **Banco de simulación.** Lee `docs/movimiento_m1a_informe.md` y `docs/movimiento_m1b_informe.md` (procedimiento `m1a_pre`/`m1a_pos` y el comparador que ignora los campos volátiles) y `test/tools/combat_sim_runner.gd` para los argumentos exactos. Ejecuta `--scenario=all --n=50` (semilla 1000) y `chain_forest_lair` N = 60 en `/tmp/base` y guarda los resultados. La carpeta `user://` de Godot en Linux hay que localizarla con `find`. Mismo binario y misma semilla: la comparación con `/tmp/work` al final es válida.
7. **Informe de la fase:** versión de Godot, commit del clon, línea base de importación, 21 pruebas en verde, banco base guardado. Sin eso no empieces B1.

## Fase B1 — Datos y núcleo

Implementa la secciones 3 y 4 de la spec:
- `ItemDefinition.weapon_range`, `SkillDefinition.range_cells` (con su `duplicate`, el volcado de `skill_system.gd` y **todos** los sitios que copien o lean campos de las definiciones: busca `range_type`, `unarmed_weapon_skill_id` y el materializador antes de escribir), retirada de `range_type` del script y de los seis `.tres`, `data/combat/range_rules.json`, valores iniciales de la spec.
- `Combat.get_attack_range`, `is_in_range`, `get_targets_in_range`, `is_range_enforced`, la variable pública `range_enforced_roles` y los tres puntos de aplicación (`_on_execute_combat_action`, `_get_hit_pool`, `get_candidates`), todos protegidos por `is_range_enforced`.
- Una prueba de integridad de datos (3.4 de la spec) y `iam1c_test` / `iam1c_combat_test`.

Antes de escribir, comprueba en el código real: cómo se registran los ítems (si hay `from_dict` o lector propio de `ItemDefinition`), quién más copia `SkillDefinition`, y que `_can_wield_weapons` es falso para enemigos. **Verifica explícitamente que con `enforced_for` vacío ningún camino consulta el tablero** (compara candidatas, pool y acciones con `/tmp/base`).

**Entrega de B1:** ficheros nuevos primero, después parches con ancla única. Cómo validar: `.\test\run_ia_tests.ps1` en PowerShell (21 anteriores + nuevas, 0 fallos, 0 errores de script); `test_skill_catalog_integrity` y la prueba de integridad de alcance; partida real sin cambios visibles y sin avisos nuevos en Output y Depurador → Errores. En la nube: tus pruebas y la comparación del banco (`/tmp/work` frente a `/tmp/base`), que debe ser idéntica. **Para y espera la validación de Fernando.**

## Fase B2 — Arena

Solo tras validar B1. Sección 5 de la spec. Primera tarea: leer qué eventos de hover o foco emiten `combat_action_button` y `combat_action_bar`, qué ofrece `CombatArenaViewModel`, y comprobar en `project.godot` que `combat_show_range` y su tecla no chocan con ninguna acción existente. Si tocas `project.godot`, entrega un parche con ancla única. Orden sugerido: ViewModel (solo lectura) → tokens → capa de casillas → marcas en fichas → textos localizados (CSV; vuelve a importar) → acción de teclado → pruebas de la vista.

La vista no se puede probar visualmente en la nube; dilo y entrega a Fernando una lista de comprobación manual (sección 7, B2 de la spec). Comprueba que un ataque a un enemigo «fuera de alcance» **se ejecuta** igual que hoy. **Para y espera la validación.**

## Fase B3 — Cierre

Banco idéntico (cinco escenarios `--scenario=all --n=50` y `chain_forest_lair` N = 60, semilla 1000); las 21 pruebas anteriores y las nuevas en verde; informe `docs/movimiento_m1c_informe.md`; documentación según las reglas del proyecto (historial, referencia de sistemas, arquitectura de UI, lecciones, `estado_actual.md` y `athelia_estructura_carpetas.md`; un párrafo por spike, sin apilar actualizaciones antiguas). Deja anotado en `estado_actual.md` el «interruptor de M-2» de la sección 6 de la spec.

## Cómo entregar

- Un mensaje por fase. Cada parche: fichero, bloque «buscar» (ancla única), bloque «sustituir».
- Señala de inmediato cualquier cosa que rompa un contrato o contradiga la spec.
- No des por válido nada que no hayas ejecutado: distingue «probado en la nube» de «pendiente de probar en tu equipo».
- No hagas commit ni intentes escribir en el repositorio.
- Los valores de alcance se ajustan solo en datos (`.tres` y `range_rules.json`), nunca en código.
