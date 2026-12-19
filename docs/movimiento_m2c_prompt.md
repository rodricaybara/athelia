# Athelia — M-2C.0: auditoría de entorno y árbol final (prompt de implementación)

Lee primero `docs/movimiento_m2c_spec.md` (v3, aprobada), §1–§5.1, §9 y §10. Responde en español.

## Rol y reglas
Eres un auditor técnico. **Esta tarea es SOLO LECTURA Y VERIFICACIÓN (M-2C.0).** No implementes `kite`, no amplíes `CombatReport` ni el simulador, no modifiques pruebas ni datos (`data/`), no cambies interruptores en ficheros, no hagas commit ni push ni escribas en el repositorio. Trabaja en copias (`/tmp/base`, `/tmp/work`). Si algo requiere cambiar el repositorio, **para y descríbelo**.
Distingue siempre «probado en la nube» de «pendiente en Windows (Fernando)». Di siempre si una cifra cuenta **cadenas** o **combates**.

## Pasos
1. **Repositorio correcto.** Clona `https://github.com/rodricaybara/athelia` (`main`) y anota el commit. Comprueba que contiene M-2R: pruebas `iam2r_stagger`, `iam2r_fall`, `iam2r_arena`, `iam2r_continuations` y `_turn_step_id` en `core/game_loop_system.gd`. **Si falta cualquiera, PARA** e informa de qué falta y de qué commit es el último visible: Fernando debe subirlo.
2. **Árbol limpio.** `git status` limpio y el HEAD comprometido (las series con `git_dirty` no cuentan). Anota si existe la carpeta `Claude outputs/` (ignórala, no la toques).
3. **Entorno.** Instala Godot 4.8-stable, prepara `/tmp/base` y `/tmp/work`, importa el proyecto, sin errores de script.
4. **Pruebas.** Ejecuta las **34 escenas de IA** (`run_ia_tests.ps1`: extrae la lista de escenas del script) y las **3 de integridad** (`test_range_integrity`, `test_skill_catalog_integrity`, `test_movement_rules`). Entrega la **lista de nombres con su resultado** y las advertencias esperadas («retenciones de presentación sin soltar» en `iam2a` y `iam2a_arena`). Si el total no es 37, explica la diferencia.
5. **Referencia `none` con interruptores vacíos**, semilla 1000, sobre el árbol limpio: `--scenario=all --n=50` y `chain_forest_lair --n=60`. Compara con la compuerta de M-2R (45.771 eventos en total entre ambas series, 0 combates con diferencias respecto a la base). Si no coincide, **no ajustes nada**: describe la diferencia.
   Aclara el conteo: cadenas (60) frente a combates (117) y que `--scenario=all` excluye las cadenas.
6. **Semántica de las políticas** (`test/tools/sim_player.gd`): documenta con citas de código y con una serie corta (n pequeño, interruptores por argumento, p. ej. `--enforce-range=player --ai-movement=enemy,companion`) qué hacen `none`, `advance` y `hold`: acciones rechazadas `OUT_OF_RANGE`, reintentos, fallback, `waits`, `moves`. Confirma que no son equivalentes.
7. **Héroes y armas.** Para cada héroe de `creation_bank.json` indica arma equipada y alcance (`get_attack_range`, `docs/profesiones_tablas_armas.md`), y propón qué héroes cubren alcance 1, 2, 4 y 8 para las series de armas. Si algún alcance no lo cubre ningún héroe, dilo.
8. **Qué datos dan ya los eventos** para las métricas de §5.4 de la spec (rondas hasta el primer ataque y quién ataca, turnos sin alcanzar objetivo con motivo, reserva por distancia, daño por ronda): para cada una, di si se puede calcular con los eventos y `runs.jsonl` actuales o qué faltaría. **No lo implementes.**
9. **Pruebas que fallarán con interruptores encendidos:** lista provisional (nombre, interruptor, motivo) mirando el código, sin ejecutarlas con las reglas en datos.

## Entrega
Un informe `docs/movimiento_m2c0_informe.md` en el texto de tu respuesta (no escribas en el repositorio) con: commit y estado del árbol, tabla de pruebas, resultados de referencia, semántica de políticas, tabla de héroes, tabla de métricas viables, lista de pruebas incompatibles, **incidencias** y recomendación (¿está el entorno listo para M-2C.1a?). Termina con la lista de lo que queda pendiente en Windows. **Parada** tras el informe.
