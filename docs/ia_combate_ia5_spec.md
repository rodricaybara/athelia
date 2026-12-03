# Athelia — IA-5: ajuste con evidencia (especificación)

**Fecha:** 2026-12-01 · **Base:** `docs/ia_combate_spec_v1_7_1.md` (§6 D1, §11.1, §11.2, §12.1, §15 IA-5), informes `docs/ia_combate_ia0c`/`ia0d`, `ia1a`, `ia2a`, `ia2b`, `ia3a`, `ia3b`, `ia4a`, `ia4b`, `ia4c` (informes en `docs/`, `ia4b` en la raíz) y `estado_actual.md`
**Estado:** IA-5a y IA-5b cerradas (2026-12-02, `AI_VERSION` 0.5.1; `docs/ia_combate_ia5a_informe.md`, `docs/ia_combate_ia5b_informe.md`). 5b: palanca de datos (armadura 1/1/1 y poción de 50 PV), rangos cumplidos con una poción por personaje en la cadena (82,3 % de victorias); 5b-2 sin hacer. Siguiente: 5c (`docs/ia_combate_ia5c_spec.md`). `SCHEMA_VERSION` 1.

IA-0 a IA-4 dejaron la IA **completa y sin ajustar**: todos los pesos, umbrales y costes son provisionales y, con la armadura actual, los enemigos casi no hacen daño (todo golpe cae al mínimo de 1,0), así que casi ninguna decisión de la IA tiene consecuencias visibles. IA-5 tiene un solo objetivo: **ajustar con números, no con impresiones**. Para ello hace falta, antes que nada, poder jugar cientos de combates sin intervenir y medirlos (spec §12.1: «primero se usan las métricas para detectar absurdos, no para equilibrar todo a la vez»).

Orden de trabajo, y por qué:
1. **Arreglar `kill_possible`** (decidido el 2026-11-29: antes de tocar un solo peso, para no ajustarlos dos veces).
2. **Construir el banco de pruebas** (combates sin interfaz, protagonista automático, informe de métricas) y medir la **línea base** con el contenido actual.
3. **Equilibrar el escenario** (armadura, daño, regeneración, umbral de huida): sin un combate donde los enemigos amenacen, ninguna ponderación se puede juzgar.
4. **Ajustar la IA** variable a variable, con el mismo `scenario_hash` y comparaciones agregadas.

## 1. Se divide en tres subfases (decisión 1)

| Subfase | Contenido | Cambia el combate jugable | Validación |
|---|---|---|---|
| **IA-5a** — `kill_possible` y banco de pruebas | `kill_possible` con información observable; ejecución de combates sin interfaz con protagonista automático (solo pruebas); escenarios y configuraciones en datos; informe de métricas sobre los `.jsonl`; **línea base** del contenido actual; `AI_VERSION` 0.5.1 | **Sí, poco** (`kill_possible` cambia puntuaciones); el resto es herramienta | `ia5a_test` en 0 fallos; 300 combates por escenario reproducibles y un informe con las métricas mínimas de §12.1 |
| **IA-5b** — Equilibrio del escenario | Armadura, daño, PV, regeneración, conversión de cooldown, umbral de huida del jugador, `threat_thresholds` y fracción de `costly` sobre datos medidos; estimación de amenaza con sentido | **Sí** (los enemigos pasan a importar) | Antes/después con el banco de pruebas: rondas, PV perdidos, derrotas y huidas dentro de los rangos acordados (decisión 8) |
| **IA-5c** — Ajuste de la IA y cierre | Pesos, flexibilidad, `effect_value`, costes de `heavy_attack`/`defend`/`recover`, magnitud de órdenes, umbrales de moral, perfil `coward` validado, diferenciación de perfiles; estadística final; decidir `AI_VERSION` 1.0.0 | **Sí** | Informe comparativo configuración a configuración; los perfiles y las órdenes se diferencian de forma medible; sin absurdos de la lista (decisión 8) |

Cada subfase se cierra con su informe (`docs/ia_combate_ia5<x>_informe.md`). La spec detallada de 5b y 5c se escribe al cerrar la anterior, con lo que haya medido (el contenido de 5b y 5c depende de la línea base). **IA-5 se da por cerrada con IA-5c.** El orden es obligatorio: a → b → c.

## 2. Punto de partida (hipótesis a verificar en la Fase 0)

| Tema | Hipótesis |
|---|---|
| `kill_possible` | `CombatSystem.estimate_damage()` lo calcula con los PV **reales** del objetivo, contra la spec §6 (D1: la IA solo usa información observable). Basta el mejor grado posible para marcarlo y suma +5 en `action_utility`. Hay que leer cómo lo consumen `CombatAI` y el snapshot, y qué dice §6 exactamente. |
| Información observable | `get_hp_state()` da solo **tres niveles** (confirmado en IA-3a: las órdenes y `threat` empatan a menudo). No se sabe si los PV máximos del objetivo son observables para la IA según §6. |
| Daño enemigo | Con `armor_rating = 12` (jugador y Mira) todo daño enemigo (4,7–6,6) cae al mínimo de 1,0. Hay que localizar la fórmula de armadura y de dónde sale el 12 (base de `CharacterDefinition`, equipo, derivado). Es el origen de «los enemigos no amenazan». |
| Duración | Los combates duran 11–22 rondas (IA-3a, IA-4c). Regeneración `combat_regen_per_round` = 10 y cooldowns convertidos con `int()` (IA-0b). Mira se estanca en 22,5 de estamina y deja de poder usar el ataque pesado. |
| Huida del jugador | Umbral `20 + 10 × enemigos` de estamina (80 contra 6, 50 contra 3): huir de un grupo grande es casi imposible. Falta la estamina máxima real. |
| Modo sin interfaz | Spec §11.1: `GameLoop.presentation_time_scale = 0` anula los retardos de `EnemyAI`, `CompanionAI` y `GameLoop` (cada espera dura un frame). **No sabemos si está implementado.** |
| Protagonista | No tiene IA (`profile_id` y `used_fallback` van a `null` en el log): sus acciones llegan por `PlayerCombatController`/HUD. Un combate sin intervención necesita algo que pida acciones por el mismo camino público (`combat_action_requested`). |
| Camino de producción | `CombatProductionScene` crea el combate, las IA, la telemetría y el `MoraleTracker` y se libera en `combat_ended`. No se sabe si funciona sin la arena ni cuánto tarda un combate sin presentación. Las pruebas de IA anteriores no cubren la integración con `GameLoop` (`ia0c`: `RUN_GAMELOOP_TEST = false`; `ia1c` tampoco): **es un riesgo real**. |
| Telemetría | Un `.jsonl` por combate en `user://logs/combat/` con rotación (IA-1b). 300–500 combates por configuración pueden chocar con la rotación y llenar el disco; `log_dir` es inyectable. `decision` lleva el desglose completo (tamaño por medir). |
| Aleatoriedad | Hay dos RNG: el de IA (con semilla y estado en el log) y el **global** de combate (`SkillRoller` no expone la semilla; `combat_rng_seed` es `null`). Reproducir una serie exige fijar el global por combate desde fuera. |
| `coward` | Perfil sin asignar y nunca visto decidir. Los soldados con moral real casi nunca huyen (IA-4a). |
| Valores provisionales | `threat_thresholds`, fracción de `costly`, `effect_value`, `self_risk_factor`, costes y valores de `heavy_attack` (valor 60 de Mira), `companion.defend` y `companion.recover`; flexibilidad `beast` 5 < `bandit` 10; magnitud de órdenes +6 > flexibilidad de Mira 5; `defensive` (+6) casi inerte; el guerrero sano nunca defiende. |
| `config_hash` | Cubre perfiles, `ai_scales`, órdenes, moral y skills evaluadas: cualquier ajuste de datos cambia el hash y marca la ejecución como otra configuración. `git_dirty` solo mira las rutas relevantes. |

## 3. Decisiones (a cerrar tras la Fase 0; recomendación en la última columna)

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | Subdivisión de IA-5 | **A)** 5a (`kill_possible` y banco de pruebas) / 5b (equilibrio del escenario) / 5c (ajuste de la IA y cierre). **B)** Una sola fase | **A**: 5a es herramienta y se valida sola; 5b y 5c se deciden con sus números |
| 2 | Cómo corregir `kill_possible` | **A)** Calcularlo con lo observable: `kill_possible` si el mejor daño posible alcanza el **límite inferior** de PV del tramo de `hp_state` del objetivo (PV máximos si son observables). **B)** Añadir niveles a `hp_state` (cambia el contrato). **C)** Quitarlo y dejar que `target_vulnerability` lo cubra | **A**, tras leer §6; B solo si A resulta inútil con tres niveles y se anota como pendiente. Con las pruebas de `ia2a` de por medio: el valor de `kill_possible` sube de versión a 0.5.1 |
| 3 | Cómo juega el protagonista sin intervención | **A)** Un jugador automático **solo de pruebas** (`test/tools/`) que pide acciones por la misma vía pública que el HUD, con política fija y configurable (p. ej. ataque básico al más débil; usa pesado con estamina suficiente; nunca huye salvo escenario). **B)** Darle un perfil de IA en producción. **C)** Simular sin protagonista | **A**: no toca producción ni añade contenido; B es un cambio de diseño (el protagonista lo controla el jugador) |
| 4 | Dónde se ejecutan los combates masivos | **A)** La escena de producción real (`CombatProductionScene`) con `presentation_time_scale = 0` y la arena mínima o desactivada. **B)** Un montaje propio con `Combat`, `GameLoop` y las IA, sin escena | **A** si funciona (prueba el camino real); B como reserva y se documenta en qué se diferencia. Es lo primero que decide la Fase 0 |
| 5 | Herramienta de análisis | **A)** Script GDScript ejecutado con Godot en consola (`--headless -s`), que lee `.jsonl` y escribe un informe en `.md`/`.csv`. **B)** PowerShell sobre los `.jsonl`. **C)** Python externo | **A**: una sola cadena de herramientas y sin instalar nada; si resulta lenta, B. C solo si Fernando ya tiene Python (la spec §11.1 admite scripts externos) |
| 6 | Escenarios y configuraciones | **A)** Un conjunto fijo en datos (`data/ai/sim/` o `test/data/`): 5 escenarios (3 lobos; 3 guerreros débiles; emboscada del bosque, 6; guarida, 8; mixto bandidos+lobos) × órdenes de Mira (las seis) × una variable cada vez, con `run_label`. **B)** Los encuentros reales tal cual | **A**: los reales no cubren perfiles ni tamaños; los escenarios sintéticos van marcados `scenario_hash` propio y **no** se mezclan con contenido |
| 7 | Reproducibilidad | **A)** Lista de semillas fija por serie (N = 300 por configuración): el RNG global se siembra por combate desde el banco de pruebas y la semilla va en `run_label`/cabecera; comparaciones **agregadas** (spec §11.2: dos versiones divergen en la primera decisión distinta). **B)** Sin semilla | **A**: reducir ruido entre series y poder repetir un combate raro |
| 8 | Qué es «un absurdo» y rangos objetivo | **A)** Lista acordada con Fernando tras la línea base. Propuesta inicial: sin colgados ni errores; victoria 70–90 % en escenarios «normales»; derrota > 0 % en la guarida; rondas 6–12; el protagonista pierde > 0 PV de media; ninguna acción candidata con uso 0 % ni > 85 % salvo en su perfil; huidas enemigas > 0 % en algún escenario; `kill_possible` no decide más de X % de las elecciones. **B)** Dejarlo a ojo | **A**: son **decisiones de diseño**, no de implementación; Fernando las fija mirando la línea base y quedan en el informe de 5a |
| 9 | Palanca para que los enemigos amenacen (5b) | **A)** Bajar `armor_rating` del jugador y de Mira (datos). **B)** Subir daño base de enemigos. **C)** Cambiar la fórmula de armadura (suelo de 1,0 → porcentaje) | **A o C**; **no** B primero (cambia el contenido de los enemigos). Se decide en 5b con la fórmula y las fuentes del 12 a la vista; C es motor |
| 10 | Tamaño de los logs de las series masivas | **A)** Mantener el `.jsonl` completo (decision con desglose) y escribir en `user://logs/combat_sim/` **sin** rotación. **B)** Nivel de detalle reducido solo para series (cambia `CombatTelemetry`) | **A** si 300 combates caben en < 1 GB; B (`verbosity`) solo si la medición lo exige |
| 11 | Orden de ajuste de los valores provisionales (5b y 5c) | **A)** Escenario (armadura, regen, huida del jugador) → escalas (`threat_thresholds`, `costly`, `effect_value`) → costes y valores de skills → perfiles (pesos, flexibilidad) → órdenes → moral → `coward`. Una variable por serie. **B)** Todo junto | **A**: es la única forma de saber qué cambió qué |
| 12 | Versionado | **A)** `AI_VERSION` 0.5.1 al corregir `kill_possible`; 0.6.0 al cerrar 5b/5c con cambios de datos; 1.0.0 al cerrar IA-5 solo si se cumplen los rangos. Cada configuración probada con su `run_label`. **B)** Subir en cada cambio de dato | **A**: `config_hash` ya distingue configuraciones; `ai_version` marca hitos |

## 4. Diseño (IA-5a)

### 4.1 `kill_possible` (decisión 2)
Se corrige donde se calcula (`CombatSystem.estimate_damage()`), **no** en `CombatAI`: la IA recibe el booleano ya observable. Contrato: solo usa lo que el snapshot da a la IA (tramo de `hp_state`, PV máximos si son observables, grado de éxito posible, daño estimado). Se mantiene el +5 de `action_utility`; se actualizan `ia2a_test` y `ia0c_test` (valores esperados) y se añade a `ia5a_test` el caso «PV reales bajos pero tramo alto → no `kill_possible`».

### 4.2 Banco de pruebas (decisiones 3, 4, 6, 7, 10)
- **Jugador automático** (`test/tools/sim_player.gd`, `class_name` solo si hace falta): escucha el inicio de turno del protagonista y pide la acción por `combat_action_requested`, con política en un diccionario (`attack_target`, `use_heavy_if_stamina`, `flee_below_hp_pct`, `default_order` de Mira). **No toca producción**: vive en `test/` y no se carga fuera de ella.
- **Ejecutor** (`test/tools/combat_sim_runner.gd` + `.tscn`): para cada semilla de la serie, siembra el RNG global, lanza el escenario, espera `combat_ended` (con un límite de rondas y de tiempo para no colgarse), cierra y guarda el `.jsonl` en `user://logs/combat_sim/<run_label>/`. Un combate colgado o con evento `error` se cuenta y se registra, no detiene la serie.
- **Escenarios y configuraciones** en datos (JSON o `.tres`, a decidir en la Fase 0), con sobrescrituras permitidas **solo** sobre datos de IA y escala (armadura, `ai_scales`, perfiles) y registradas en la cabecera (`run_label`).
- **No** añade un simulador paralelo de reglas: ejecuta el motor real (spec §11.1).

### 4.3 Informe de métricas (decisión 5)
`test/tools/combat_report.gd` (se lanza por consola): lee una carpeta de `.jsonl` y escribe un `.md` y un `.csv` por serie con las métricas mínimas de §12.1: victorias/derrotas/huidas enemigas/huida del jugador; rondas (media y distribución); PV restantes del protagonista; veces que Mira queda incapacitada; veces que el protagonista cae y el grupo gana (`player_rescued`); acciones más usadas por perfil y por orden; cambios de objetivo; recursos consumidos; uso de cada orden; **y** transiciones de moral, decisiones por `kind` (`morale_flee`, `forced`…), empates de `hp_state`/`threat` y porcentaje de decisiones en que `kill_possible` interviene. Excluye por defecto las ejecuciones con `git_dirty` y las de `scenario_hash` distinto. Una tabla comparativa entre dos series (diferencias absolutas y relativas, sin pretender significación más fina que la que da N = 300).

### 4.4 Línea base
Con el contenido **actual** (solo `kill_possible` corregido): los 5 escenarios × orden `free` y, para la guarida, las otras cinco órdenes. Informe `docs/ia_combate_ia5a_informe.md` con la tabla, la lista de absurdos detectados y la propuesta de rangos de la decisión 8 para que Fernando la cierre. Esto dirige 5b y 5c.

## 5. Tareas de IA-5a (orden de entrega)
1. Fase 0 y sondas (sección 9).
2. Corregir `kill_possible` (`combat_system.gd`, parche) y actualizar `ia0c`/`ia2a_test`; `AI_VERSION` 0.5.1 y entrada en `docs/ai_changelog.md`.
3. Si `presentation_time_scale` no existe o no cubre todo: implementarlo (`game_loop_system.gd`, `enemy_ai.gd`, `companion_ai.gd`; parches con ancla de una línea).
4. `test/tools/sim_player.gd`.
5. `test/tools/combat_sim_runner.gd` + `.tscn` y los datos de escenarios.
6. `test/tools/combat_report.gd`.
7. `test/ia5a_test.gd` + `.tscn`.
8. Serie de humo (10 combates), después la línea base completa, después el informe.

## 6. Validación (IA-5a)

**`ia5a_test` (0 fallos):**
- **A. `kill_possible`:** con PV reales bajos y tramo alto no se marca; con tramo bajo y daño suficiente sí; coherente con `estimate_damage` de otros campos; los resultados anteriores de `ia0c`/`ia2a` actualizados y justificados.
- **B. Jugador automático:** pide las acciones por la vía pública, nunca usa una acción no disponible, respeta su política y no se carga en producción (comprobación de contrato).
- **C. Ejecutor:** la misma semilla da el mismo desenlace y las mismas rondas en dos ejecuciones; un combate que supera el límite se corta y se cuenta; la serie continúa tras un `error`.
- **D. Informe:** sobre `.jsonl` construidos a mano, las métricas coinciden con los valores esperados; excluye `git_dirty`; rechaza mezclar `scenario_hash`.
- **E. Contratos:** sin acceso a miembros privados de otros sistemas, sin `Color(`, `AI_VERSION == "0.5.1"`, sin `TEMPORAL IA-5`; la telemetría de producción sigue sin consumir RNG.

**Partida y series:** un combate normal de producción (guarida y emboscada) se juega igual que antes salvo por `kill_possible`; Output y Depurador → Errores sin avisos nuevos. Serie de humo de 10 combates sin cuelgues y con `combat_end` en cada `.jsonl`; después **300 combates por escenario** en la línea base, con el tiempo total medido. El informe se genera y Fernando revisa que las métricas «tienen sentido» (p. ej. las rondas medias concuerdan con las 11–22 vistas a mano).

## 7. Cambios de comportamiento a avisar
- `kill_possible` deja de marcarse con información no observable: algunas elecciones de objetivo y skill cambian (más sutil con armadura 12, pero medible).
- Nada más cambia el combate jugable en 5a; las herramientas viven en `test/`.
- 5b sí lo cambiará (armadura y equilibrio): se anuncia en su spec.

## 8. Fuera de alcance de 5a
Cualquier ajuste de pesos, escalas, costes, armadura, moral, huida o `coward` (5b/5c); el rediseño de la pantalla de combate (con sus pendientes de fichas, nombres repetidos y avisos); evasión y `DefenseModule` de companions; magia; IA del protagonista en producción; contenido nuevo; nuevos niveles de `hp_state`; modo espectador o simulador visual. Tampoco se corrigen aquí los pendientes del motor que no bloquean la medición (progresión del golpe letal, avisos anteriores del Depurador).

## 9. Ficheros necesarios para la Fase 0 definitiva
`combat_system.gd` (`estimate_damage`, `get_hp_state`, armadura, fórmula de daño), `combat_ai.gd`, `combat_snapshot.gd`, `ai_scales.gd` y `data/ai/ai_scales.json`, `data/ai/profiles/*.tres`, `enemy_ai.gd`, `companion_ai.gd`, `ai_decision_runner.gd`, `game_loop_system.gd` (`presentation_time_scale`, turnos del jugador, `end_combat`), `player_combat_controller.gd`, `combat_production_scene.gd`, `combat_telemetry.gd`, `combat_telemetry_recorder.gd`, `combat_telemetry_header.gd` (rotación y `log_dir`), `combat_encounter_definition.gd`, los `.tres` de enemigos, de Mira y del jugador (armadura), `ia2a_test.gd`, `ia0c_test.gd`, `ia4c_test.gd` (patrón de pruebas con `GameLoop`) y `docs/ai_changelog.md`.

Búsquedas:

```powershell
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'kill_possible'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'presentation_time_scale|create_timer|await get_tree'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'armor_rating|MIN_DAMAGE|min_damage|_apply_armor'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'combat_action_requested|player_turn_started|turn_started'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'randomize\(|seed\(|randi\(|randf\(|RandomNumberGenerator'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'MAX_LOG_FILES|log_dir|rotate|rotation'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'combat_regen_per_round|escape_threshold|flee_stamina|20 \+ 10'
Get-ChildItem -Recurse -Filter *.tres | Select-String -CaseSensitive -Pattern 'armor_rating|behavior_profile_id|max_health|stamina'
```

**Sondas de Fase 0** (opcionales, marcadas `TEMPORAL IA-5`): cuánto tarda un combate de guarida con `presentation_time_scale = 0` (si existe) y qué espera aún por tiempo real; cuánto pesa un `.jsonl` de 20 rondas con 8 enemigos; de dónde sale `armor_rating = 12` y qué da la fórmula contra un golpe de 4,7–6,6; qué observa `estimate_damage()` del objetivo (PV reales o tramo).

## 10. Al cerrar cada subfase
Informe en `docs/ia_combate_ia5<x>_informe.md`; `estado_actual.md` (tabla y pendientes: retirar «corregir `kill_possible`» al cerrar 5a y los pendientes «IA-5» a medida que se resuelvan), `athelia_referencia_sistemas.md` (estado en su sitio, incluyendo cómo se lanza el banco de pruebas), lecciones nuevas, historial (un párrafo por subfase), spec v1.7.1 §6/§12.1 si cambian y `docs/ai_changelog.md`. Anclas de parche de una sola línea; cambios temporales con la marca `TEMPORAL IA-5` y su retirada comprobada antes de cerrar.
