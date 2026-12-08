# Spike 25: plan por subfases

**Fecha:** 2026-12-08 · **Estado:** 25a a 25e cerradas (validadas) y documentación de cierre actualizada.
**Base:** `docs/spike_25_fase0.md`, `docs/spike_25_maqueta.md`, `docs/ia_combate_legado_para_rediseno.md`, `docs/spike_25e_fase0.md`. Informe: `docs/spike_25_informe.md`.

## Decisiones de Fernando

| # | Decisión |
|---|---|
| D1 | Primero el modelo de acciones: teclas y botones hacen lo mismo; Defender y Huir existen como botones |
| D2 | Pociones solo en el turno del jugador, **una por turno**, sin gastar el turno. En un futuro, con momentos de reacción, podría consumir 1 |
| D6 | Resumen de fin de combate con «Continuar» (maqueta A: panel central sobre el tablero atenuado; sale en victoria, huida y derrota; contenido actual suficiente, ampliable) |
| Botín | B1 tirada al terminar la victoria; B2 lo no recogido al pulsar «Continuar» se pierde; B3 sin límite de mochila por ahora; B4 el oro es una línea más. Maqueta A: sección «Botín» dentro del resumen |
| Grupo | Protagonista + 2 compañeros de momento (la especificación puede llegar a 3) |
| Término | **«Estamina»** en toda la interfaz (botones, barras, habilidades, inventario) |

**Supuestos si no se indica otra cosa:** D3 vista intercambiable sí; D5 estado aparente del enemigo; D8 borrar `combat_hud` tras buscar referencias.

## Subfases

| Fase | Contenido | Validación |
|---|---|---|
| 25a Acciones | Teclas según loadout; entrada única en el controlador; `defend`/`flee` como `.tres` sin coste; `starting_loadout` | **Hecha:** 14 pruebas, serie 79,3 % y 12,2 rondas, partida |
| 25b Vista separada | `Combat` emite hechos (`combat_feedback`); contrato de la vista de arena; `request_target(id)` | **Hecha:** serie `c5_chain_25b` idéntica a 25a |
| 25c Ventana nueva | Maqueta A: tablero 18×10, fichas, estados, botones con icono y tecla, paneles, registro plegable | **Hecha:** 14 pruebas con 0 fallos y 0 errores de script, serie `c5_chain_25c` idéntica (238/300), partida a pantalla completa y ~1152×648 |
| 25d Fin de combate | Resumen con «Continuar»; se salta sin arena; método público en `SceneOrchestrator` | **Hecha (2026-12-08):** 14 pruebas; victoria con escena narrativa, huida (vuelta al pueblo), derrota (resumen y Game Over), compañero caído, mejoras de habilidad y ~1152×648 |
| 25e Botín | Lista en el resumen con «Recoger» y «Recoger todo»; tirada en core; sin bolsas de mundo | **Hecha (2026-12-08):** 15 pruebas (`ia25e_test` 27 OK, resto con los recuentos de siempre, 0 errores de script); partida con «Recoger todo», «Recoger» por línea y «Continuar» |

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

## 25e: lo implementado

- `CombatLootSpawner` pasa a resolver el botín como datos: al llegar `combat_result_ready` con victoria tira las tablas de los enemigos **abatidos** (los huidos no suelen soltar nada), suma las líneas iguales y lo deja en `take_rolled_loot()`. `deliver(item_id, quantity)` entrega con `Inventory.add_item` o `Resources.add_resource` (oro) y devuelve false si no cabe. La tirada es de core: la vista y el ViewModel no usan RNG.
- Retirado el camino de las bolsas de mundo (`spawn_pending_loot`, `_register_loot_bag_instance`), que escribía la tabla en la definición compartida `loot_bag_01`. `combat_loot_bag_spawned` sigue declarada en `EventBus` sin emisor.
- `CombatSummaryData.loot` con estados `pending` / `collected` / `no_fit`; el ViewModel toma el botín al publicar el resumen y gana `request_collect(index)` y `request_collect_all()` (motivo nuevo `summary_loot`, con su caso en la View). La vista dibuja la sección «Botín» y un pie con «Recoger todo» y «Continuar»; con botín pendiente Intro recoge todo y «Continuar» pierde su «(Intro)».
- Sin arena o con `presentation_time_scale` ≤ 0 no hay resumen y no se entrega botín (como antes). Los refuerzos no están en las definiciones del encuentro y no sueltan botín.
- `test/ia25e_test.gd` (27 comprobaciones): tirada, solo abatidos, desenlaces sin botín, entrega, estados de la lista, localización y contratos.

## Pendientes anotados

- Progresión: el golpe letal no genera marca de mejora (`notify_skill_outcome` llega cuando `SkillProgression` ya cerró el combate). Corregirlo cambia reglas y puede mover la línea base.
- La lista de objetivos no se actualiza al llegar un refuerzo hasta que muere o huye alguien, o se pulsa una ficha.
- `ui/combat/damage_number.tscn` (con script incrustado) parece no usarse.
- Tras atacar, las pociones pueden mostrar «Usada» hasta el turno siguiente.
- Resumen: sin mejoras la sección no aparece (decisión por defecto; se puede mostrar «Ninguna mejora»).
- Botín: sin límite de mochila (`Inventory.add_item` no valida capacidad: «No cabe» solo salta si falla); solo existe la tabla `enemy_base_drops`; los refuerzos no sueltan botín; el botín no se entrega sin arena.
