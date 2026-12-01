# Athelia — IA-4b: arena y registro de combate ante la huida (especificación)

**Fecha:** 2026-11-30 · **Base:** `docs/ia_combate_ia4_spec.md` §1, `docs/ia_combate_ia4a_informe.md`, `athelia_ui_architecture.md`
**Estado:** Fase 0 hecha sobre el código del 2026-11-30 (resumen en §2); decisiones y maqueta pendientes.

## 1. Objetivo

Que lo que el motor ya hace desde IA-4a se vea en pantalla: el enemigo que huye sale de la arena, el registro cuenta la huida, la defensa y la recuperación, y (según la decisión 3) se percibe quién flaquea.

No cambia lo que decide la IA: `AI_VERSION` sigue en 0.5.0 y la telemetría no cambia.

## 2. Fase 0 (código real)

| Tema | Qué hay |
|---|---|
| Pantalla | `ui/combat/combat_arena_panel.gd/.tscn` (`CanvasLayer`, `SceneOrchestrator.OVERLAY_COMBAT_HUD`) con `CombatArenaViewModel`. `combat_production_scene` no tiene UI |
| Huida | `CombatArenaViewModel` no escucha `enemy_fled`: la ficha del huido se queda con sus PV. `PlayerCombatController` ya lo escucha (el objetivo se reasigna) |
| Fichas | La View no borra nunca una ficha (`_tokens` solo crece; los muertos quedan a 0 PV). Los enemigos van en `%EnemyColumn` (`GridContainer`) dentro de un envoltorio (`_enemy_slots`); `_rescale_enemy_tokens()` solo recalcula si cambia el número de fichas enemigas |
| `UICombatToken` | Tamaño fijo 96×144. Estados: turno y objetivo. No tiene estado de huido ni de moral |
| Registro | `LogEntryData {text_key, format_args, grade}` + `localization/combat.csv` (`id,en,es`). Hay líneas de ataque, esquiva, tambaleo, desarme, guardia del jugador (`defense_activated`) y huida del jugador (`escape_*`) |
| Skills `SELF` de IA | `Combat._resolve_self_skill()` emite `combat_action_completed` con `{action: "self", skill_id, actor, restored, fled, buffs_applied}`. El ViewModel lo recibe y no escribe nada: ni defender ni recuperar tienen línea (enemigos y Mira) |
| Orden de señales | `enemy_fled` sale **antes** que el `combat_action_completed` de esa misma acción |
| Moral | `EventBus.enemy_morale_changed(enemy_id, state, details)`, solo en transiciones y antes de la decisión del turno. Nadie de la interfaz la escucha |
| `EnemyWorldLink` | **Ya migrado en 4a** a `enemy_fled`. `register_fled_cleanup()` no tiene llamadores. No hay trabajo en 4b |
| Nombres sin traducir | `localization/characters_telmori.csv` tiene las claves, pero sus `.translation` **no están** en `locale/translations` de `project.godot`: por eso el registro muestra `character_telmori_wolf_name` |
| Fin de combate | Si huye el último enemigo, `combat_ended` llega enseguida y la arena se vacía: la última línea del registro apenas se ve |

Antes de implementar, comprobar en la Fase 0 del chat: que ningún otro nodo localiza la ficha del huido por su grupo (`token.add_to_group(entity_id)`, usado por `Combat` para números de daño y VFX), y qué hace `test/ia3b_test.gd` con el panel.

## 3. Maqueta (antes de implementar)

Tres disposiciones para el enemigo huido (a 1152×648 con 8 enemigos y a 1680×1050):

- **A — Desaparece:** se retira la ficha y su hueco; el resto se reordena (y puede crecer).
- **B — Hueco vacío:** la ficha se oculta pero su sitio se conserva; nada se mueve a mitad de combate.
- **C — Atenuada con rótulo «Huyó»:** se queda en su sitio, apagada.

Y para la moral, si la decisión 3 es indicador: rótulo corto bajo la ficha, marca de color sobre ella o nada (solo registro).

## 4. Decisiones

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | Ficha del huido | A / B / C de §3 | **B**: se distingue del muerto (que se queda a 0 PV) y no mueve fichas ni retículas |
| 2 | Momento de retirarla | **A)** Al recibir `enemy_fled`. **B)** Con un fundido corto | **A**; la animación es de otro spike |
| 3 | Moral visible | **A)** Línea en el registro al entrar en `SHAKEN` y en `BROKEN`. **B)** A + indicador en la ficha. **C)** Nada | **A**: la señal ya existe y no toca el Design System. B si en la maqueta el registro no basta |
| 4 | Cómo sabe el ViewModel que una skill `SELF` fue defensa | **A)** `Combat` añade `defended: bool` al resultado (la variable ya existe). **B)** El ViewModel mira los efectos de la skill | **A**: una línea en `Combat` y no se duplica la regla |
| 5 | Líneas de defender y recuperar | **A)** Enemigos y Mira por el mismo camino. **B)** Solo enemigos | **A** |
| 6 | Huida del último enemigo | **A)** Dejarlo así y anotarlo. **B)** Pausa antes de cerrar el combate | **A**: el cierre del combate es de 4c |
| 7 | Nombres sin traducir | **A)** Alta manual de `characters_telmori` en Project Settings → Localization, dentro de 4b. **B)** Fuera | **A**: sin ello las líneas nuevas se leen mal |
| 8 | Enemigos con el mismo nombre («Guerrero Telmori» ×4) | **A)** Fuera de 4b, anotado. **B)** Numerarlos en arena y registro | **A**: es del rediseño de la UI de combate |

## 5. Diseño (con las recomendaciones)

### 5.1 ViewModel (`CombatArenaViewModel`)
- Conecta `EventBus.enemy_fled` y `EventBus.enemy_morale_changed`.
- `enemy_fled(id)`: `token.has_fled = true`, `is_targeted = false`, `is_current_turn = false`; añade `LOG_ENEMY_FLED`; emite `changed("tokens")`. La entrada **no** se borra de `combat_tokens`.
- `enemy_morale_changed(id, state, _details)`: `LOG_MORALE_SHAKEN` o `LOG_MORALE_BROKEN`; si vuelve a `STEADY`, `LOG_MORALE_RECOVERED`.
- `combat_action_completed` con `action == "self"`: si `defended`, `LOG_DEFEND_ACTIVATED`; por cada recurso de `restored` con valor > 0, `LOG_RECOVER_STAMINA` o `LOG_RECOVER_HEALTH`. `fled` no escribe nada aquí (lo hace `enemy_fled`).
- La línea de guardia del jugador por `defense_activated` no se toca; comprobar que no sale duplicada.

### 5.2 Datos de la ficha y View
- `CombatTokenData.has_fled: bool = false`.
- `CombatArenaPanel._apply_token_data()`: con `has_fled`, `token.visible = false` (el envoltorio conserva el hueco). No hace falta una razón nueva de `changed`.
- Un huido no vuelve a recibir turno, objetivo ni refresco que lo haga visible.

### 5.3 `Combat`
Una línea: `"defended": defended` en el diccionario de `_resolve_self_skill()`.

### 5.4 Localización (`combat.csv`, columnas `id,en,es`; textos con comas, entrecomillados)

| Clave | ES |
|---|---|
| `LOG_ENEMY_FLED` | ¡%s huye del combate! |
| `LOG_MORALE_SHAKEN` | %s empieza a flaquear. |
| `LOG_MORALE_BROKEN` | %s se derrumba. |
| `LOG_MORALE_RECOVERED` | %s recobra el ánimo. |
| `LOG_RECOVER_STAMINA` | %s recupera el aliento (+%d de estamina). |
| `LOG_RECOVER_HEALTH` | %s se recompone (+%d de salud). |

Además, alta de `characters_telmori.en.translation` y `.es.translation` en Project Settings → Localization (decisión 7).

## 6. Tareas
1. Fase 0 corta (los dos puntos abiertos de §2) y maqueta.
2. `combat_token_data.gd` (campo nuevo).
3. `combat_arena_viewmodel.gd` completo.
4. `combat_arena_panel.gd` (parche).
5. `combat_system.gd` (parche de una línea).
6. `combat.csv` y alta de localización.
7. `test/ia4b_test.gd` + `.tscn`.

## 7. Validación

**`ia4b_test`:** `enemy_fled` marca la ficha, quita objetivo y turno y escribe una línea; un aliado o un id desconocido no hace nada; las tres líneas de moral; defensa y recuperación desde un resultado `self` (y nada si lo recuperado es 0); `Combat` incluye `defended`; las claves nuevas se traducen en ES y EN con el número de marcadores correcto; sin `Color(` y la View sin acceso nuevo a core.

**Partida** (con los umbrales de moral subidos por un parche `TEMPORAL IA-4`, como en 4a):
- Al flaquear y romperse un guerrero salen sus dos líneas; al huir, su ficha desaparece y el resto no se mueve.
- Defender (guerrero) y recuperar (lobo) dejan línea.
- Los nombres salen traducidos.
- Huida del objetivo actual: la retícula pasa a otro.
- Un refuerzo posterior se coloca bien y el combate siguiente empieza sin huecos.
- 1152×648 y 1680×1050, ES y EN.
- Depurador → Errores sin avisos nuevos (ninguna «Razón desconocida»); `Select-String 'TEMPORAL IA-4'` vacío al cerrar.
- Todas las pruebas de IA en verde (`ia0c` a `ia4a`).

Parche temporal usado en 4a, en `core/combat/enemy_ai.gd`, antes de la línea `var hp_ratio` de `update_morale()`:

```gdscript
	state.profile.morale["thresholds"] = {"shaken_enter": 90, "shaken_exit": 95, "broken": 70}  # TEMPORAL IA-4
```

## 8. Fuera de alcance
`CombatantStatus`, `_evaluate_outcome()`, `combat_result_ready` y `combat_end` completo (4c); animaciones y sonido de huida; Tab y foco de los botones, texto de acciones desactivadas y demás pendientes de la UI de combate; `combat_hud.gd` (antiguo); `register_fled_cleanup()` sin llamadores; magnitudes de moral (IA-5).

## 9. Ficheros
`ui/combat/combat_arena_viewmodel.gd`, `combat_arena_panel.gd/.tscn`, `combat_token_data.gd`, `log_entry_data.gd`, `ui/design_system/components/ui_combat_token/*`, `core/combat/combat_system.gd`, `core/event_bus.gd`, `localization/combat.csv`, `localization/characters_telmori.csv`, `project.godot`, `test/ia3b_test.gd` y `test/ia4a_test.gd` (patrón).

## 10. Al cerrar
Informe `docs/ia_combate_ia4b_informe.md`; historial (un párrafo), referencia («Combate — entrada y arena» y «Moral y huida»), `athelia_ui_architecture.md` si cambia el contrato de la pantalla, lecciones nuevas, estructura de carpetas (prueba nueva) y `estado_actual.md` (retirar el pendiente del token `FLED`, las líneas del registro y los nombres sin traducir).
