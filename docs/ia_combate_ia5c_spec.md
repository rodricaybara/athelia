# Athelia — IA-5c: ajuste de la IA y cierre (especificación)

**Fecha:** 2026-12-02 · **Base:** `docs/ia_combate_ia5_spec.md`, `docs/ia_combate_ia5a_informe.md`, `docs/ia_combate_ia5b_informe.md` y `docs/ia_combate_spec_v1_7_1.md` (§12.1, §15)
**Estado:** borrador. Fase 0 pendiente; decisiones por cerrar en la sección 3. `AI_VERSION` 0.5.1.

## 1. Objetivo

Con el escenario ya equilibrado (5b) ajustar la IA con evidencia, **una variable por serie**, y que los perfiles y las órdenes se diferencien de forma medible sin absurdos. No toca armadura, objetos ni regeneración. IA-5 se cierra con 5c.

**Línea base de 5c:** `b2_chain` (cadena con pociones), `b1_real_pj75` (combates aislados) y los datos de IA actuales (`config_hash` de 0.5.1).

## 2. Punto de partida (medido en 5a y 5b; el resto, hipótesis para la Fase 0)

| Tema | Dato |
|---|---|
| Daño recibido | Mira recibe la mayor parte del daño (observado en 5b; hay que cuantificarlo en la Fase 0 con `runs.jsonl`). Jugador y Mira tienen la misma amenaza y el preferido se sortea. |
| Huidas enemigas | Bosque ≈ 4 %, `lair_alerted` ≈ 27 %, `lair_stealth` ≈ 72 % (casi todo bandidos; soldados casi no huyen; cifras de 5a y 5b). `coward` sin asignar; umbrales de moral provisionales. |
| Mira | El ataque pesado sale 2 veces por combate y `defend`/`recover` casi nunca; estancada en estamina; pega más fuerte que el protagonista (bruto 28 frente a 23). |
| Evaluador | `kill_possible` ya es observable (5a). El daño de Mira satura la referencia 10: ligero y pesado puntúan igual; la magnitud de las órdenes (+6) supera su flexibilidad (5); la orden `defensive` apenas cambia decisiones; con tres niveles de `hp_state` las órdenes empatan a menudo. |
| Perfiles | El guerrero sano nunca defiende; el bandido sano elige entre cinco candidatas; `beast` (5) menos flexible que `bandit` (10). |
| Escalas provisionales | `threat_thresholds` (8/15, inertes para enemigos por `threat_hint`), fracción de `costly` (0,4), `effect_value`, `self_risk_factor`; costes y valores de `heavy_attack`, `defend`, `recover` y el 60 del pesado de Mira. |
| Jugador automático | Solo pesado y ligero (sin golpe de poder), nunca huye, no bebe en turno. |

## 3. Decisiones (a cerrar tras la Fase 0; recomendación en la última columna)

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | Objetivos medibles de diferenciación | Tabla por perfil (frecuencia de `defend`/`recover`/`flee`, objetivo elegido, daño por ronda) y por orden de Mira (reparto de objetivos, cambio de objetivo) | Definir 4-6 métricas y rangos antes de tocar nada |
| 2 | ¿Es un problema que Mira reciba más daño? | **A)** Sí: rango objetivo (p. ej. Mira incapacitada ≤ protagonista ×1,5). **B)** No: es parte del diseño del grupo | **A** si se confirma que es por `TargetPicker` y no por posición o estamina |
| 3 | Rangos de huida por perfil | Soldado, bandido, bestia, cobarde: huida esperada y condiciones | Partir del 10-40 % global de 5a y diferenciar por perfil |
| 4 | Orden de ajuste (decisión 11 de IA-5) | Escalas → costes y valores de skills → perfiles → órdenes → moral → `coward` | Mantener |
| 5 | Jugador automático | Añadir golpe de poder y poción en turno a la política | Sí, antes de la línea base de 5c, y rehacer la línea base |
| 6 | Órdenes de Mira (decisión 6 de IA-5) | Series con `free`, `protect`, `attack_dangerous`, `defensive` | Una serie por orden en el escenario encadenado |
| 7 | `AI_VERSION` | 0.6.0 al cerrar 5c si cambian datos de IA; 1.0.0 solo si se cumplen los rangos | Mantener la decisión 12 de IA-5 |
| 8 | Qué escenarios | Cadena emboscada → guarida, `lair_stealth` encadenado, escenarios de control | Cadena como principal; sigilo como segundo |

## 4. Diseño

- **Medición:** todo se compara con el mismo `scenario_hash` y mismas semillas; ajustes solo en datos (`ai_scales.json`, `data/ai/profiles/*.tres`, `.tres` de skills). Cada configuración con su `run_label`.
- **Informe:** ampliar `CombatReport` con una tabla por perfil (acciones, huidas, objetivos) y por orden; leer el arrastre de salud de `runs.jsonl` en el propio informe (hoy sale solo con un PowerShell).
- **Código nuevo:** solo si la Fase 0 lo exige (p. ej. corregir un pendiente que bloquee la medición); sin simulador paralelo de reglas.
- **Cierre:** estadística final, `docs/ia_combate_ia5c_informe.md`, `AI_VERSION` y changelog.

## 5. Tareas (orden)

1. Fase 0 (sección 8): contrastar el código con esta tabla y medir el reparto de daño y las acciones por perfil con los logs de 5b.
2. Cerrar decisiones 1-3 y 5 con Fernando; ampliar el jugador automático y rehacer la línea base.
3. Ajuste variable a variable (decisión 4), una serie por cambio.
4. Series finales de 300 por escenario y por orden de Mira; comparación con la línea base.
5. Informe, docs, `estado_actual.md`, changelog y `AI_VERSION`.

## 6. Validación

- Rangos de la decisión 1 cumplidos en las series; sin cuelgues ni errores; `ia5a_test` y el resto de pruebas de IA en verde (actualizar los valores esperados que cambien y justificarlos).
- Un combate real de guarida y uno de emboscada leídos con el juego normal; Output y Depurador → Errores sin avisos nuevos.

## 7. Cambios de comportamiento a avisar
Los enemigos y Mira decidirán distinto (más defensa, huidas por perfil, reparto de objetivos). Las pruebas de IA con valores esperados pueden necesitar actualización.

## 8. Fuera de alcance
Armadura, objetos, regeneración, umbral de huida del jugador y conversión de cooldown (pendientes de escenario, 5b-2); rediseño de la pantalla de combate; evasión de companions; magia; IA del protagonista en producción; contenido nuevo.

## 9. Ficheros y búsquedas para la Fase 0
`core/ai/combat_ai.gd`, `target_picker.gd`, `combat_orders.gd`, `morale_model.gd`, `morale_tracker.gd`, `ai_scales.gd`, `behavior_profile.gd`, `combat_snapshot.gd`, `core/combat/enemy_ai.gd`, `core/companions/companion_ai.gd`, `data/ai/ai_scales.json`, `data/ai/profiles/*.tres`, `data/skills/enemy/*.tres`, `test/tools/combat_report.gd`, `sim_player.gd` y `data/sim_player_policy.json`, y los informes 5a y 5b.

```powershell
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'target_preference|most_dangerous|weakest|last_attacker'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'flexibility|survival_bonus|self_risk|kill_possible'
Get-ChildItem -Recurse -Filter *.gd | Select-String -CaseSensitive -Pattern 'morale|shaken|broken|can_flee|coward'
Get-ChildItem -Recurse -Filter *.tres | Select-String -CaseSensitive -Pattern 'behavior_profile_id|default_order'
```
