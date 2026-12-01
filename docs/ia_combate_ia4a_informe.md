# Athelia — IA-4a: moral individual y huida, motor (informe de cierre)

**Fecha:** 2026-11-30 · **Spec:** `docs/ia_combate_ia4_spec.md` · **Base:** `docs/ia_combate_ia3c_informe.md`
**Estado:** cerrada y validada. `AI_VERSION` 0.5.0 (`docs/ai_changelog.md`). IA-4 sigue abierta (faltan 4b y 4c).

## Qué se hizo

Los enemigos con moral (`bandit`, `soldier`) dudan y huyen por lo que les pasa a ellos y a los suyos. La moral de grupo por PV desaparece. Los lobos y Mira no tienen moral.

| Fichero | Cambio |
|---|---|
| `core/ai/morale_model.gd` (nuevo) | `MoraleModel`: puro; fórmula, estados con histéresis, golpe grande y `outnumbered` |
| `core/ai/morale_tracker.gd` (nuevo) | `MoraleTracker`: anota sucesos con identidad desde `character_died` y `character_damaged` |
| `core/ai/combat_ai_state.gd` | `morale_value`; `morale_state` y `processed_morale_events` en uso |
| `core/combat/enemy_ai.gd` | `update_morale()`: una evaluación por turno, antes de decidir |
| `core/ai/combat_ai.gd`, `ai_decision_runner.gd` | Modificadores de `SHAKEN`, `morale_flee`, filtro de `flee`, `kind` |
| `core/event_bus.gd` | Nueva `enemy_morale_changed(enemy_id, state, details)`; fuera `enemy_group_fled` |
| `core/ai/combat_telemetry_recorder.gd`, `combat_telemetry.gd` | Eventos `morale_change` y `flee`; `AI_VERSION` 0.5.0 |
| `scenes/combat/combat_production_scene.gd` | Crea y desconecta el `MoraleTracker` |
| `core/characters/character_definition.gd` | `is_leader` (copiado por `duplicate_definition()`) |
| `enemy_base.tres`, `telmori_warrior_base.tres`, `telmori_warrior_weak.tres` | `skill.enemy.flee` en el kit |
| `core/game_loop_system.gd`, `combat_encounter_definition.gd`, `enemy_world_link.gd`, `scenes/combat/combat_test.gd` | Retirada de la moral de grupo |
| `test/ia4a_test.gd` / `.tscn` (nuevo) | 69 comprobaciones; sin advertencias provocadas |
| `test/ia0d`, `ia1c`, `ia2b`, `ia3a`, `ia3c` | Kits con `flee`, `flee` descartada y `AI_VERSION` |
| `test/test_group_morale.*` | Borrados |

## Fase 0: lo que corrigió a la spec

- La moral de grupo no estaba en `combat_system.gd`; sí en `combat_test.gd`, que no figuraba.
- `character_damaged` también sale en los ticks de sangrado y drenaje, y una muerte puede terminar el combate a mitad de la emisión.
- `flee` ya aparecía como candidata `SELF` y habría recibido `survival_bonus`.
- `behavior_profile.gd` no necesitó cambios.
- También cambia `ai_decision_runner.gd`: la moral se evalúa una vez por turno y los reintentos `STALE` la leen del estado.

## Contrato

- Reparto: `MoraleTracker` solo anota, `MoraleModel` solo calcula, `EnemyAI` evalúa y avisa, `CombatAI` decide y `Combat` ejecuta.
- Identidad de suceso `"<tipo>:<id_origen>"`. Cada golpe grande cuenta (su id es un contador); la muerte del líder es `leader_died` y no además `ally_died`.
- `enemy_morale_changed` y `morale_change` salen **solo en transiciones**; la consola escribe la línea de moral también cuando cambia el valor sin cambiar el estado.
- `BROKEN` es terminal. El valor no se recorta a 0.
- `BROKEN` + `can_flee` + candidata `flee`: decisión `morale_flee`, sin puntuar ni consumir RNG (`chosen.score` `null`). Sin poder huir, se combate con los modificadores de `SHAKEN` y `flee` sale en `discarded` (`cannot_flee`).
- Fuera de `BROKEN`, `flee` no se puntúa (`discarded`, `flee_not_broken`).
- Sin `shaken_modifiers` en el perfil, `SHAKEN` no modifica nada; sin `big_hit_pct`, 25 %.
- `decision` añade `kind` y `morale_modifiers`; `morale_state` es `null` en quien no tiene moral. Los términos multiplicados llevan `morale_mult` y el desglose sigue sumando exacto.
- `flee` en el log: causa `morale` (de `enemy_fled`) o `player` (de `escape_succeeded`).

## Decisiones

Las diez de la spec con la opción A; la señal de la decisión 10 lleva además `details`.

## Validación

| Prueba | Resultado |
|---|---|
| `ia4a_test` | 69 OK, 0 fallos (también tras retirar los parches temporales) |
| `ia0c`, `ia0d`, `ia1a`, `ia1b`, `ia1c` | 64, 88, 159, 41 y 71 OK |
| `ia2a`, `ia2b`, `ia3a`, `ia3b`, `ia3c` | 63, 32, 54, 54 y 51 OK |
| Búsqueda de `_check_group_morale`, `enemy_group_fled`, `morale_threshold_pct` | 0 resultados |
| Depurador → Errores | Sin novedades (confirmado por Fernando) |

Partidas con umbrales temporales (`shaken_enter` 90, `shaken_exit` 95, `broken` 70), ya retirados:

| Combate | Visto en el log |
|---|---|
| Emboscada del bosque (3 guerreros, 3 lobos) | 3 `morale_change`, 1 huida |
| Guarida (4 guerreros, 4 lobos) | 7 `morale_change`, 3 huidas, dos seguidas en la misma ronda sin saltar turnos |
| Guarida, atacando a los lobos | 8 `morale_change`, 4 huidas; la del último en pie cierra con `victory`; aparece `outnumbered` |
| Telemetría desactivada | Se juega igual (confirmado por Fernando, sin salida adjunta) |

En los tres logs: `AI_VERSION` 0.5.0, `event_seq` y `decision_seq` sin huecos, ningún `error`, desglose exacto, ni lobos ni Mira con moral y la huida sin consumir RNG de IA.

Un fallo en la primera pasada de `ia4a_test` era de la prueba: marcaba `is_leader` en la definición compartida.

## Sin validar en partida

Umbrales reales de los perfiles; perfil `coward`; `leader_died` (ningún enemigo es líder); `BROKEN` con `can_flee = false`; moral de un refuerzo; golpe grande causado por un tick.

## Pendientes que deja

- **4b:** la ficha del huido sigue en la arena y el registro no cuenta defender, recuperar ni huir.
- **4c:** `combat_end.statuses` no distingue al huido ni al muerto.
- **IA-5:** con los umbrales reales los soldados casi nunca huyen y `coward` sigue sin asignar.
- `is_leader` va por definición: un líder único necesita su propio `.tres`.
- Observado leyendo el código, sin reproducir en partida y anterior a 4a: si un enemigo muere por un tick al empezar su turno, se saltaría al siguiente.
