# Spike 25 (numeración por confirmar): plan por subfases

**Fecha:** 2026-12-08 · **Estado:** 25a, 25b, 25c y 25d cerradas (validadas). Siguiente: 25e (botín), con Fase 0 sobre el código real.
**Base:** `docs/spike_25_fase0.md`, `docs/spike_25_maqueta.md`, `docs/ia_combate_legado_para_rediseno.md`.

## Decisiones de Fernando

| # | Decisión |
|---|---|
| D1 | Primero el modelo de acciones: teclas y botones hacen lo mismo; Defender y Huir existen como botones |
| D2 | Pociones solo en el turno del jugador, **una por turno**, sin gastar el turno. En un futuro, con momentos de reacción, podría consumir 1 |
| D6 | Resumen de fin de combate con «Continuar» (maqueta A: panel central sobre el tablero atenuado; sale en victoria, huida y derrota; contenido actual suficiente, ampliable) |
| Botín | Se recoge desde una lista de objetos en el resumen (fase aparte, 25e) |
| Grupo | Protagonista + 2 compañeros de momento (la especificación puede llegar a 3) |
| Término | **«Estamina»** en toda la interfaz (botones, barras, habilidades, inventario) |

**Supuestos si no se indica otra cosa:** D3 vista intercambiable sí; D5 estado aparente del enemigo; D8 borrar `combat_hud` tras buscar referencias.

## Subfases

| Fase | Contenido | Validación |
|---|---|---|
| 25a Acciones | Teclas según loadout; entrada única en el controlador; `defend`/`flee` como `.tres` sin coste; `starting_loadout` | **Hecha:** 14 pruebas, serie 79,3 % y 12,2 rondas, partida |
| 25b Vista separada | `Combat` emite hechos (`combat_feedback`); contrato de la vista de arena; `request_target(id)` | **Hecha:** serie `c5_chain_25b` idéntica a 25a |
| 25c Ventana nueva | Maqueta A: tablero 18×10, fichas, estados, botones con icono y tecla, paneles, registro plegable | **Hecha:** 14 pruebas con 0 fallos y 0 errores de script, serie `c5_chain_25c` idéntica (238/300), partida a pantalla completa y ~1152×648 |
| 25d Fin de combate | Resumen con «Continuar»; se salta sin arena; método público en `SceneOrchestrator` | **Hecha:** 14 pruebas (0 fallos, 0 errores de script); partidas de victoria con escena narrativa, huida (vuelta al pueblo), derrota (resumen y Game Over), compañero caído, mejoras de habilidad y ~1152×648 |
| 25e Botín | Lista en el resumen, «Recoger todo», elegir si la mochila se llena | Por definir |

## 25c: añadidos posteriores a la maqueta

- Iconos propios en `ui/design_system/assets/icons/combat/`; `data/ui/combat_icons.json` y `data/ui/combat_board.json`.
- `Combat.get_status_list(id)` (solo lectura), con `defending` y `fleeing`.
- `ui/combat/combat_arena_divider_line.gd` ya no se usa.

## 25d: lo implementado

- `SceneOrchestrator._on_combat_ended()` guarda el resultado, consume de inmediato la escena de victoria pendiente y espera a `continue_after_combat()` (público). Sin HUD, sin `can_present_result()` o con `presentation_time_scale` ≤ 0 continúa sin esperar clic.
- `GameLoop.set_result_presentation()` bloquea la entrada (`is_input_blocked()`) mientras el resumen está abierto, también tras una huida.
- `CombatSummaryData` (datos) y `CombatSummaryView` (vista) en `ui/combat/`; el ViewModel de la arena construye el resumen en `combat_result_ready`, acumula `skill_improved` y publica el motivo `summary`. `_ended` evita refrescos tras el final.
- Contenido: rondas, estado del grupo (vida y estamina, «se levanta con 1 de vida», «Fuera de combate»), enemigos abatidos, huidos o en pie, y habilidades mejoradas solo si las hay.
- Lección: en Godot, `set_anchors_preset` conserva el tamaño actual y deja un control sin tamaño en 0; para llenar el padre usar `set_anchors_and_offsets_preset`.
- Los nuevos `class_name` y CSV exigen abrir el editor una vez; sin ello `ia4b` falla en el ViewModel.

## Pendientes anotados

- Progresión: el golpe letal no genera marca de mejora (`notify_skill_outcome` llega cuando `SkillProgression` ya cerró el combate). Corregirlo cambia reglas y puede mover la línea base.
- La lista de objetivos no se actualiza al llegar un refuerzo hasta que muere o huye alguien, o se pulsa una ficha.
- `ui/combat/damage_number.tscn` (con script incrustado) parece no usarse.
- Tras atacar, las pociones pueden mostrar «Usada» hasta el turno siguiente.
- Resumen: sin mejoras la sección no aparece (decisión por defecto; se puede mostrar «Ninguna mejora»).

## Botín: situación en el código

- `CombatLootSpawner` registra los enemigos derrotados y marca botín pendiente al ganar.
- `spawn_pending_loot()` no tiene llamador en producción, así que hoy no se recibe botín.
- Por comprobar: la tabla de botín se escribe en la definición de la interacción, que podría ser compartida por todas las bolsas.
