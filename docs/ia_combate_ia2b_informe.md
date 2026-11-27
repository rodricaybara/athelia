# Athelia — IA-2b: integración del evaluador (informe de cierre)

**Fecha:** 2026-11-27 · **Spec:** `docs/ia_combate_ia2_spec.md` (subfase 2b) y `docs/ia_combate_spec_v1_7_1.md` §5, §6, §11.3, §12
**Estado:** cerrada y validada. `AI_VERSION` 0.3.0. **Con ella se cierra IA-2.**

## Qué se hizo

| Fichero | Cambio |
|---|---|
| `core/ai/combat_ai.gd` | Descarta recuperar/defender sin efecto (`discarded`); `decide(…, previous_preferred_id)`; `verbose` y `format_decision()`; `preferred_kept` y `valid_targets`; variable `reference` → `ref_value` |
| `core/combat/enemy_ai.gd` | Decide con `CombatAI.decide()`, conserva el preferido en reintentos, emite el `decision` completo e imprime el bloque; sin `attack_skill_id` |
| `scenes/combat/combat_production_scene.gd` | Deja de asignar `attack_skill_id` |
| `core/combat/combat_system.gd` | El resultado de una skill `SELF` trae `buffs_applied` |
| `core/ai/combat_telemetry.gd`, `docs/ai_changelog.md` | 0.3.0 |
| `data/ai/profiles/*.tres` | Pesos de §4.2; `beast` con `decision_flexibility` 5 |
| `test/ia2b_test.gd` / `.tscn` (nuevo) | 32 comprobaciones (bloques A–F) |
| `test/ia1a_test.gd`, `ia1c_test.gd`, `ia0d_test.gd` | Aserciones actualizadas |

## Fase 0: contradicciones entre spec y código

- `skill.enemy.basic_attack` no cuesta nada: un enemigo sin estamina **no** pasa turno (la spec de IA-2 lo daba por posible).
- `combat_telemetry_recorder.gd` no necesitó cambios: escribe el diccionario de `ai_decision_made` tal cual.
- El `decide()` de 2a no devolvía todas las claves del `decision` de 1c.
- El resultado de las skills `SELF` no traía `buffs_applied`.
- La estamina se recupera 10 por ronda: el `recover` de un lobo casi nunca tiene efecto.

## Decisiones

1. `beast`: flexibilidad 15 → 5 (con lobo sano, reparto 38,9 / 37,0 / 13,0 / 11,1 %). Queda numéricamente por debajo de `bandit` (10); no podía ser 4, porque debe superar su `target_bonus`.
2. Recuperar o defender con efecto ≤ 0 no se puntúa. El filtro está en `decide()`; `evaluate()` sigue puntuando todo.
3. Armadura temporal de 2 para jugador y Mira durante la validación (retirada).
4. `buffs_applied` en el resultado de las skills `SELF`.

## Validación

| Prueba | Resultado |
|---|---|
| `ia2b_test` | 32 OK |
| `ia2a_test` | 63 OK (4 advertencias `[CombatAI]` provocadas) |
| `ia1c_test` / `ia1b_test` / `ia1a_test` | 71 / 41 / 159 OK |
| `ia0c_test` / `ia0d_test` | 67 / 85 OK |
| Perfiles | Log de carga con `weights=6` en los cuatro |

`ia2a_test` e `ia2b_test` se repitieron tras la última corrección.

**Partida 1** (seis enemigos con Mira, armadura 2): victoria en 13 rondas. `.jsonl` de 129 eventos, `event_seq` 0–128 sin huecos; 45 decisiones del evaluador y 12 `legacy_selector`, todas correlacionadas con su `action_result` por `decision_seq`; el desglose suma la puntuación en todas las candidatas. Fallo forzado: `STALE` y reintento `1.2` con el preferido conservado. Sin candidatas ni reserva forzado: `SKIPPED` con `actor_id`. `defend` por el camino real con `buffs_applied: damage_reduction` y daño reducido al 50 %. `recover` sin efecto descartada en 12 decisiones.

**Partida 2** (`recover` forzado, porque no salió elegida en la 1): `RESTORE` +5 de estamina con `source: ai` y `restored` en el log. Cierre `aborted`, `event_seq` sin huecos.

**Partida final** (sin parches, armadura 12): se desarrolla con normalidad. Se pidió jugarla con la telemetría desactivada; no se confirmó expresamente que no se creara fichero.

Parches `TEMPORAL IA-2` retirados (`Select-String` da 0).

## Incidencias

- `ia0d_test` tenía 3 fallos: leía los valores «por defecto» de `behavior_profile_id` y `threat_hint` en `telmori_wolf_base`, relleno desde IA-1a. Ahora los lee en una `CharacterDefinition` nueva.
- Cuatro avisos `SHADOWED_VARIABLE_BASE_CLASS` por `reference` en `combat_ai.gd` (corregidos).
- Avisos anteriores a la IA, sin tocar: `name` en `combat_arena_viewmodel.gd:434`; `Skill value -5 clamped to 0` en una tirada narrativa; `REDUNDANT_AWAIT` en `ia0d_test.gd:54`.

## Observaciones para IA-5 (sin cambiar)

- Con armadura 12 todo golpe enemigo hace 1 de daño y `expected_damage` casi no pesa; con armadura 2 sí discrimina.
- El guerrero sano no puede defender (≈4,3 frente a 12 o más): solo lo hizo con poca vida, gracias a `survival_bonus`.
- Jugador y Mira tienen la misma amenaza: el preferido se sortea en cada turno y los enemigos van alternando.
- El bandido sano (flexibilidad 10) tiene elegibles las cinco candidatas, con `defend` ≈18 % (calculado, no observado en partida).
- Un `recover` de efecto parcial compite y recibe `survival_bonus`.
- El bloque F de `ia2a_test` sigue usando flexibilidad 15 como dato fijo de la prueba.
