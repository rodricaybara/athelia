# Athelia — IA-4: moral individual, huida y contrato de resultados (especificación)

**Fecha:** 2026-11-29 · **Base:** `docs/ia_combate_spec_v1_7_1.md` (§5.4, §9, §10, §11.3, §12, §15 IA-4), `ia_combate_ia0_plan.md` (tarea 5d de IA-0a, pasada a IA-4), informes `docs/ia_combate_ia1a_informe.md`, `ia0c`, `ia2b`, `ia3a` e `ia3c`, `estado_actual.md`
**Estado:** **IA-4a cerrada y validada** (2026-11-30, `AI_VERSION` 0.5.0, `docs/ia_combate_ia4a_informe.md`); las 10 decisiones se cerraron con la opción A. 4b y 4c pendientes. Las secciones 2 a 6 son la spec previa a la Fase 0: lo que quedó implementado está en el informe.

IA-4 completa el comportamiento de los enemigos y cierra el combate con un contrato claro:

1. **Moral individual enemiga** (§9): eventos con identidad, tramos de salud, condiciones, estados `STEADY`/`SHAKEN`/`BROKEN` con histéresis y modificadores de `SHAKEN` en el evaluador.
2. **Huida** por moral: un enemigo `BROKEN` con `can_flee` ejecuta `flee` fuera del sorteo (el efecto `FLEE`, `FLED` y `enemy_fled` ya existen desde IA-0c).
3. **Eliminación de la moral de grupo por PV** (`morale_threshold_pct`, `_check_group_morale`, `enemy_group_fled`), que hoy cuenta al huido como si siguiera en pie.
4. **Contrato de resultados** (§10): `CombatantStatus`, `_evaluate_outcome()` con prioridad `escaped > victory > defeat`, rescate a 1 PV antes de construir el resultado y la señal nueva `combat_result_ready(result)` justo antes de `combat_ended`.

Solo los enemigos tienen moral (el jugador y Mira no); Mira no tiene acción de huida. `combat_ended(String)` **se mantiene** (seis oyentes).

## 1. Se divide en tres subfases (decisión 1)

| Subfase | Contenido | Cambia el combate jugable | Validación |
|---|---|---|---|
| **IA-4a** — Moral y huida (motor) | `MoraleModel` (estático y puro), estado de moral en `CombatAIState`, `MoraleTracker` que registra eventos desde `EventBus`, modificadores de `SHAKEN` en `CombatAI`, `flee` por `BROKEN`, señal `enemy_morale_changed`, eventos `morale_change` y `flee`, **eliminación de la moral de grupo**, `skill.enemy.flee` en los kits, `is_leader`, `AI_VERSION` 0.5.0 | **Sí** (los enemigos dudan y huyen) | `ia4a_test` en 0 fallos; partida con un grupo de bandidos que acaba huyendo |
| **IA-4b** — Presentación y oyentes de la huida | `CombatArenaViewModel` escucha `enemy_fled` y retira el token `FLED`; líneas del registro de combate para defender, recuperar y huir; `EnemyWorldLink` oye `enemy_fled` (un id por señal); indicador visual discreto de `SHAKEN`/`BROKEN` si la maqueta lo justifica | **Sí** (UI) | Partida real: el enemigo huido desaparece de la arena y el registro lo cuenta |
| **IA-4c** — Contrato de resultados | `CombatantStatus`, `_evaluate_outcome()`, rescate, `combat_result_ready`, `combat_end` de telemetría con el resultado completo, estado «muerto» en `statuses` | **Sí** (fin de combate) | Victoria, derrota con *last stand*, huida del jugador y huida de todos los enemigos validadas en partida |

Cada subfase se cierra con su informe (`docs/ia_combate_ia4a_informe.md`, …). **IA-4 se da por cerrada con IA-4c.** La spec detallada de 4b y 4c se escribe al cerrar la anterior. Orden recomendado a → b → c; la 4c es independiente de la 4b y es la más sensible (toca `GameLoop` y todo el fin de combate).

## 2. Punto de partida (hipótesis a verificar en la Fase 0)

| Tema | Hipótesis |
|---|---|
| Perfiles y moral | `BehaviorProfile.morale` (`Dictionary`) ya existe y `validate()` comprueba `0 <= broken < shaken_enter < shaken_exit <= base` (IA-1a). Valores provisionales: `bandit` 70/75/35, `soldier` 55/65/25, `coward` 85/90/50, `beast` sin moral. `companion` sin moral. Hay que ver el formato exacto del bloque (`events`, `health_tiers`, `conditions`, `shaken_modifiers`, `big_hit_pct`). |
| `CombatAIState` | Tiene reservados `processed_morale_events` y `morale_state` desde IA-1a (sin uso). Falta la moral numérica actual y el valor anterior para detectar transiciones. |
| Señales de daño y muerte | `character_damaged` y `character_died` existen en `EventBus`. Hay que ver qué argumentos llevan (¿daño aplicado y PV máximos para `big_hit_taken`?, ¿quién fue el atacante?) y en qué orden llegan frente a `combat_action_completed`. |
| Huida existente | `FLEE` (IA-0c): `Combat` marca `FLED` y emite `enemy_fled(enemy_id)`; `GameLoop` retira al huido tras la acción en curso y reevalúa la victoria. `skill.enemy.flee` existe como dato pero **no está en ningún kit** (IA-0d). `ai_scales.json` da a `flee` un `effect_value` de 0,0. Hay que ver cómo sale `flee` en `get_candidates()` y qué hace hoy el evaluador con una candidata con etiqueta `flee` (recibiría `survival_bonus`). |
| Moral de grupo | `morale_threshold_pct`, `_check_group_morale` y `enemy_group_fled` siguen activos en `GameLoop`/`Combat`. Hay que localizar **todos** los usos (campo de `CombatEncounterDefinition`, oyentes como `EnemyWorldLink`, pruebas) antes de borrar. El informe de IA-0c dice que cuenta al enemigo huido. |
| Líder | No existe `is_leader`. La spec lo define como campo opcional (por defecto `false`) en la definición del combatiente o del encuentro. |
| Condición `outnumbered` | La spec la nombra (+15) sin fórmula. Hay que decidir cómo se calcula con la API pública (decisión 8). |
| Evaluador | `CombatAI.evaluate()` no conoce el estado de moral. `SHAKEN` multiplica los pesos de `expected_damage`/`target_vulnerability` (ofensivos) y de `self_risk`/`survival_bonus` (defensivos) y suma a la flexibilidad. Hay que ver dónde inyectar el modificador sin romper el desglose (que debe seguir sumando exacto). |
| Enemigos con moral en datos | Hoy solo hay `beast` (lobos, sin moral) y `soldier` (guerreros) en el combate de validación; `bandit` (`warrior_weak`, `enemy_base`) y `coward` (sin asignar) no se han visto decidir en partida. Para ver la moral hay que dar con un encuentro con bandidos o usar un parche temporal. |
| Fin de combate | El resultado hoy se decide en varios puntos de `GameLoop` y `combat_ended` solo lleva `"victory"`, `"defeat"` o `"escaped"`. `statuses` de la telemetría no distingue «muerto». El rescate a 1 PV del protagonista (*last stand*) se aplica en un sitio concreto. Hay que mapear todos los puntos de decisión antes de 4c. |
| Oyentes de `combat_ended` | Seis (según la spec). `CombatArenaViewModel` no escucha `enemy_fled` y su registro no tiene líneas para defender, recuperar ni huir. |

## 3. Decisiones (a cerrar tras la Fase 0; recomendación en la última columna)

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | Subdivisión de IA-4 | **A)** 4a (moral y huida, motor) / 4b (presentación y oyentes) / 4c (contrato de resultados). **B)** Dos fases (moral + resultado) | **A**: 4c toca el cierre de todo combate y merece su propia validación; 4b es UI |
| 2 | Quién registra los eventos de moral | **A)** Un `MoraleTracker` (`RefCounted`) que crea y libera `CombatProductionScene` (como el registrador de telemetría), conectado a `EventBus` (`character_died`, `character_damaged`), que añade eventos con identidad al `CombatAIState` de cada enemigo. La evaluación vive en `MoraleModel` (estático, puro). **B)** Que `EnemyAI` escuche las señales | **A**: un único punto de conexión y desconexión, y el modelo se prueba sin `EventBus` |
| 3 | Cuándo se evalúa la moral | **A)** Al inicio de cada turno enemigo, justo antes de decidir (§9). **B)** En cada evento | **A**: es lo que dice la spec y evita transiciones a mitad de una acción |
| 4 | `flee` en la evaluación normal | **A)** La candidata `flee` queda **fuera** del evaluador salvo que el enemigo esté `BROKEN` con `can_flee`: huir solo ocurre por moral. **B)** `flee` compite como una candidata más (con `survival_bonus`) | **A**: con B un enemigo herido huiría por `survival_bonus` sin tocar la moral y la huida dejaría de ser predecible; el efecto `FLEE` de `effect_value` es 0 |
| 5 | `skill.enemy.flee` en los kits | **A)** Se añade a los `.tres` de enemigo cuyos perfiles tienen `can_flee` (`warrior_base`, `warrior_weak`, `enemy_base`); los lobos (`beast`, sin moral) no. **B)** Solo a los bandidos | **A**: guerreros y bandidos pueden romperse; los lobos no |
| 6 | Líder | **A)** Campo `is_leader` (bool, por defecto `false`) en `CharacterDefinition`, copiado por `duplicate_definition()`; ningún enemigo actual lo es y la regla se prueba con datos construidos. **B)** En el encuentro | **A**: es lo que fija la spec; la marca de líder en el contenido llega con el contenido |
| 7 | Moral de grupo | **A)** Se elimina en 4a (`_check_group_morale`, `morale_threshold_pct`, `enemy_group_fled`) a la vez que llega la individual. **B)** Conviven hasta 4b | **A**: dos mecanismos de huida simultáneos darían resultados contradictorios; ningún contenido la usaba |
| 8 | `outnumbered` | **A)** Activa cuando los aliados activos del enemigo (vivos y no `FLED`, él incluido) son menos que los oponentes activos (jugador si está en pie y companions en pie), con `Combat.get_combatant_ids()` e `is_fled()`. **B)** Con un cociente configurable | **A** como mínimo; recalculada en cada evaluación (un refuerzo se contabiliza solo) |
| 9 | Magnitudes de la moral | **A)** Se usan las de los perfiles actuales (provisionales hasta IA-5). **B)** Se ajustan en la validación de 4a si no se ve ninguna transición | **A**; con un parche `TEMPORAL IA-4` para provocar transiciones en la validación |
| 10 | `enemy_morale_changed` | **A)** Señal nueva de `EventBus` (`enemy_id`, `state`) según §10, emitida solo en transiciones, que oirá el registrador de telemetría y, más adelante, la UI. **B)** Solo evento de telemetría | **A** |

## 4. Diseño (IA-4a)

### 4.1 `MoraleModel` (`core/ai/morale_model.gd`, estático, `class_name`; nombre a confirmar)
`evaluate(morale_config: Dictionary, inputs: Dictionary, previous_state: StringName) -> Dictionary` → `{value, state, penalties: {events, health, conditions}, transition: {from, to} | null}`.
- **Fórmula (§9):** `moral = base − Σ penalización(eventos procesados) − penalización(tramo de salud) − penalización(condiciones)`.
- **Eventos con identidad:** `event_id = "<tipo>:<id_origen>"`; el conjunto de procesados vive en el `CombatAIState`: una señal repetida no penaliza dos veces, pero cada muerte distinta sí. Tipos: `ally_died`, `leader_died` (la muerte del líder cuenta como `leader_died` y no además como `ally_died`) y `big_hit_taken` (un solo golpe ≥ `big_hit_pct` % de los PV máximos del golpeado, solo para él y solo si sobrevive; el que muere no genera `big_hit_taken` ni cuenta como `ally_died` para sí mismo).
- **Salud:** tramos excluyentes; se aplica solo el tramo más alto alcanzado (`hp_ratio` propio frente a `health_tiers`).
- **Condiciones:** recalculadas en cada evaluación (`outnumbered`, decisión 8); no se acumulan.
- **Estados:** `STEADY` por encima de `shaken_enter`; entra en `SHAKEN` por debajo de `shaken_enter` y sale por encima de `shaken_exit` (histéresis); `BROKEN` si `value ≤ broken` y es **terminal** en este combate. Sin configuración de moral (`morale` vacío, p. ej. `beast`), el modelo no se evalúa y el estado es `STEADY`.
- **Transiciones:** solo se registran los cambios de estado (no cada evaluación).
- **Pura:** no consulta `Combat`, no usa RNG, no emite señales; recibe los datos ya recogidos.

### 4.2 `MoraleTracker` (`core/ai/morale_tracker.gd`, `RefCounted`, `class_name`; decisión 2-A)
Lo crea `CombatProductionScene` junto al registrador de telemetría y lo libera en `combat_ended`. Escucha `character_died` y `character_damaged`; añade el evento correspondiente al `CombatAIState` de cada enemigo vivo del mismo bando que el fallecido (y `big_hit_taken` solo al golpeado). No evalúa ni decide: solo registra con identidad. Se desconecta antes de que se libere el contexto.

### 4.3 Evaluación y modificadores en el turno enemigo
- `EnemyAI`, al empezar el turno y antes de decidir, recoge las entradas (`hp_ratio` propio, conteo de activos, eventos del estado) y llama a `MoraleModel.evaluate()`. Si hay transición: actualiza el `CombatAIState`, emite `enemy_morale_changed` y deja constancia para la telemetría (`morale_change`).
- **`SHAKEN`:** `CombatAI.evaluate()` recibe `morale_modifiers` (de `profile.morale.shaken_modifiers`): `offensive_mult` sobre `expected_damage` y `target_vulnerability`, `defensive_mult` sobre `self_risk` y `survival_bonus`, y `flexibility_add` sobre la flexibilidad. Valores por defecto comunes y ajustables por perfil. El desglose sigue sumando exacto (los términos multiplicados se registran ya modificados e indican el multiplicador).
- **`BROKEN` + `can_flee`:** el enemigo ejecuta `flee` **fuera del sorteo**: decisión con `kind: "morale_flee"` (sin puntuar), con su `decision`, `decision_seq` y `action_result` normales y evento `flee` (`actor_id`, causa `morale`). Si la candidata `flee` no existe (el enemigo no la tiene en su kit o no puede usarla), cae al comportamiento de `BROKEN` sin huida.
- **`BROKEN` + `can_flee = false`:** sigue combatiendo con los modificadores de `SHAKEN`.
- **Decisión 4-A:** mientras no esté `BROKEN` con `can_flee`, `decide()` descarta las candidatas con etiqueta `flee` antes de puntuar.

### 4.4 Eliminación de la moral de grupo (decisión 7-A)
Se retiran `_check_group_morale`, `morale_threshold_pct` (y el campo del encuentro si existe) y `enemy_group_fled`, así como las referencias en pruebas y oyentes (se localizan en la Fase 0 con búsqueda). `EnemyWorldLink` pasa a oír `enemy_fled` en la 4b; si hoy oye `enemy_group_fled`, 4a debe dejarlo coherente (un oyente huérfano no debe quedarse sin función). La victoria por huida sigue reevaluándose en `GameLoop` al retirar al huido (ya existe).

### 4.5 Datos
- `skill.enemy.flee` en los `.tres` de enemigo con `can_flee` (decisión 5-A) y `is_leader` en `CharacterDefinition` (+ `duplicate_definition()`), por script `ia4a_aplicar_datos.ps1`.
- `ai_scales.json`: sin cambios previstos (el `effect_value` de `flee` ya es 0). Los bloques de moral de los perfiles ya existen (IA-1a).
- `EventBus`: `enemy_morale_changed(enemy_id, state)`.
- `docs/ai_changelog.md` y `AI_VERSION` → **0.5.0**.

### 4.6 Telemetría
- `morale_change`: `enemy_id`, moral antes/después, estado antes/después, eventos y condiciones que contribuyen.
- `flee`: `actor_id`, causa (`morale` o `player`).
- El `decision` de un `BROKEN` lleva `kind: "morale_flee"` o, si no puede huir, los modificadores de `SHAKEN` aplicados.
- Los eventos de 4a no cambian el contrato de `combat_end` (eso es 4c).

## 5. Tareas de IA-4a (orden de entrega)
1. Fase 0 y sonda (ver 9).
2. `core/ai/morale_model.gd` (nuevo, `class_name`).
3. `core/ai/morale_tracker.gd` (nuevo, `class_name`).
4. `combat_ai_state.gd` (moral numérica, estado, eventos procesados), `behavior_profile.gd` (solo si falta leer `shaken_modifiers`/`big_hit_pct`), `combat_ai.gd` (`morale_modifiers`, filtro de `flee`), `event_bus.gd` (`enemy_morale_changed`).
5. `character_definition.gd` (`is_leader`) y datos: `skill.enemy.flee` en los `.tres` (script de datos).
6. `enemy_ai.gd` completo (evaluación de moral, `morale_flee`, modificadores).
7. `combat_production_scene.gd` completo (crear y liberar el `MoraleTracker`).
8. Eliminación de la moral de grupo (`game_loop_system.gd`/`combat_system.gd`/oyentes: parches con ancla de una línea).
9. Recorder de telemetría: `morale_change` y `flee` (parche).
10. `docs/ai_changelog.md` 0.5.0 y `AI_VERSION`.
11. `test/ia4a_test.gd` + `.tscn`.

## 6. Validación (IA-4a)

**`ia4a_test` (0 fallos)**, con los casos de §12 de la spec v1.7.1 que atañen a la moral y la huida:
- **A. `MoraleModel`:** fórmula con datos construidos; muerte de un aliado y del líder penalizan **una sola vez** (evento repetido, no doble); la muerte del líder cuenta como `leader_died` y no como `ally_died`; `big_hit_taken` solo para el golpeado y solo si sobrevive (el que muere no lo recibe); salud < 25 % solo aplica el tramo más alto; `outnumbered` se recalcula (un refuerzo se contabiliza solo).
- **B. Estados:** moral bajo `shaken_enter` entra en `SHAKEN`; no oscila en el umbral (histéresis); `≤ broken` entra en `BROKEN` y no sale; solo se registran las transiciones; perfil sin moral (`beast`) siempre `STEADY`.
- **C. Evaluador:** los modificadores de `SHAKEN` cambian la puntuación pero el desglose sigue sumando exacto; `flexibility_add` aplicado; con `STEADY` el resultado es idéntico al de IA-2/IA-3 (regresión).
- **D. Huida:** `BROKEN` + `can_flee` → `kind: "morale_flee"` y `flee` fuera del sorteo; `BROKEN` + `can_flee = false` → sigue combatiendo con modificadores de `SHAKEN`; sin candidata `flee` cae al comportamiento sin huida; fuera de `BROKEN` la candidata `flee` no entra en la evaluación (decisión 4-A).
- **E. `MoraleTracker`:** registra eventos con identidad en los enemigos correctos, no duplica ante una señal repetida y se desconecta al liberarse.
- **F. Moral de grupo:** ya no existen `_check_group_morale` ni `enemy_group_fled` (comprobación de contrato) y un combate simulado no dispara huida por PV de grupo.
- **G. Telemetría** (con `log_dir` inyectado): `morale_change` y `flee` presentes, `event_seq` sin huecos, `enabled = false` sin fichero y mismas decisiones.
- **H. Contratos:** sin acceso a miembros privados de otros sistemas, sin `Color(`, `AI_VERSION == "0.5.0"`, sin `TEMPORAL IA-4`.

**Partida** (un combate con bandidos y/o guerreros; armadura temporal si hace falta que mueran aliados): al caer compañeros, el Output muestra transiciones de moral y un enemigo `BROKEN` ejecuta `flee`, desaparece del turno y la victoria se reevalúa (huida de uno, de varios y de todos). El `.jsonl` muestra `morale_change` (antes → después, eventos que contribuyen), `flee` con causa `morale` y el `decision` con `kind: "morale_flee"`; `event_seq` sin huecos. Un parche `TEMPORAL IA-4` puede bajar los umbrales de un perfil o empezar con enemigos heridos para provocar las transiciones. Los lobos (`beast`) nunca huyen. Con telemetría desactivada el combate se juega igual. Depurador → Errores sin avisos nuevos; `Select-String 'TEMPORAL IA-4'` vacío al cerrar.

## 7. Cambios de comportamiento a avisar
- **Los enemigos pueden huir por moral** (bandidos y guerreros) y dudar antes (`SHAKEN`: menos agresivos, más prudentes). Los lobos no.
- **Desaparece la huida por moral de grupo de PV**: un combate que antes acababa por «el grupo pierde la moral» ahora depende de la moral individual.
- Combates posiblemente más cortos si los enemigos se rompen; con la armadura actual (12) casi nadie muere y la moral se verá poco hasta IA-5.
- `.jsonl` algo más largo (`morale_change`, `flee`).

## 8. Fuera de alcance de 4a
Token `FLED` de la arena, líneas del registro de combate y `EnemyWorldLink` (4b); `CombatantStatus`, `_evaluate_outcome()`, `combat_result_ready` y `combat_end` completo (4c); moral del jugador o de Mira; rendición y prisioneros (`SURRENDERED` solo reservado); conducta «desesperada» para `BROKEN` sin huida; huida con tablero; `kill_possible` con PV reales (corregir antes de IA-5, por decisión del 2026-11-29); ajuste de magnitudes y umbrales (IA-5).

## 9. Ficheros necesarios para la Fase 0 definitiva
`combat_ai.gd`, `combat_ai_state.gd`, `combat_ai_context.gd`, `behavior_profile.gd`, `data/ai/profiles/*.tres`, `enemy_ai.gd`, `ai_decision_runner.gd`, `ai_action_requester.gd`, `combat_snapshot.gd`, `combat_production_scene.gd`, `combat_telemetry_recorder.gd`, `event_bus.gd` (señales de combate), `game_loop_system.gd` (retirada de huidos, `_check_group_morale`, resolución de victoria y derrota), `combat_system.gd` (efecto `FLEE`, `get_candidates`, señales de daño y muerte), `combat_encounter_definition.gd`, `character_definition.gd`, `enemy_world_link.gd`, los `.tres` de los cinco enemigos y `skill.enemy.flee`, y `ia3a_test.gd`/`ia2b_test.gd` (patrón de pruebas).

Búsquedas:

```powershell
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'morale_threshold_pct|_check_group_morale|enemy_group_fled|group_morale'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'enemy_fled|FLED|is_fled|skill.enemy.flee'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'signal character_damaged|signal character_died|character_damaged\.emit|character_died\.emit'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'morale_state|processed_morale_events|shaken_modifiers|big_hit_pct|health_tiers|outnumbered'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'is_leader|leader_died'
Get-ChildItem -Recurse -Filter *.tres | Select-String -CaseSensitive -Pattern 'behavior_profile_id|can_flee|skill.enemy'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'combat_ended\.emit|combat_ended\.connect|"escaped"|"victory"|"defeat"|_evaluate_outcome|player_rescued'
```

**Sonda de Fase 0** (opcional, `TEMPORAL IA-4`): qué lleva `character_damaged` y `character_died`, el orden de señales frente a `combat_action_completed`, y cómo sale `flee` en `get_candidates()` de un enemigo con la skill en el kit.

## 10. Al cerrar cada subfase
Informe en `docs/ia_combate_ia4<x>_informe.md`; `estado_actual.md` (tabla y pendientes; en 4a retirar «la base de moral de grupo cuenta al enemigo huido»), `athelia_referencia_sistemas.md` (estado en su sitio), lecciones nuevas, historial (un párrafo por subfase), la spec v1.7.1 si cambia §9, §10 o §11.3 y `docs/ai_changelog.md`. Anclas de parche de una sola línea; cambios temporales con la marca `TEMPORAL IA-4` y su retirada comprobada antes de cerrar.
