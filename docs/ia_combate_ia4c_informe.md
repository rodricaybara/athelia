# Athelia — IA-4c: contrato de resultados del combate (informe de cierre)

**Fecha:** 2026-12-01 · **Spec:** `docs/ia_combate_ia4c_spec.md` · **Base:** `docs/ia_combate_ia4_spec.md`, informes `ia4a` e `ia4b`
**Estado:** cerrada y validada. Con ella se cierra IA-4. `AI_VERSION` sigue en 0.5.0 y `SCHEMA_VERSION` en 1.

## Qué se hizo

El combate entrega el estado final de cada combatiente. No cambia lo que decide la IA, ninguna magnitud ni nada visible.

| Fichero | Cambio |
|---|---|
| `core/combat/combat_result.gd` (nuevo) | `CombatResult`: `CombatantStatus`, desenlace y estados como funciones puras, resultado de solo lectura |
| `core/event_bus.gd` | Señal `combat_result_ready(result)` |
| `core/game_loop_system.gd` | Roster, `_evaluate_outcome()`, `register_player_escape()`, resultado en `end_combat()`, rescate antes del resultado, arreglos de turnos, fuera el código muerto |
| `core/combat/combat_system.gd` | La huida pasa por `register_player_escape()` y se cancela si el protagonista está caído |
| `core/ai/combat_telemetry_header.gd` | `combat_end`: `side` y `status` por combatiente, y `player_rescued` |
| `scenes/combat/combat_production_scene.gd` | El payload de `combat_end` se construye en `combat_result_ready` |
| `test/ia4c_test.gd` / `.tscn` (nuevo) | 57 comprobaciones |

## Lo que la Fase 0 encontró

- El final no se evaluaba «una vez tras cada acción cerrada»: también dentro de `character_died`, y la huida iba aparte.
- `combat_end.statuses` nunca llevaba `fled` ni buffs: `Combat` los borraba antes de que la escena los leyera.
- Con el golpe letal, `combat_ended` sale antes que el cierre de la acción que lo causó.
- Dos fallos leídos en el código y no alcanzables con el contenido actual (nada aplica `bleeding`): la muerte por tick saltaba al siguiente, y el protagonista caído por su tick podía actuar y huir. Arreglados.

## Decisiones

Las diez de la spec con la opción recomendada: las líneas de huida y de golpe letal quedan para el rediseño; los dos fallos de turnos se arreglan aquí; se mantienen los puntos de evaluación; `register_player_escape()`; clase `CombatResult`; `side` `player`/`enemy`; `statuses` ampliado; solo señal, sin getter; la progresión del golpe letal queda aparte.

## Validación

`ia4c_test` 57 OK; `ia4a_test` 69 OK tras retirar los temporales; el resto de pruebas de IA en verde.

| Partida (`combat_end`) | Ayuda temporal | Visto |
|---|---|---|
| Victoria, guarida (`…1796139205018-611d`) | ninguna | 9 rondas; lobos y dos guerreros `DEAD`, dos `FLED` con `fled` en `conditions`; abre la escena narrativa |
| Victoria con rescate (`…1796139605133-d1ad`) | protagonista débil | 11 rondas; `player_rescued: true`, jugador y Mira `ALIVE` |
| Derrota con last stand (`…1796139845133-b4b0`) | protagonista y Mira débiles | 2 rondas; ambos `INCAPACITATED`, enemigos `ALIVE`; Game Over |
| Huida del protagonista (`…1796140150508-0fd5`) | umbral de huida a 0 | `escaped`, `flee` con causa `player`, todos `ALIVE`; vuelve al pueblo y el combate se puede repetir |
| Huida de enemigos (`…1796140523054-5c74`) | umbrales de moral 70/95/90 | 11 rondas; tres lobos `DEAD`, tres guerreros `FLED`; la última huida cierra el combate |

En todas, `combat_end` es la última línea, sin huecos en `event_seq` ni `decision_seq` y sin eventos `error`. Los temporales se retiraron y se comprobó en los ficheros.

Avisos vistos: `Skill value -5 clamped to 0` (anterior) y un `UNUSED_PARAMETER` en `morale_model.gd` causado por el propio temporal de moral.

## Sin validar en partida

Muerte por tick y protagonista caído por tick (solo `ia4c_test`); refuerzos en el resultado; huida con Mira incapacitada; combate lanzado desde exploración (no está en el camino de producción).

## Pendientes que deja

- **Rediseño del combate:** las líneas de la huida del último enemigo y del golpe letal no llegan a verse.
- **Progresión:** el golpe letal no cuenta (`notify_skill_outcome` llega después de `combat_ended`).
- **Narrativa:** nadie consume todavía `combat_result_ready` salvo la telemetría.
