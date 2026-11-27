# Athelia — IA-2: evaluador de acciones de la IA de combate (especificación)

**Fecha:** 2026-11-25 · **Actualizada:** 2026-11-27 (IA-2 cerrada) · **Base:** `docs/ia_combate_spec_v1_7_1.md` (§5, §6, §11.3, §12, §15 IA-2), informes `docs/ia_combate_ia1a_informe.md`, `ia1b` e `ia1c`, `ia_combate_ia1_spec.md`
**Estado:** **IA-2 cerrada** (informes `docs/ia_combate_ia2a_informe.md` e `ia2b`). Las secciones 4.4 a 7 conservan el plan; lo que el código desmintió está en la sección 10.

IA-2 sustituye la elección «objetivo por preferencia + `basic_attack`» de IA-1c por el **evaluador** de la spec v1.7.1: cada candidata de `Combat` se puntúa con consideraciones normalizadas (0..1) y pesos del perfil, y se elige con la selección ponderada de §5.5. Es la primera vez que un enemigo **elige skill** (`heavy_attack`, `defend`, `recover`, además de `basic_attack`). Mira **no migra** (IA-3): sigue con su selector heredado y el evento `legacy_selector`.

## 1. Subfases

| Subfase | Contenido | Cambia el combate jugable | Validación |
|---|---|---|---|
| **IA-2a** (cerrada) | `CombatAI` estático y puro, escalas nuevas, `TargetPicker.pick(…, fallback_draw)` | No | `ia2a_test` 63 OK y combate real sin cambios |
| **IA-2b** | Pesos reales en los 4 perfiles, `EnemyAI` decide con `CombatAI`, `decision` completo (§11.3), línea de consola, `AI_VERSION` 0.3.0 | **Sí** | Partida de seis enemigos con Mira (sección 6) |

**IA-2 se da por cerrada con IA-2b.**

## 2. Punto de partida (verificado en la Fase 0 de 2a)

| Tema | Hecho |
|---|---|
| Candidata | `action_id`, `actor_id`, `target_ids`, `tags`, `resource_cost`, `costs` (`{recurso: cantidad}`), `success_chance`, `expected_damage` (ya ponderado), `kill_possible`, `effect_estimate`, `action_data`. Las `SELF` salen con `target_ids` vacío, acierto 1,0 y daño 0 |
| Snapshot | De sí mismo: `hp_ratio`, vida y estamina actuales; incluye las candidatas |
| Costes y cooldowns | `basic_attack` 0; `heavy_attack` 15 (3 rondas); `defend` 10 (2); `recover` **0** (2) |
| Escalas | La clave es `reference_damage_default`; `threat_level_value` y `vulnerability` añadidas en 2a |
| `validate()` | Admite `ally_in_danger`; el evaluador la ignora |
| Condiciones | «Derribado» no existe; un `incapacitated` nunca es objetivo; `damage_reduction` visible pero no debilita |
| Daño real | Armadura 12 de jugador y Mira: daño esperado 0,50–0,74 |

## 3. Decisiones (cerradas con la recomendación)

1. Dos subfases, 2a y 2b.
2. Pesos iniciales los de §4.2, provisionales hasta IA-5.
3. `reference_damage` global (10) y 0 en los perfiles.
4. Parche `TEMPORAL IA-2` que baja la armadura de jugador y Mira en la validación de 2b.
5. `decision` completo (§11.3): por candidata y término `raw`, `ref`, `normalized`, `weight`, `contribution`; bonus, puntuación, flexibilidad, elegibles con pesos, `roll`, `chosen`, más lo de 1c.
6. Bloque de consola de §11 con el interruptor estático `CombatAI.verbose`.
7. Sin candidatas, `EnemyAI` pasa el turno (`skipped` y `actor`).
8. `AI_VERSION` 0.3.0 al cerrar 2b, con entrada en `docs/ai_changelog.md`.

## 4. Diseño

### 4.1 `CombatAI` (`core/ai/combat_ai.gd`, implementado)

```gdscript
static func evaluate(snapshot: Dictionary, profile: BehaviorProfile, preferred_id: String, _order := {}) -> Array
static func pick(scored: Array, flexibility: float, context: CombatAIContext) -> Dictionary
static func decide(snapshot: Dictionary, profile: BehaviorProfile, context: CombatAIContext) -> Dictionary
```

- Entradas: snapshot congelado, perfil y contexto de IA. No consulta `Combat` ni muta el snapshot; perfil `null` → perfil seguro.
- Orden canónico: `action_id` y luego `target_ids[0]`. Es el desempate.
- `score = Σ w_i · C_i + target_bonus + order_bonus + survival_bonus`, `C_i` en 0..1.

| Consideración | Normalización |
|---|---|
| `expected_damage` | `clamp(daño / reference_damage, 0, 1)` |
| `resource_cost` | mayor `clamp(coste / actual, 0, 1)`; recurso 0 o ausente con coste → 1 |
| `action_utility` | `clamp(effect_estimate / reference_damage, 0, 1)`; negativo → 0 con aviso |
| `target_vulnerability` | 1,0 `incapacitated`/`staggered` o `kill_possible`; 0,5 `disarmed`/`bleeding`/`weakened`/`vulnerable`/`resource_drain`; 0 si no |
| `threat_level` | 0,33 / 0,66 / 1,0 |
| `self_risk` | `(1 − hp_ratio) × mayor factor` de las etiquetas (attack 1,0 · recover 0,5 · defense 0,2 · flee 0; `costly` no cuenta) |
| `ally_in_danger` | inactiva |

- Sin objetivo, vulnerabilidad y amenaza 0; con varios, el máximo. Valor no finito → 0 (`raw` `null`) con aviso.
- `target_bonus`: una vez por candidata contra el preferido (`TargetPicker.pick(…, "", false)`, una vez por decisión).
- `survival_bonus`: `hp_ratio` < umbral y etiqueta `defense`, `recover` o `flee`.
- `order_bonus`: siempre 0 (IA-3).
- Selección (§5.5): suelo = mejor − flexibilidad, tolerancia 1e-6, peso = puntuación − suelo + 1; una elegible → sin sorteo ni consumo de RNG; `roll = rng.randf() * total`; estado del RNG como texto.

### 4.2 Pesos iniciales (se ponen en 2b)

| Perfil | `expected_damage` | `target_vulnerability` | `threat_level` | `self_risk` | `resource_cost` | `action_utility` |
|---|---|---|---|---|---|---|
| beast | +12 | +3 | 0 | −2 | −1 | +2 |
| bandit | +10 | +8 | +1 | −6 | −3 | +4 |
| soldier | +10 | +5 | +4 | −8 | −3 | +5 |
| coward | +5 | +6 | −3 | −12 | −4 | +8 |

Los `.tres` guardan solo lo distinto del valor por defecto: se verifica por el log de carga.

### 4.3 Integración (IA-2b)
- `EnemyAI`: snapshot → `CombatAI.decide()` → `AIActionRequester` con `action_id` y `target_ids[0]` (`""` en `SELF`) → `ai_decision_made` con el `decision` completo. El `redecider` usa lo mismo.
- En un reintento el preferido **no** se vuelve a sortear mientras siga siendo válido: `decide()` tiene que admitir el preferido anterior.
- Mira sigue igual.
- El registrador escribe el `decision` completo.
- `CombatAI.verbose` y el bloque de consola (sin implementar).

### 4.4 Puntos a cerrar al empezar 2b
- Con flexibilidad 15 y puntuaciones entre 0 y 4,6, el lobo elige casi al azar (`recover` 17 %).
- `recover` con efecto 0 (estamina llena) sigue siendo candidata y recibe `survival_bonus`; tampoco cura PV.
- Con armadura 12, `expected_damage` casi no pesa y `action_utility` de `defend` satura.

## 5. Tareas de IA-2b
1. Fase 0 (código de `EnemyAI`, requester, registrador y pruebas afectadas) y decisiones de 4.4.
2. Pesos en los 4 `.tres` (script `ia2b_aplicar_datos.ps1` si conviene).
3. `enemy_ai.gd` completo.
4. `combat_telemetry_recorder.gd` y consola.
5. `AI_VERSION` 0.3.0 y `docs/ai_changelog.md`.
6. `test/ia2b_test.gd` + `.tscn`; actualizar `ia1a_test` (`soldier.weights.is_empty()`) e `ia1c_test` (`AI_VERSION == "0.2.0"`); pasar de nuevo `ia0c`, `ia0d`, `ia1a`, `ia1b`, `ia1c`, `ia2a`.

## 6. Validación de IA-2b
Partida de seis enemigos con Mira (con la armadura temporal): variedad de acciones por perfil y situación; bloque de consola cuyo desglose suma el total; cada `decision` del `.jsonl` con sus candidatas y cada `action_result` correlacionado por `decision_seq`; `event_seq` sin huecos. Se ejercitan `defend` y `recover` de enemigos por el camino real, `RESTORE` con un actor de IA y un actor sin estamina pasando el turno con `actor` (forzado con `TEMPORAL IA-2` si no ocurre). Fallo forzado recuperado. Con telemetría desactivada el combate se juega igual. Depurador → Errores sin avisos nuevos; `TEMPORAL IA-2` retirado al cerrar.

## 7. Cambios de comportamiento a avisar (2b)
Los enemigos dejan de pedir siempre `basic_attack`, pueden quedarse sin estamina y pasar turnos. Combates más largos si se defienden o recuperan mucho. `.jsonl` más largo.

## 8. Fuera de alcance
Órdenes y evaluación de Mira (IA-3); moral, `SHAKEN`, `flee` y `combat_result_ready` (IA-4); ajuste de pesos, escalas, `threat_thresholds`, `effect_value`, costes y armadura (IA-5); `guaranteed_hit`/`evasion` en `effect_value` (IA-3); `ally_in_danger` y `SINGLE_ALLY`; modo sin interfaz (IA-5); unificar `get_combatant_ids()` con `_get_opponents()`.

## 9. Al cerrar 2b
Informe `docs/ia_combate_ia2b_informe.md`; `estado_actual.md`, referencia, lecciones nuevas, historial, spec v1.7.1 si cambia §5, §6 o §11.3, y `docs/ai_changelog.md`.

## 10. Resultado de IA-2b

- **§4.1:** la firma es `decide(snapshot, profile, context, previous_preferred_id := "")`; descarta recuperar o defender sin efecto.
- **§4.4:** cerrados: flexibilidad de `beast` 5; acciones sin efecto fuera; armadura temporal 2 (retirada).
- **§5, tarea 4:** el registrador no necesitó cambios.
- **§6 y §7:** un enemigo no puede quedarse sin acción (`basic_attack` no cuesta estamina); el paso de turno solo se vio forzado. `recover` de enemigo hubo que forzarlo para verlo.
