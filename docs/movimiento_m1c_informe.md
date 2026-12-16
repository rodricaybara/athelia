# M-1C — Alcance de armas y habilidades: informe de cierre

*2026-12-16. Spec: `docs/movimiento_m1c_spec.md`; Fase 0: `docs/movimiento_m1c_fase0.md`. Base: commit `d05fb38`.*

## 1. Resultado

El alcance en casillas está definido en datos, lo calcula `Combat` y la arena lo enseña. **No se exige a nadie** (`enforced_for: []`), así que los combates se resuelven igual que antes. Encenderlo es trabajo de M-2 (sección 6).

## 2. Qué se ha hecho

### B1 — Datos y núcleo

- `ItemDefinition.weapon_range` en las 12 armas: 1 en las de cuerpo a cuerpo, lanza encantada 2, jabalina 4, arco corto 8.
- `SkillDefinition.range_cells` sustituye a `range_type` (retirado de 7 `.tres`). Con alcance propio: `skill.attack.throw_rock` 3, `fireball` 6, `basic_attack` y `heavy_attack` de enemigo 1.
- `data/combat/range_rules.json` y su lector puro `core/combat/combat_range_rules.gd`.
- `Combat`: `get_attack_range`, `is_in_range`, `get_targets_in_range`, `is_range_enforced`; rechazo de la acción, filtrado de candidatas y filtrado de impactos, los tres detrás de `_range_applies`.
- `SkillSystem`: el volcado de la definición trae `range_cells`.

### B2 — Arena

- Área de alcance del ataque de referencia sobre el tablero y enemigos fuera de alcance atenuados con anillo discontinuo.
- Tecla **V** (`combat_show_range`) para fijarla; pasar el ratón por un botón de ataque previsualiza el alcance de esa habilidad.
- Línea de texto en la barra de acciones con el alcance y el aviso de que todavía no limita los ataques.
- Solo se muestra en `PLAYER_ACTION_SELECT` y fuera del modo movimiento; se limpia al cambiar de fase, moverse y acabar el combate.
- Claves `COMBAT_RANGE_*` en `combat.csv` (ES/EN) y colores `COLOR_RANGE_*` en `UITokens`.

### B3 — Cierre

Banco, este informe y la documentación del proyecto.

## 3. Verificación

### Probado en la nube (Godot headless)

| Comprobación | Resultado |
|---|---|
| Las 21 pruebas anteriores de `run_ia_tests` | en verde |
| `iam1c_test` | 49 OK |
| `iam1c_combat_test` | 85 OK |
| `iam1c_arena_test` | 38 OK |
| `test_range_integrity` | 10 correctas |
| `test_skill_catalog_integrity`, Spike 28, 29, 30 y 30c | en verde, sin errores de script |
| Banco, cinco escenarios (`--scenario=all --n=50`, 250 combates) | mismos combates que la base |
| Banco, `chain_forest_lair` (N = 60, semilla 1000) | mismos combates que la base |

En el banco, eventos y `scenario_hash` coinciden con la base. Lo único que cambia es `config_hash` en la cabecera (`4adf78f0` → `c0b07e7a`), porque el volcado de las habilidades pasa de `range_type` a `range_cells`.

### Probado en el equipo de Fernando

- `run_ia_tests.ps1`: 24 de 24 en verde tras la B2 (23 tras la B1).
- `test_range_integrity`: 10 correctas, 0 fallos.
- Combate normal sin errores tras la B1.
- Área de alcance, enemigos marcados y texto, vistos en partida tras la B2.

### Sin ejecutar

- Banco a N = 300.
- Un combate en partida con `enforced_for` distinto de `[]`: el camino exigido solo está cubierto por `iam1c_combat_test`.
- No se han registrado en partida, uno por uno, la previsualización con arco (8), lanza (2) y bola de fuego (6), ni la interfaz en inglés.

## 4. Desviaciones y hallazgos

1. **Tecla V en lugar de R.** La spec proponía R, que ya es `combat_scape` (huir).
2. **`range_type` estaba en 7 `.tres`**, no en 6 (faltaba contar `attack_feint`).
3. **`throw_rock` es `AREA`.** La Fase 0 y la documentación decían que ninguna habilidad cargada lo era. Corregido en `estado_actual.md`.
4. **`_get_hit_pool` recibe `skill_id`** además del atacante, porque el filtro por alcance depende de la habilidad.
5. **`get_attack_range` da `push_error` con una técnica de arma sin arma equipada.** La UI comprueba antes `SELF` y el bloqueo por arma para no provocarlo; cualquier consumidor nuevo debe hacer lo mismo.
6. **`config_hash` cambia** sin que cambien las reglas (ver sección 3). Una comparación futura contra series anteriores a M-1C tiene que ignorar la cabecera.

## 5. No tocado

Movimiento de enemigos y compañeros, línea de visión, `SimPlayer`, `CombatSnapshot`, la IA y `scenario_hash`, `STALE_REASONS` y `ERROR_REASONS`, `GameLoop` y `PlayerCombatController`.

## 6. Interruptor de M-2

1. Añadir los roles a `enforced_for` en `data/combat/range_rules.json`.
2. Decidir cómo trata la IA `OUT_OF_RANGE` y `NO_ATTACKER_CELL` y añadirlos a `STALE_REASONS`.
3. UI: botón apagado con `COMBAT_REASON_RANGE`, aviso de `OUT_OF_RANGE` y retirar el texto «todavía no limita tus ataques».
4. Simulador: política de aproximación y línea base nueva.
5. Definir qué hace un turno sin ningún objetivo a alcance.

No basta con el primer punto: con solo editar el JSON, un combate cuerpo a cuerpo puede bloquearse, porque los enemigos no se mueven.

## 7. Ajustar valores

Sin tocar código: `weapon_range` en el `.tres` del arma, `range_cells` en el de la habilidad y `unarmed_range` en `range_rules.json`. Después, ejecutar `test/test_range_integrity.tscn`.
