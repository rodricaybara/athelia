# Athelia — Referencia de sistemas (estado actual)

> Las specs e informes de IA-0 a IA-4 y la spec de IA-5 que se citan abajo con ruta `docs/` ya no están en el proyecto de Claude (solo en el repo). Para saber qué hace cada subfase, ver `athelia_historial_spikes.md`.

Motor: Godot 4.7.2 (Forward Plus). RPG por turnos con escenas narrativas e interactivas, combate, diálogo, economía y guardado.

Este fichero describe **qué existe hoy y cómo se comporta**. El porqué de cada decisión está en `athelia_historial_spikes.md`; las lecciones reutilizables en `athelia_lecciones_tecnicas.md`; el árbol de ficheros en `athelia_estructura_carpetas.md`; el patrón MVVM y el Design System en `athelia_ui_architecture.md` (no se duplican aquí).

---

## Autoloads

### Infraestructura base
| Singleton | Script | Descripción |
|---|---|---|
| `EventBus` | `core/event_bus.gd` | Bus de eventos desacoplado. |
| `GameLoop` | `core/game_loop_system.gd` | Máquina de estados global y fases de turno de combate. Ver «GameLoop». |
| `SceneOrchestrator` | `core/scene_orchestrator.gd` | Reacciona a `game_state_changed` para mostrar/ocultar overlays y cargar/descargar escenas. Nunca modifica `GameState`. Ver «SceneOrchestrator». |
| `SaveManager` | `core/save/save_system.gd` | Guardado/carga. Slot único `"quicksave"`. Ver «Guardado». |
| `UITokens` | `ui/design_system/tokens/ui_tokens.gd` | Tokens de diseño. |

### Personaje
| Singleton | Script | Descripción |
|---|---|---|
| `Characters` | `core/characters/character_system.gd` | Creación, acceso y ciclo de vida de personajes. |
| `Modifiers` | `core/characters/modifier_applicator.gd` | Aplica modificadores sobre atributos. No emite `temporary_state_added/removed/expired` y nadie aplica estados temporales en producción. Los modificadores `attribute.<base>` **no** afectan a los derivados: `AttributeResolver._resolve_linear_combination` lee `state.get_base_attribute()`, y `AttributeResolver.resolve()` solo sirve para derivados. |
| `Resources` | `core/resources/resource_system.gd` | Recursos vitales (vida, stamina, oro). `register_entity()` depende de `Characters`/`AttributeResolver` (sincroniza `max_effective` vía `AttributeResolver.resolve_resource_max()`): `Characters.register_entity()` debe haberse llamado antes. Sin lista, `register_entity(id)` da de alta los tres recursos (log `with 3 resources`); **vida y estamina máximas son siempre derivadas** (`health_max = con × 5`, `stamina_max = con × 2 + fue × 1,5`) y los `.tres` de enemigo ya no declaran `health`/`stamina` en `starting_resources` (solo `focus` y `gold`). Su lista de recursos en `_load_resource_definitions()` está hardcodeada (`health`, `stamina`, `gold`), a diferencia de Skills/Items; **`focus` no es un recurso registrado** (ninguna skill cargada lo cuesta). Carga con `load()` y una línea de log por definición (`Loaded definition: <id> (combat_regen_per_round=…)`). `_emit_resource_changed()` reenvía a `EventBus.resource_changed`. `has_resource(entity_id, resource_id)` comprueba sin error si el recurso existe (`get_resource_state` da error). **Regeneración:** continua en `_process` (la estamina, 10/s tras `regen_delay = 2.0`); `set_regen_suspended(bool)` la detiene y la gobierna `GameLoop` al entrar/salir de `COMBAT_ACTIVE` (log `Regeneración continua SUSPENDIDA/REANUDADA`). En combate, `apply_combat_round_regen(entity_id) -> Dictionary` suma `ResourceDefinition.combat_regen_per_round` (estamina = 10; es un `@export` de `.tres`, sin `from_dict` ni registry) sin pasar de `max_effective` y devuelve lo añadido. |
| `Skills` | `core/skills/skill_system.gd` | Registro, acceso y uso de habilidades. `SkillRoller` (estático, no autoload) resuelve D100 con 5 grados: `FUMBLE`/`FAILURE`/`SUCCESS`/`SPECIAL`/`CRITICAL`; `CRITICAL` (skill/20) y `SPECIAL` (skill/5) dinámicos, `FUMBLE` absoluto (≥98). Un único `_roll_d100()` con RNG estático inyectable (`set_seed()`/`set_rng()`/`reset_rng()`; `null` = RNG global); `get_grade_probabilities()` y `get_success_chance()` usan la misma `_determine_result()` que la tirada. `learn_skill()` enseña una skill fuera del kit inicial. **Cooldowns:** fuera de combate corren en segundos (`_process`); con `combat_started` entra en modo combate (`_combat_mode`; red de seguridad por `game_state_changed` y `GameLoop.is_in_combat()`) y los cooldowns pasan a rondas: `request_use` los fija con `SkillInstance.start_cooldown_rounds()`, cada `round_started` los baja 1 (`tick_round_cooldown()`, log `✓ Ronda N: <skill> disponible de nuevo`) y se emite `combat_cooldowns_ticked`. `_process` sale sin avanzar en modo combate. Se ponen a 0 al entrar y al salir de combate. `SkillInstance.cooldown_rounds_for()` es la única conversión `base_cooldown` → rondas (`int()`: ligero 1, esquiva 2, barrido 2, pesado 3, golpe aturdidor 2). Una skill usada en la ronda R con cooldown N vuelve a estar disponible en R+N. `cooldown_started.duration` va en la unidad del modo. `EventBus.skill_used` no tiene emisor; `SkillSystem.skill_used` es local (la escucha `Combat`). `Skills.can_use` no comprueba `is_unlocked`. Los `.tres` de skills se cargan de `data/skills/` de forma recursiva (las de enemigos y de Mira viven en `data/skills/enemy/`). |
| `SkillProgression` | `core/skills/skill_progression_service.gd` | Progresión y aprendizaje. `notify_skill_outcome()` solo combate; `execute_learning_session()` es el camino fuera de combate (libros, entrenadores, narrativa con `SourceType.NARRATIVE`). |
| `SkillEventHandler` | `core/skills/skill_event_handler.gd` | Eventos de habilidades. |
| `Stress` | `core/skills/stress_system.gd` | Estrés del personaje (escucha `character_unregistered`). |

### Ítems y equipo
| Singleton | Script | Descripción |
|---|---|---|
| `Items` | `core/items/item_registry.gd` | Registro de definiciones (escaneo recursivo de `data/items/`). |
| `Inventory` | `core/items/inventory_system.gd` | Inventario por entidad. `add_item` no valida capacidad y devuelve `true` aunque sobrescriba una pila no apilable existente o recorte al tope de pila (quien transfiera pre-valida). |
| `Equipment` | `core/items/equipment_manager.gd` | Equipo por entidad. **Independiente de `Inventory` por diseño:** equipar no saca el ítem de la mochila y quitarlo de la mochila no lo desequipa. |
| `Bridge` | `core/items/item_character_bridge.gd` | Adaptador ítems ↔ Characters/Resources/Skills. Ver «ItemCharacterBridge». |

### Mundo y combate
| Singleton | Script | Descripción |
|---|---|---|
| `Combat` | `core/combat/combat_system.gd` | Combate por turnos. Ejecuta las acciones por `Skills.request_use` (`_on_execute_combat_action`) y escucha la señal local `Skills.skill_used`. Al recibir `combat_ended` limpia buffs, contexto de skill, módulos de defensa y huida y último atacante (no al empezar: `_apply_surprise` aplica buffs antes de `combat_started`, y siguen vigentes al empezar). `next_request_id()` entrega el id de cada petición de acción; `get_last_attacker(id)`. En `_on_execute_combat_action` fija `_current_request_id` y emite `EventBus.combat_action_started` justo después; `_current_request_id = -1` se reinicia en `_on_combat_started`. Emite `NO_TARGET`/`DISARMED`/`INVALID_TARGET` como códigos de motivo en `combat_action_failed` (`INVALID_TARGET` se comprueba antes de coste y cooldown; **desde IA-1c solo emite el fallo y no cierra el turno**: lo cierra el actor, es decir, la IA; el `completed` de `DISARMED` solo se emite para `PLAYER_ID`) y reenvía `skill_failed` solo en combate. **Todo emit de `combat_action_failed` copia antes el `request_id` a una variable local** (`failed_request_id`): Godot pasa por referencia el miembro usado como argumento y un reintento anidado de la IA lo cambiaría antes de que lo lean los demás oyentes. **Fórmula única de daño:** funciones puras (`_effect_damage`, `_mitigate_damage`, …) que usan por igual el camino real y `estimate_damage()`. **Skills `SELF`:** la rama genérica (`_resolve_self_skill`) solo resuelve si la acción en curso es esa skill (`_pending_skill_context`); efectos `BUFF` (por `_build_buff()`, único constructor de buffs; su `duration` son turnos del dueño y respeta un `expires_on` explícito: `"use"` → `uses_left` 1 y `turns_left` 0; sin él, `duration == 0` = «uso»), `RESTORE` y `FLEE` (`FLED` + `EventBus.enemy_fled`), y su resultado informa `buffs_applied`; `dodge` conserva su rama (animación y log) pero construye sus buffs con `_build_buff()` y su `.tres` declara `"expires_on": "use"`. **Multi-objetivo:** `_get_hit_targets(attacker_id, target_id, skill_def)` usa `_get_hit_pool(attacker_id)`: un aliado golpea a `GameLoop.get_active_enemies()` y un enemigo a `_get_opponents()` (jugador y compañeros activos); `sweep` es `MULTI_ENEMY` con `max_targets` 2 y no hay ninguna skill `AREA` pura. **Defensa:** `DefenseModule` (`class_name` activo en `defense_module.gd`) calcula el desbordamiento de estamina antes de tocar recursos; solo funciona para `PLAYER_ID`. **API de lectura (IA-0c; la usan `CombatSnapshot`, `TargetPicker` y `CombatAI`):** `get_candidates(actor_id)` (una por skill utilizable × objetivo válido, ordenadas por `action_id` y `target_ids[0]`; excluye lo impagable, en cooldown, bloqueado por `DISARMED` o sin conversión en `effect_value`; `dodge` queda fuera por esto último), `estimate_damage()`, `estimate_threat()` (lee `threat_hint` por `definition.get()`), `get_hp_ratio()`/`get_hp_state()`, `get_visible_conditions()`, `is_fled()`; desde IA-1a también `get_side(id)` (`&"ally"`/`&"enemy"`, envuelve `_is_ally()`) y `get_combatant_ids(side)` (combatientes no huidos con registro de recursos, caídos incluidos; misma lógica de bandos que `_get_opponents()`, pendiente de unificar). |
| `CombatLootSpawner` | `core/combat/combat_loot_spawner.gd` | Loot al terminar combate. `spawn_pending_loot()` solo la llama una escena de prueba y nadie escucha `combat_loot_bag_spawned` en producción. |
| `Economy` | `core/economy/economy_system.gd` | Compra, venta y precios. `reset_session()` recarga las `ShopInstance`. El tag `quest_loan` se trata como préstamo (sin coste, no vendible; `trade_type = "loan"`, error `LOAN_ITEM`). |
| `WorldObjects` / `WorldObjectSystem` | `core/world_objects/` | Objetos interactuables del mundo. Sin uso en el camino jugable actual. |
| `EnemyWorldLink` | `core/combat/enemy_world_link.gd` | Hueco para limpiar la representación de enemigos que huyen (`enemy_fled`). Sin casos de uso reales. |

### Narrativa y diálogo
| Singleton | Script | Descripción |
|---|---|---|
| `Narrative` | `core/narrative/narrative_system.gd` | Almacén de flags y variables (`set_flag`, `clear_flag`, `set_variable`, `get_variable`, `get_active_flags`). |
| `NarrativeDB` | `core/narrative/narrative_registry.gd` | Eventos narrativos. |
| `Checkpoints` / `CheckpointDB` | `core/narrative/` | Hitos narrativos; no es el almacén de flags. |
| `Dialogue` / `DialogueDB` | `core/dialogue/` | Sistema y registro de diálogos. El registro escanea subcarpetas de forma recursiva. |
| `NarrativeSceneDB` | `core/narrative_scenes/narrative_scene_registry.gd` | Escenas narrativas desde JSON. Consulta local síncrona, sin estado runtime. |
| `InteractiveSceneDB` | `core/interactive_scenes/interactive_scene_registry.gd` | Escenas interactivas (mapa de puntos de interés) desde `data/interactive_scenes/*.json`. **Escaneo sin recursión.** Sin estado runtime. |

**No confundir:** `core/narrative/` (hitos/eventos recordados) y `core/narrative_scenes/` (qué nodo de escena se muestra ahora). `InteractionOutcome.narrative_event_id` dispara `NarrativeSystem.apply_event()`, no `GameLoop.enter_narrative_scene()`.

### Companions
| Singleton | Script | Descripción |
|---|---|---|
| `Party` | `core/companions/party_manager.gd` | Grupo de personajes. `MAX_PARTY_SIZE = 3` (la decisión de diseño era 2: pendiente de decidir; la interfaz de Party no impone máximo). Party no deja pasar un `quest_loan` a un compañero. `_register_in_systems()` toma el kit de Mira de `Characters.get_definition(...).skills` y desbloquea todo (conserva un acceso privado a `_entity_skills`). Guarda la orden por defecto de cada companion (`get_default_order()`, `set_default_order() -> bool`, IA-3c): sale de `CharacterDefinition.default_order` al unirse y se borra al salir. |
| `PartyEventHandler` | `core/companions/party_event_handler.gd` | Eventos de party. |

### Clases estáticas y helpers (no autoload)
- `SessionReset.apply()` y `EntityLifecycle.unregister_everywhere(id)` (`core/session/`). Ver «Reinicio de sesión».
- `AdventureStarter.apply(adventure_id)` (`core/adventures/`). Ver «Arranque de aventura».
- `BagCapacity.compute(...)` (`ui/inventory/`): único punto de cálculo de capacidad de mochila.
- `AIScales` (`core/ai/ai_scales.gd`) lee `data/ai/ai_scales.json` por ruta con puntos (`get_value()`, `validate()`, `reload()`): umbrales de `hp_state` y de amenaza, condiciones visibles, reglas de etiquetas (`costly_cost_fraction`), tabla `effect_value`, `self_risk_factor`, las magnitudes con signo de las órdenes (`orders`, obligatorias y validadas; IA-3a) y, desde IA-2a, `reference_damage_default`, `threat_level_value` y `vulnerability` (valores y listas de condiciones); valores provisionales hasta IA-5. `CombatTags` (`core/combat/combat_tags.gd`): constantes de etiquetas, estados, amenaza y bando (`SIDE_ALLY`/`SIDE_ENEMY`).
- Contratos de la IA de combate (`core/ai/`, IA-1a): ver «Contratos de la IA de combate». Telemetría de combate (`core/ai/combat_telemetry.gd` y `combat_telemetry_header.gd`, IA-1b): ver «Telemetría de combate». Decisión de objetivo y gestión de fallos (IA-1c): ver «Decisión de objetivo y gestión de fallos». Órdenes de companion (`core/ai/combat_orders.gd`, IA-3a): ver «Órdenes de companion».
- `GameSettings` (`ui/options/game_settings.gd`, `RefCounted` estático, sin autoload): lee, escribe y aplica `user://settings.cfg`, sección `[options]`: `language` (`"es"`/`"en"`), `fullscreen` (bool), `music_volume` y `sfx_volume` (0..1). Sin fichero no toca nada (arranque por defecto). Los volúmenes solo se aplican si existen los buses `Music`/`SFX` (hoy no existen: no hay audio diseñado). `apply_saved()` lo llama `MainMenuViewModel._ready()`; el resto lo usa `OptionsViewModel`, único sitio que toca `AudioServer`, `DisplayServer` y `TranslationServer`.
---

## GameLoop — estados y fases de turno

Transiciones válidas de `GameState`:
```
MENU               → EXPLORATION, CHARACTER_CREATION, NARRATIVE_SCENE
CHARACTER_CREATION → EXPLORATION, MENU
EXPLORATION        → DIALOGUE, SHOP, NARRATIVE_SCENE, COMBAT_ACTIVE, PAUSE, SAVE_TRANSITION
DIALOGUE           → EXPLORATION, COMBAT_ACTIVE
SHOP               → EXPLORATION
NARRATIVE_SCENE    → EXPLORATION, COMBAT_ACTIVE
COMBAT_ACTIVE      → VICTORY, DEFEAT, EXPLORATION
VICTORY            → EXPLORATION, NARRATIVE_SCENE
DEFEAT             → EXPLORATION, MENU
```
Una transición nueva debe comprobarse contra `VALID_STATE_TRANSITIONS`; una inválida solo emite `push_warning` y es fácil de perder. `DEFEAT` nunca va directo a `CHARACTER_CREATION`.

Fases de turno de combate:
```
ROUND_START → PLAYER_TURN_START → PLAYER_ACTION_SELECT → PLAYER_ACTION_RESOLVE
→ COMPANION_ACTION_RESOLVE (uno por companion activo)
→ ENEMY_TURN_START → ENEMY_ACTION_RESOLVE (uno por enemigo)
→ TURN_END → ROUND_END → ROUND_START
```

Con el protagonista caído, `PLAYER_TURN_START` pasa a `PLAYER_INCAPACITATED` (no hay selección del jugador) y de ahí a companions o enemigos. `turn_phase_changed` no es fiable en ese momento: la fase se consulta con `GameLoop.get_current_phase()`.

- La iniciativa se calcula una sola vez (`_calculate_initiative()`, solo desde `start_combat()`) y se desempata por id (orden determinista). Los companions actúan después del jugador y antes de los enemigos; un companion incapacitado permanece en `turn_order` y `CompanionAI` salta su turno.
- **Reloj del combate (IA-0b):** `_transition_game_state()` es el único punto que suspende y reanuda la regeneración continua de `Resources` al entrar y salir de `COMBAT_ACTIVE` (cubre victoria, derrota, huida y cualquier cambio directo). `_apply_round_regen()` se llama al empezar cada ronda salvo la primera, tras el log «Round N started» y antes de `round_started`, y solo a participantes con PV > 0; imprime `🔋 Ronda N: <id> recupera {…}` solo si se añadió algo. `presentation_time_scale` (1.0 por defecto, 0 anula las pausas; cada espera dura entonces un frame) y `presentation_delay()` escalan las esperas de `GameLoop` (`enemy_turn_delay`, `companion_turn_delay`, `ROUND_END_PAUSE`) y las de `EnemyAI`/`CompanionAI`. `EnemyAI` y `CompanionAI` solo piden candidatas de `Combat`, que ya excluyen lo impagable.
- **Fin del combate (IA-4c):** el desenlace se decide solo en `_evaluate_outcome()` (reglas puras en `CombatResult`), con prioridad `escaped` > `victory` > `defeat`. Victoria: ningún enemigo activo (muertos o huidos). **Último aliento:** el jugador a 0 PV no termina el combate mientras algún companion siga en pie; si ganan, se levanta con 1 PV antes de construir el resultado (`player_rescued_by_companions`). Derrota: jugador a 0 PV y ningún companion en pie. `_check_combat_conditions()` se llama al cerrar acciones y turnos y dentro de `character_died`, es decir, a veces a mitad de una acción. `_player_downed_announced` evita repetir `player_incapacitated` y `flag.player_downed`.
- **Peticiones de acción:** todo productor (`PlayerCombatController`, `HUD`, `EnemyAI`, `CompanionAI`) emite `EventBus.combat_action_requested` con un `request_id` de `Combat.next_request_id()`; `GameLoop` filtra por fase, lo reenvía a `Combat` y descarta las respuestas cuyo `request_id` no es el de la petición en curso (una respuesta sin id se acepta). `combat_action_failed(actor_id, reason, request_id)` lo escucha `GameLoop`: ante un fallo del jugador la fase vuelve a `PLAYER_ACTION_SELECT` (transición permitida). Ante un fallo de un no jugador `GameLoop` no avanza el turno: el gestor es la IA (`AIActionRequester`, desde IA-1c), que reintenta, usa una reserva o cierra con `combat_action_completed {skipped}`.
- `start_combat(enemy_ids, encounter = null, victory_scene_id = "")` acepta como origen `EXPLORATION`, `DIALOGUE`, `MENU` y `NARRATIVE_SCENE` (guard propio; transiciona con `_transition_game_state()`, sin pasar por `request_state_change()`).
- **Escena de victoria:** `victory_scene_id` vive en `GameLoop._pending_victory_scene_id` (no en el encuentro, que puede ser `null` y se limpia en `end_combat()`). `consume_pending_victory_scene()` lo devuelve y vacía; `end_combat()` lo descarta tras emitir `combat_ended`, para que no se fugue al combate siguiente.
- `_transition_to_phase()` devuelve `bool`; `_end_turn()`/`_end_round()` abortan si la transición es rechazada. `_on_combat_action_completed()` compara `result["actor"]` con `_current_acting_entity`.
- `_start_player_turn()` sale si el combate terminó dentro de `player_turn_started` (la huida se resuelve ahí). Con el protagonista caído, también por el tick de ese mismo turno, `_skip_downed_player_turn()` pasa a companions o enemigos: no actúa ni huye.
- **Muerte durante un turno (IA-4c):** `_on_character_died()` retira al muerto y corrige `current_turn_index` o `_companion_turn_index` si era quien actuaba (muerte por tick), para no saltar al siguiente.
- **Huida individual (IA-0c):** `GameLoop` escucha `enemy_fled`, anota al huido en `_pending_fled` y lo retira de `participants` y `turn_order` al cerrar la acción en curso (`_retire_fled()`, tras `Enemy action completed`), corrigiendo `current_turn_index` para no saltar al siguiente enemigo, y reevalúa la victoria (un `FLED` cuenta como inactivo; no suelta botín). `_pending_fled` se vacía al empezar y acabar el combate. La huida del jugador la resuelve `EscapeModule` (umbral `20 + 10 × enemigos` de estamina) y `Combat` la comunica con `GameLoop.register_player_escape()`, que devuelve `false` fuera de combate o con el protagonista caído. Desde IA-4a los enemigos huyen solo por moral rota.
- `GameLoop.enter_post_load_state()` decide tras cargar entre `enter_narrative_scene(scene_id)` y `enter_exploration()`.
### Encuentros de combate (`CombatEncounterDefinition`, opcional)
- **Moral:** no hay moral de grupo ni campo de moral en el encuentro (se retiraron en IA-4a); la moral es individual (ver «Moral y huida»).
- **Refuerzos cronometrados:** `reinforcement_trigger` / `reinforcement_delay_rounds` (disparables con `GameLoop.trigger_combat_event()`); `reinforcement_definition_id` es un único id (un refuerzo no admite tipos mixtos).
- **Sorpresa:** `surprise_favors` (`"party"`/`"enemies"`) y `surprise_vulnerable_pct`. No toca `turn_order`: el bando sorprendido recibe el buff `staggered` y, opcionalmente, `vulnerable` (`turns_left` 2 si perjudica a jugador/companions, 1 si perjudica a enemigos). Lógica en `_apply_surprise()`, llamada desde `start_combat()` y `configure_active_encounter()` (necesaria cuando el combate ya está en marcha).
- **Fondo:** `background_path`; lo carga `CombatArenaViewModel` con `call_deferred()` desde `GameLoop.get_current_encounter()`. Un encuentro sustituido a mitad de combate no actualiza el fondo.
---

## SceneOrchestrator

- Escucha `game_state_changed` y nunca modifica `GameState`. Los overlays se instancian y destruyen en cada apertura (`queue_free`). Tiene un **único `_current_overlay`** (no una pila).
- **Combate:** carga aditiva (la escena de exploración sigue viva debajo). `SCENE_COMBAT` = `combat_production_scene.tscn` (sin UI: IA + `PlayerCombatController`) y `OVERLAY_COMBAT_HUD` = `combat_arena_panel.tscn`; ambas se instancian en `_handle_combat()`. Fuga conocida: no guarda referencia a `SCENE_COMBAT` ni la libera (mitigado: `combat_production_scene.gd` se libera sola en `combat_ended`). `combat_test.tscn`/`combat_hud.tscn` siguen como escena de test independiente.
- **Exploración:** `SCENE_EXPLORATION` = `scenes/exploration/interactive_map/exploration_interactive_map.tscn`, que carga `telmori_village` (para pruebas se cambia `interactive_scene_id` a `poi_test_map`). `_ensure_exploration_scene_instantiated()` la crea si no existe (tanto desde `_handle_exploration()` como desde `_handle_narrative_scene()`) y fuerza `name = "ExplorationScene"`, así que el nombre del nodo raíz del `.tscn` es libre. Al ejecutar una escena de exploración suelta con F6, su raíz debe llamarse `"ExplorationScene"`.
- **Narrativa:** `_handle_narrative_scene(scene_id)` = `_hide_current_overlay()` → `_show_overlay(OVERLAY_NARRATIVE_SCENE)` → `open(scene_id)`. El `scene_id` llega por `_pending_context`. Cierre por `EventBus.narrative_scene_closed` → `enter_exploration()`.
- **Victoria con escena:** `_on_combat_ended` abre la escena de victoria pendiente; si el id no existe, `push_error` y vuelve a `EXPLORATION`. No repite `enter_exploration()` tras una huida (`end_combat("escaped")` ya transiciona).
- **Tienda:** el evento `shop_opened` se emite antes de que exista el overlay; se resuelve con `show_shop_direct()` y un snapshot de `Economy`.
- **Character Creation:** usa `_show_overlay()` como el resto (instanciarla a mano la deja huérfana de `_current_overlay`).
- **Inventario/Party/Árbol/Menú:** `open_inventory()`, `open_party()`, `open_skill_tree()` y `open_player_menu()` conectan `closed` a `_on_overlay_closed(overlay)` y, con un overlay abierto, delegan en `_handle_overlay_toggle(scene_path)` (constante `LIGHT_OVERLAY_SCENES`): el propio overlay se cierra, otro ligero se ignora y cualquier otro se cierra como antes. El overlay abierto se identifica por `_current_overlay.scene_file_path`. `open_loadout()` y `close_skill_tree()` no tienen llamadores (comentarios actualizados en el Spike 24; pendientes de retirar). Los tres (`open_inventory/party/player_menu`) permiten `EXPLORATION` y `NARRATIVE_SCENE`, pero en narrativa bloquean la ruta de `_current_overlay` (lo resuelve el panel narrativo como sub-overlay).
- `_on_dialogue_ended()` solo actúa en `GameState.DIALOGUE`.
- **Game Over:** `_show_game_over()` guarda `_game_over_ui` y no lo instancia dos veces.
- **Menú principal:** `_handle_main_menu()` libera `GameOverUI`, `CombatHud`, `CombatScene` y `ExplorationScene` y lanza `_run_session_reset()`.
---

## Reinicio de sesión (`core/session/`)

Al entrar en `MENU`, `SceneOrchestrator` libera las escenas de la partida, espera un frame, comprueba que el estado sigue en `MENU`/`CHARACTER_CREATION` y llama a `SessionReset.apply()`, que ejecuta con orden fijo y solo APIs públicas: `Dialogue.reset()`, `Combat.clear_buffs()`, `Party.leave_party()` de cada miembro, baja de todas las entidades de `Characters.get_registered_entities()` con `EntityLifecycle.unregister_everywhere()` (Characters → Resources → Skills → Equipment → Inventory, idempotente; también la usa `PartyManager`), `Narrative.clear_all()`, `Checkpoints.reset()`, `Economy.reset_session()`.

- Pasar por `MENU` por sí solo no limpia nada: lo hace el orquestador + `SessionReset`.
- La carga **sobrescribe, no borra**: para que cargar equivalga a un arranque en frío, el reinicio debe haber ocurrido antes.
- Limitación: una entidad registrada solo en `Skills`/`Resources` y no en `Characters` no la vería el reinicio.
- Game Over: `GameOverViewModel` (una intención, `request_return_to_menu()`; `opened` reabre el botón si `GameLoop` no llega a `MENU`); la View (`GameOverUI`, capa 100) usa un `TitleBackdrop` opaco que bloquea clics, consume todo el input y no conoce sistemas de `core`. La libera el orquestador al entrar en `MENU`.
---

## Guardado

- `save_game` rechaza guardar con `GameLoop.is_in_combat()` (`save_failed` con `IN_COMBAT`).
- `SaveManager`/`SaveData`, `SAVE_VERSION = 7`. Migraciones: v6 rellena `current_narrative_scene_id`; v7 cambia `strategy` (entero) de cada companion por `default_order` (texto) con `CombatOrders.from_legacy_strategy()`. Guarda personaje (`definition_id`, `character_name`, `attributes`), recursos, skills, inventario, equipo, party y `narrative_state` (flags, variables, eventos completados, checkpoints, `current_narrative_scene_id`). Al cargar un companion, una orden desconocida es `free` (con aviso) y una clave ausente, la de su definición.
- **Solo se guarda eligiendo una opción de diálogo con `DialogueOptionDefinition.triggers_save`** (NPCs savepoint concretos, p. ej. el sheriff; `DialogueSystem.select_option()` llama a `SaveManager.save_game()`). F5 está retirado. «Cargar Partida» desde el menú resume en la escena narrativa guardada vía `get_pending_narrative_scene_id()`. F9 (quickload en sesión activa) **no es operativo** y no se vuelve a tratar.
- `_restore_state()` restaura primero `CharacterSystem` (puede bootstrapear la entidad por `definition_id`) y registra en frío en `ResourceSystem`/`SkillSystem` si falta (`has_entity()`); `EquipmentManager` e `InventorySystem` se auto-registran en su `load_save_state()` (el aviso «Entity not registered for load» es inofensivo). `SkillSystem.load_save_state()` recrea las skills aprendidas en runtime.
- `_collect_player_state()` guarda sin la clave `position` si no hay nodo `Player` (`position` es dato vestigial). `SaveSystem._find_player()` busca bajo `"ExplorationScene"`.
- `SaveFeedbackUI` escucha `save_completed`/`save_failed`.
- Las opciones del jugador (idioma, pantalla completa, volúmenes) **no** van en el guardado de partida: viven en `user://settings.cfg` (`GameSettings`).
- `playtime_seconds` suma desde que arranca el proceso (también en el menú) y no se reinicia en una partida nueva; solo se sustituye al cargar. Por eso no es fiable para mostrarlo (pendiente de core).
- Un guardado dentro de una cadena que entrega recompensas permitiría cobrar dos veces: por eso el hub del sheriff no ofrece guardado en la etapa de recompensa.
---

## Escenas de exploración y mapa interactivo

- **Convención de nombres:** `<tipo>_<identificador_semántico>.tscn`, nunca numeración secuencial. Scripts compartidos en la raíz de `scenes/<tipo>/`; cada zona en su subcarpeta. El orden de progresión debe vivir en datos, no en el nombre.
- **`ExplorationController.request_interaction(type, target_id, enemy_definitions := {})`** es el **único punto de routing** de interacciones (`dialogue` → `GameLoop.enter_dialogue`, `shop` → `enter_shop`, `combat` → registra enemigos y `start_combat`, `narrative_scene` → `enter_narrative_scene`). Tiene guard propio (`is_input_blocked()`); `enemy_definitions` llega como parámetro.
- **Motor de escenas interactivas** (`core/interactive_scenes/`): `InteractiveSceneDefinition` (`scene_id`, `image_path`, `hotspots`, `on_first_visit_*`) e `InteractiveHotspotDefinition` (`hotspot_id`, `map_position` normalizada 0–1, `icon_path`, `label_key`, `interaction_type`, `target_id`, `enemy_ids_override`, `enemy_definitions`, `required_flags`, `blocked_flags`). `item` no es tipo válido. `validate()` marca error por tipo inválido, `label_key`/target vacío o `hotspot_id` duplicado; warning por posición fuera de 0–1 o icono inexistente. Visibilidad declarativa, recalculada al cargar y en cada `game_state_changed → EXPLORATION` (un flag puesto sin cambio de estado no refresca hasta la siguiente vuelta a `EXPLORATION`). Flujo: View → `InteractiveSceneViewModel.activate_hotspot()` → `hotspot_activated` → escena raíz → `request_interaction()`.
- **`on_first_visit`:** acción de una sola vez al entrar (`request_first_visit()`, llamada con `call_deferred`); el pueblo abre así `telmori_village_arrival` (`flag.telmori_village_visited`).
- **El pueblo de Los Telmori** es un hub (`telmori_village.json`: 11 hotspots en 4 posiciones —sheriff, herrería, taberna, salida— mutuamente excluyentes por flags según la etapa). Las etapas se gobiernan con `flag.telmori_sheriff_briefed` → `ambush_won` → `tracked_to_lair` → `lair_cleared` → `adventure_completed`. Un flag solo demuestra que se GANÓ si lo pone una escena que solo se alcanza al ganar.
- **`Interactable` es vestigial:** ningún consumidor en el camino jugable; su camino físico nunca se validó y no se va a validar. `exploration_tutorial`, `exploration_test` y `exploration_telmori_village` están obsoletas (candidatas a borrar).
- **Input de exploración:** `ExplorationController._unhandled_input()` gestiona `interact`, `open_inventory`, `open_party`, `open_player_menu`. `ExplorationHUD` comprueba también `GameLoop.is_input_blocked()`. Con el menú del jugador visible, su `_input` consume antes las teclas de apertura (ver `athelia_ui_architecture.md`, «Contextos de apertura»). El nodo `Player` real usa `PlayerExploration`; `player.gd` es código muerto (limpieza bloqueada por `test/test_shop_ui.gd`).
- **Atajo de desarrollo F2** (keycode crudo, solo `OS.is_debug_build()`): lee `user://debug_shortcut.json` en cada pulsación (no la raíz del proyecto; en Windows `%APPDATA%\Godot\app_userdata\<proyecto>\`), aplica `Narrative.set_flag()` por cada entrada de `"flags"` y `Characters.set_skill_value("player", id, valor)` por cada `"skills"`. Se comprueba antes de `is_input_blocked()`; es mutación en memoria, nunca toca `SaveManager`.
---

## Menú principal, carga y Character Creation

- **Menú principal:** Main Scene (`MainMenuScreen`, `CanvasLayer`). Estados del ViewModel: `HIDDEN → MAIN ↔ OPTIONS / CREDITS / CONFIRM_QUIT / TRANSITIONING → HIDDEN`. Escucha `game_state_changed` (ver `athelia_ui_architecture.md`). Si `GameLoop` rechaza la transición de Nueva/Cargar partida (su estado no cambia), vuelve a `MAIN` (`_recover_if_transition_rejected()`, Spike 24). Su `_ready()` aplica las opciones guardadas (`GameSettings.apply_saved()`). «Cargar partida» muestra la fecha del guardado (`save_info.timestamp`, ISO local, troceada en el ViewModel); no muestra el tiempo jugado. Las opciones (idioma, pantalla completa, volúmenes) las gestiona `OptionsPanel` + `OptionsViewModel`, reutilizable fuera del menú. Solo en compilaciones de depuración (`OptionsViewModel.combat_logs_available`), un botón abre la carpeta de logs de combate (intención `request_open_combat_logs()`; la View no referencia `CombatTelemetry`). El proyecto arranca en pantalla completa (`window/size/mode=3`) salvo que `settings.cfg` diga otra cosa.
- **LoadingScreen:** carga asíncrona con barra; implementada y sin conectar al orquestador.
- **Character Creation:** MVVM. **6 atributos** (no 7 de RuneQuest): `strength, dexterity, constitution, intelligence, wisdom, charisma`. Roll-and-assign: 3D6 (STR/DEX/CHA), 2D6+6 (CON/INT/WIS), 1 reroll. Estados: `ROLLING → ASSIGNING → NAMING → SUMMARY → TRANSITIONING`. Usa `data/characters/player_new.tres` (no `player_base.tres`, plantilla de test). `_create_player_entity()` registra en `Characters`, `Resources`, `Skills`, `Equipment` e `Inventory`; `Resources.register_entity()` debe preceder a `set_base_attribute()` (este dispara `ModifierApplicator` de forma síncrona). El kit de skills se lee de `definition.skills`, nunca de una lista duplicada. Usa `skills.has_entity("player")`.
## Arranque de aventura

`AdventureStarter.apply(DEFAULT_ADVENTURE_ID)` se llama una sola vez desde `CharacterCreationViewModel.request_confirm_character()`, tras `_create_player_entity()`: lee `data/adventures/<id>.json` (`schema_version`, `companions`, `starting_gear` por entidad), une companions (`Party.join_party`) y da y equipa el kit (`Inventory.add_item` + `Equipment.equip_item`). **No es idempotente a propósito** (`add_item` suma).

---

## Skills — dos accesores de valores

- **`CharacterState.skill_values`** (`Characters.get_skill_value()`/`list_known_skills()`): se inicializa desde `CharacterDefinition.starting_skill_values`. Es lo que leen combate y tiradas narrativas. `Characters.get_skill_value()` devuelve 0 para una skill fuera del kit; `list_known_skills()` devuelve las claves de `starting_skill_values`, **no** el kit `skills` (una skill del kit sin valor no aparece, como las dos de Mira de IA-0d).
- **`SkillSystem._entity_skills`** (`Skills.get_skill_instance()`/`register_entity_skills()`): registro separado de un solo uso (`if _entity_skills.has(entity_id): return`), usado para desbloqueo y progresión.
Si una skill aparece en `list_known_skills()` pero no está en `register_entity_skills()`, el síntoma es un aviso «Skill not found for entity» al terminar combate. Jugador y companions deben pasar `definition.skills` explícitamente (nunca una lista propia ni el array vacío, que registra el catálogo entero).

**Skills fuera del kit:** `Skills.learn_skill(entity_id, skill_id)` crea la instancia si falta y la desbloquea con `unlock_skill()` (se siguen comprobando `prerequisite_requirements`; si falla, retira la instancia). El valor inicial lo fija `ItemCharacterBridge`: clave opcional `initial_value` en `learning_data`, por defecto `base_success_rate`, solo si la entidad no tenía ya un valor > 0. Curtido (`skill.exploration.tanning`) es el primer caso real.

## ItemCharacterBridge

Target de un modificador: `tipo.id` (`resource.health` → valor **actual**, no el máximo; `attribute.strength` → atributo **base**; `skill.exploration.lockpick` → valor de skill, el id puede contener puntos). Operaciones: `add`, `mul`, `override`.

- `EQUIPMENT` delega a `Equipment.toggle_equipment()` (camino del jugador desde la UI). Para equipar por código, `Equipment.equip_item(entity_id, item_id)` es directo y no exige el ítem en el inventario. El puente emite `item_use_success` también al equipar.
- **Libros de aprendizaje** (`learning_data`: `skill_id`, `source_level`, `source_type`, `initial_value` opcional): si la entidad tiene la skill, crea una `LearningSession` y delega en `SkillProgression` (tirada de mejora); si no, la primera lectura la enseña (`learn_skill()` + valor inicial, sin tirada). `_apply_learning()` devuelve `bool`: si no se aplicó (`invalid_session`, `skill_locked`, `no_progression`, prerrequisitos) el ítem **no se consume** (`item_use_failed`); una tirada de mejora fallida sí lo consume, y `challenge_too_low` también.
- `ItemDefinition.item_type` es un enum cerrado: `CONSUMABLE`/`EQUIPMENT`/`MISC` (el botín/trofeo sin mecánica es `MISC`).
---

## Motor narrativo (`core/narrative_scenes/` + `ui/narrative_scene/`)

MVVM estándar (ver `athelia_ui_architecture.md` para la pantalla). Estados del ViewModel: `HIDDEN → SHOWING ↔ WAITING_ROLL → TRANSITIONING → HIDDEN` (`WAITING_ROLL` reservado, no se emite). Sin sistema runtime propio: el progreso de una escena vive en `NarrativeSceneViewModel`.

**Contrato de datos** (`NarrativeSceneDefinition` → `NarrativeSceneOption` → `NarrativeSceneOutcome`, cada uno un `Resource` en fichero propio). Una opción sin `skill_id` resuelve por `outcome_default`; con `skill_id` tira contra `Characters.get_skill_value(entity_id, skill_id) + roll_modifier` y el grado decide el outcome, con fallback fumble→failure, special→success, critical→success.

**Esquema JSON real:**
- Escena: `scene_id`, `image_path` (validado al cargar con `push_warning`), `text_key`, `options[]`.
- Opción: `option_id`, `text_key`, `skill_id`, `roll_modifier`, `challenge_level` (0 = sin progresión; >0 engancha a `SkillProgression` con `SourceType.NARRATIVE`, solo en éxito), `required_successes`/`retry_policy` (`"immediate"`/`"blocked"`; una pifia siempre transiciona), `group_aggregate` (`""`/`"worst"`/`"best"`). El contador de racha vive en el ViewModel. La oposición se codifica en `roll_modifier`, sin tabla de resistencia. Ramas planas: `outcome_failure`/`outcome_success`/`outcome_special`/`outcome_critical` (sin `outcome_fumble`).
- Outcome: `next_scene_id`, `flag_to_set` (un único flag, prefijo `flag.`; solo activa), `combat_enemy_ids` (presentes al inicio), `combat_enemy_definitions` (`entity_id → definition_id` de todo lo que hay que registrar, inicial o de refuerzo), `combat_encounter` (diccionario **inline** con las claves de `CombatEncounterDefinition`, nunca una ruta a `.tres`), `combat_victory_scene_id`, `dialogue_id`, `grant_item_*`, `take_item_*`, `grant_resource_*`.
**Orden de `_apply_outcome()`:** flag → otorgar ítem → quitar ítem → otorgar recurso → si hay `dialogue_id`, abrir diálogo y **retorno temprano** (los `grant_*` ya se aplicaron) → si hay combate, registrar enemigos (`_register_combat_enemies()`) y avisar a `CombatLootSpawner` antes de `start_combat()` → `next_scene_id`. Todo `grant_*` deja una línea de log.

- **`grant_item_*`**: `Inventory.add_item()`, `grant_item_target` por defecto `"player"`.
- **`take_item_*`**: `Equipment.unequip_item()` y luego `Inventory.remove_item()`; si la entidad no lo tiene no es error; busca el ítem primero en `take_item_target` (`"player"` por defecto) y, si no lo tiene, en el resto de la party (`_take_item_from_party()`), desequipando y retirando donde lo encuentre (Spike 19b).
- **`grant_resource_*`**: `Resources.add_resource()`; un recurso por outcome.
- **`dialogue_id`**: abre `DialoguePanel` como sub-overlay llamando a `Dialogue.start_dialogue()`, sin transición de `GameState`. `next_scene_id` pasa a significar «escena a la que avanzar al cerrar el diálogo» (`resume_after_dialogue()`). El diálogo solo conversa: las entregas van en el outcome que lo abre, antes del diálogo.
- **`combat_victory_scene_id`**: se pasa a `start_combat()`; al ganar se abre esa escena en vez de volver a `EXPLORATION`. Huir devuelve al pueblo.
- **Registro de enemigos:** `NarrativeSceneViewModel` y `ExplorationController` pre-registran `Characters`/`Resources` para enemigos pero **nunca `Skills`**; `combat_production_scene.gd` registra todo lo demás de cada refuerzo (`Resources.register_entity(enemy_id)` sin lista, tres recursos) y las Skills con guard idempotente para el roster inicial y los refuerzos, leyendo el kit de `CharacterDefinition.skills` (`_get_enemy_kit()`; sin definición o sin skills cae a `basic_attack` con un aviso).
- **Retorno desde combate:** hoy se hace con `combat_victory_scene_id` (encadenado directo). El patrón antiguo (spawnear un `Interactable` tras `combat_ended`) está obsoleto.
**Datos por aventura:** personajes e ítems propios en subcarpeta de la aventura (`data/characters/telmori/`, `data/items/telmori/`), salvo ítems de arma con ranura, que se agrupan por tipo (`data/items/weapons/<slot>/`). Localización en un CSV propio por aventura (`_telmori.csv`). Los diálogos llevan prefijo `dlg_` (un diálogo y una escena con el mismo nombre en carpetas distintas se pisan al copiar).

---

## Diálogo

- `DialogueNodeDefinition.mood` (por nodo, por defecto `"neutral"`); `DialogueDefinition.portrait_folder` y `background_id` (opcionales, con respaldo: vacíos, el comportamiento es el anterior). Fondo: `res://data/dialogue/backgrounds/<portrait_folder>/<background_id>.png`, con respaldo al genérico de la aventura.
- `EventBus.dialogue_node_shown` lleva 7 argumentos (`portrait_id`, `mood`, `portrait_folder`, `background_id`, …). GDScript descarta los de más si el callback acepta menos.
- `DialogueOptionDefinition.triggers_save` (ver «Guardado»). Los eventos narrativos se disparan desde `narrative_events` de la opción, no desde el `trigger_type: DIALOGUE_END` del evento (no hay código que consuma `dialogue_ended` para eso).
- `DialogueRegistry._load_option_from_dict()` asigna campo a campo: un campo nuevo en el JSON no se lee solo.
---

## Combate — entrada y arena

Los nombres de acción del InputMap de combate (`_unhandled_input`, no `_input`, para no perder prioridad frente a nodos de escenas aditivas):

| Action | Tecla | Skill |
|---|---|---|
| `combat_attack_1` | 1 | `skill.attack.light` |
| `combat_attack_2` | 2 | `skill.attack.heavy` |
| `combat_attack_3` | 3 | `skill.attack.stunning_blow` |
| `combat_dodge` | Q | `skill.combat.dodge` |
| `combat_defense` | E | `skill.combat.defend` |
| `combat_scape` | R | `skill.combat.flee` (el nombre real es `scape`, no `escape`) |
| `cycle_target` | Tab | — |
| `combat_cycle_order` | T | — (orden siguiente de Mira; la atiende `CombatOrderSelector`) |

Limitación: tras pulsar un botón de la barra de acciones, este conserva el foco y Tab navega entre botones en vez de cambiar de objetivo.

- `PlayerCombatController` (grupo `"player_combat_controller"`) es el **único dueño del targeting** (auto-target en `_on_combat_started()`, ciclado con Tab; la lista excluye a los `FLED` con `Combat.is_fled()` y se reasigna al morir o huir el objetivo actual, por `character_died` y `enemy_fled`) y del despacho de `combat_action_requested` (`request_skill()`), tras comprobar `Skills.has_skill` y `Skills.can_use` (una skill no registrada se frena sin cambiar de fase). El HUD (`combat_hud.gd`) emite la señal directamente.
- El menú del jugador son **8 slots** (3 ataque + esquiva + defensa + huida + 2 consumibles); el `LoadoutState` del jugador debe asignarse desde la pantalla de Loadout (esquiva y defensa se asignan allí; **huida es fija** y no se asigna), o los botones salen sin nombre. Con el loadout actual el HUD muestra vacíos los slots de defensa y huida: `skill.combat.defend`/`flee` no tienen `.tres` y el controlador resuelve `combat_defense`/`combat_scape` por id hardcodeado (pendiente de replantear con el combate).
- **HUD de combate (`CombatHudViewModel`, IA-0b):** la disponibilidad y el cooldown de cada slot se leen de `Skills.can_use()`/`Skills.get_cooldown_remaining()` (en rondas durante el combate), y la vida y la estamina de `ResourceState` (`current` y `max_effective`, el tope real), no de `CharacterState` ni de `AttributeResolver`. Refresca los slots al cambiar la estamina y con `Skills.combat_cooldowns_ticked`; no depende de `EventBus.skill_used`. `Skills.has_skill` evita avisos por skills sin instancia.
- `CombatArenaViewModel` compone a `CombatHudViewModel` y se conecta a `Resources.resource_changed` directamente. `EnemyAI`/`CompanionAI` son `Node` sin dependencia de nodo padre (`enemy_ai.gd` se carga por ruta con `preload`, sin `class_name` activo); los instancia `combat_production_scene.gd`. `EnemyAI` (IA-2b) y `CompanionAI` (IA-3a) eligen skill y objetivo con `CombatAI`. La escena es además el único punto que fija y cambia la orden de un companion (ver «Órdenes de companion»). `EnemyCombatNode` ya no se usa en producción.
- **Arena ante la huida y registro (IA-4b):** `CombatArenaViewModel` escucha `enemy_fled` (marca `CombatTokenData.has_fled`, quita turno y objetivo, escribe la línea; ignora aliados, ids desconocidos y repetidos) y `enemy_morale_changed` (una línea por `SHAKEN`, `BROKEN` o vuelta a `STEADY`). La View oculta la ficha (`token.visible`) y su envoltorio conserva el hueco. Con `action == "self"` en `combat_action_completed` escribe la guardia (`defended`, que añade `Combat`) y lo recuperado, redondeado y solo si es mayor que 0. La moral solo se ve en el registro. Prueba: `test/ia4b_test.tscn` (33).
- **Tiradas y daño:** `SPECIAL` aplica `special_multiplier` (×1.2) vs crítico (×2); en progresión cuenta como éxito sin tick diferenciado. No hay modificador multiplicativo de combate (decisión explícita: sin caso de uso real).
- **Cuidado al extender enums:** un `match` sin rama `_:` y un array indexado por enum no avisan si el enum crece; hay que revisar todos sus consumidores.
- `combat_resolver.gd` fue eliminado (código muerto); en IA-0d se borraron también los cinco respaldos de combate (`combat_system_bak`, `defense_module_bak`, `enemy_ai_backup`, `player_combat_controller_bak`, `entity_animation_controller_bak`).
---

## Datos de combate (IA-0d)

- **Enemigos** (`data/characters/`: `enemy_base`, `telmori/telmori_warrior_base`, `warrior_weak`, `wolf_base`, `wolf_weak`): vida y estamina derivadas de la constitución (`con` 8 / 12 / 12 / 10 / 9; vida 40 / 60 / 60 / 50 / 45, estamina 28 / 45 / 40,5 / 35 / 31,5). Kits en `skills`: guerreros `basic_attack` + `heavy_attack` + `defend`; lobos `basic_attack` + `heavy_attack` + `recover`; `enemy_base` `basic_attack` + `defend` + `recover`; `skill.enemy.flee` en `enemy_base` y los dos guerreros (IA-4a); los lobos no. `heavy_attack` tiene el mismo valor de habilidad que `basic_attack` en cada definición.
- **Mira** (`data/characters/companions/companion_mira.tres`): kit de 9 skills, con dos ataques (`skill.attack.light` y, desde IA-3a, `skill.attack.heavy` con valor 60; el pesado cuesta 25 de 52,5 de estamina y es `costly`). `skill.companion.defend` y `skill.companion.recover` siguen sin entrada en `starting_skill_values`; cuentan como candidatas de `Combat` y como reserva de `AIActionRequester`. `dodge` no es candidata (deja una línea `ℹ️` por combate).
- **Skills nuevas** (`data/skills/enemy/`, claves en `skills.csv`): `skill.enemy.heavy_attack` (15 de estamina, cooldown 3, `DAMAGE` 0,6, `SINGLE_ENEMY`); `skill.companion.defend` (10 de estamina, cooldown 2, `SELF`, `BUFF damage_reduction` 50, 2 turnos desde IA-5c; el buff caduca al inicio del siguiente turno de Mira, así que cubre dos fases enemigas); `skill.companion.recover` (sin coste, cooldown 2, `SELF`, `RESTORE` de 20 de estamina). Costes y valores provisionales hasta IA-5.
- **`CharacterDefinition`:** `behavior_profile_id: StringName = &""` y `threat_hint: String = ""` (`""`/`low`/`medium`/`high`, con `push_warning` en `validate()` si es otro); copiados por `duplicate_definition()`; sin `from_dict` ni registry (se carga como `.tres`); desde IA-1a los dan los `.tres` de enemigo y de Mira (ver «Contratos de la IA de combate»). IA-4a añade `is_leader: bool = false`, copiado también. La definición es **compartida** por todas las entidades que la usan (`CharacterState` guarda la referencia).
- **`fireball`** cuesta solo 15 de estamina (sin `focus`).
- **Prueba automática:** `test/ia0d_test.tscn` (85 comprobaciones: máximos, registro, kits, campos, skills, candidatas por estamina, `dodge`, multi-objetivo por bando y `DefenseModule`).
---

## Contratos de la IA de combate (IA-1a)

Datos y contratos puros; la decisión de objetivo y la gestión de fallos que los usan son IA-1c (ver «Decisión de objetivo y gestión de fallos») y el evaluador, IA-2 (ver «Evaluador de acciones»). Spec en `docs/ia_combate_ia1_spec.md`, informe en `docs/ia_combate_ia1a_informe.md`.

- **`BehaviorProfile`** (`core/ai/behavior_profile.gd`, `Resource`): `id`, `weights` (seis consideraciones en los cuatro `.tres`; `beast` con `decision_flexibility` 5), `target_preference` (`weakest`/`most_dangerous`/`last_attacker`/`random`/`none`), `target_bonus`, `decision_flexibility`, `survival_threshold`/`survival_bonus`, `reference_damage`, `obedience`, `can_flee`, `morale` (diccionario con claves cerradas). `validate() -> Array[String]` comprueba rangos, claves cerradas y umbrales de moral `0 <= broken < shaken_enter < shaken_exit <= base`. Las listas cerradas viven en el código, no en `ai_scales.json`. `make_safe_default()` (sin preferencia, sin huida, sin moral; id `safe_default`).
- **`BehaviorProfileRegistry`** (estático): carga recursiva de `data/ai/profiles/`, rechaza lo inválido, el id distinto del nombre del fichero y los duplicados (`push_error`), e imprime una línea por perfil cargado. `get_profile(id)` entrega un **`duplicate(true)`**; id vacío o inexistente → perfil seguro con `push_warning` una vez por id. Perfiles base: `beast`, `bandit`, `soldier`, `coward` (valores provisionales; desde IA-5c `thresholds.broken` es 5 en el bandido y 40 en el soldado).
- **Asignación:** lobos → `beast`; `telmori_warrior_base` → `soldier`; `telmori_warrior_weak` y `enemy_base` → `bandit`; Mira y `companion_base` → `companion` (IA-3a); `coward` sin asignar. `threat_hint`: `wolf_base` medium, `wolf_weak` low, `warrior_base` high, `warrior_weak` low, `enemy_base` low (Mira, sin valor). `wolf_test.tres` tiene `beast` y `medium`. Perfil `companion`: pesos de `soldier`, sin preferencia de objetivo, `target_bonus` 0, flexibilidad 5, supervivencia 0,25 / 6, `obedience` 1,0, sin huida ni moral.
- **`CombatAIState`** (`RefCounted`, uno por combatiente de IA): perfil duplicado, `requested_profile_id`, `used_fallback`, la orden activa (`active_order`, en uso desde IA-3a; vacía en los enemigos) y la moral (`morale_value`, que empieza en `base`; `morale_state`; `processed_morale_events`; IA-4a). El jugador no tiene estado de IA.
- **`CombatAIContext`** (`RefCounted`, **uno por combate**): RNG de IA independiente del de combate (semilla fijable; `rng_seed_string()`, `rng_state_string()` y `restore_rng_state()` como **texto**, porque el estado de 64 bits no sobrevive a JSON), `pick_one()` (no consume RNG con una sola opción), el contador `decision_seq` (desde IA-1c) y los estados por combatiente (`register_entity()` idempotente; `set_order()`; `release()`). Lo crea `CombatProductionScene._ready()`, lo rellena `_register_ai_state()` (roster y refuerzos) y lo libera en `combat_ended`; imprime `IA-1a contexto de IA creado`, una línea `estado de IA` por combatiente y `contexto de IA liberado (N estados)`.
- **`CombatSnapshot.build(actor_id)`** (`core/ai/combat_snapshot.gd`): `Dictionary` **congelado en profundidad** y solo de tipos simples. De sí mismo, exacto (`hp_ratio`, `hp_state`, recursos, condiciones, último atacante); de los demás, aparente (`hp_state`, `threat`, condiciones visibles, `targetable`); `candidates` copia las de `Combat.get_candidates()`. Usa solo la API pública de `Combat`, `Resources` y `Characters`. `deep_freeze`, `is_deep_frozen` e `is_plain_data` son estáticos.
- **Prueba:** `test/ia1a_test.tscn` (159 comprobaciones).

---

## Telemetría de combate (IA-1b)

Solo escribe: **no decide ni cambia el combate**. Spec en `docs/ia_combate_ia1b_spec.md`, informe en `docs/ia_combate_ia1b_informe.md`; contrato general en `docs/ia_combate_spec_v1_7_1.md` §11.

- **`CombatTelemetry`** (`core/ai/combat_telemetry.gd`, `RefCounted`, uno por combate). `AI_VERSION = "0.6.0"` (0.5.0 desde IA-4a, 0.5.1 desde IA-5a y 0.6.0 desde IA-5c; historial en `docs/ai_changelog.md`). `static var enabled` (= `OS.is_debug_build()`), `log_dir` (`user://logs/combat`) y `git_command` (`"git"`) son los puntos de inyección de las pruebas. `begin(header) -> bool` crea el fichero `combat_<AAAAMMDD_HHMMSS>_<combat_id>.jsonl` (fecha formateada a mano; `combat_id` = `<unix_ms>-<4 hex>` con un `RandomNumberGenerator` propio, nunca el global ni el de IA), abre con `WRITE_READ` y escribe `combat_start`; devuelve `false` y se desactiva si algo falla. `end(result)` es idempotente (escribe `combat_end`, cierra y rota). `log_error(code, details)`, `log_event(event, payload)` (genérico, desde IA-1c) y `set_round(n)`. `_write_event()` pone el envoltorio (`event`, `event_seq`, `elapsed_ms`, `round`) **después** del contenido, para que este no lo pise; `flush()` tras cada línea; un fallo de escritura desactiva el logger con `push_warning`. Rotación a 50 por orden de nombre. `open_logs_folder()` usa `OS.shell_open`.
- **Serialización:** `sanitize()` (StringName → String, `NaN`/`INF` → `null`, enteros de más de 2^53 → texto, objetos → `null` o la ruta del recurso) antes de `JSON.stringify(x, "", true, true)`. Los hashes son SHA-256 (`HashingContext`) de la serialización canónica con los números normalizados a `float` (`1` y `1.0` dan el mismo hash); nunca `hash()`. `sha256_hex("")` devuelve una constante porque `HashingContext.update()` con datos vacíos da un ERROR.
- **Git:** `get_git_info()` consulta una vez por proceso y por `git_command` (3 comandos con `--no-optional-locks`: HEAD, estado y último commit de `core/ai`, `core/combat`, `data/ai`, `data/characters`, `data/skills`) y lo guarda en caché; sin git, sin repositorio o fuera del editor, los tres campos son `null` y se anota `git_unavailable`.
- **`CombatTelemetryHeader`** (`core/ai/combat_telemetry_header.gd`, estático): `build_config()` (escalas, perfiles y skills de combate), `collect_sides()` (`{"ally": [...], "enemy": [...]}` vía `Combat.get_combatant_ids()`), `build_scenario()`, `build_sides()`, `encounter_summary()` (`null` si no hay encuentro), `build_version()`, `build_start_payload()` y `build_end_payload()`. Usa solo API pública.
- **Eventos (1b):** `combat_start` (`combat_id`, `version`, `scene_id`/`adventure_id` `null`, `ai_seed` y `ai_rng_state` como texto, `combat_rng_seed` `null`, `sides` con `id`/`definition_id`/`profile_id`/`used_fallback`/`hp_state`, `mira_order` —la orden inicial; `null` sin companion con orden—, `encounter`, `config`), `error` (`profile_fallback`, `git_unavailable`, `telemetry_write_failed`) y `combat_end` (`outcome` crudo o `aborted`, `rounds`, `player_rescued`, `ai_rng_state` final, `reinforcements`, `statuses` con `id`/`side`/`status`/`hp_state`/condiciones; desde IA-4c `side`, `status` y `player_rescued` salen del resultado y van a `null` en `aborted`). El jugador informa su `definition_id` real (`player_new`); su `profile_id` y `used_fallback` van a `null`. Desde IA-1c se añaden `decision` y `action_result` (ver «Decisión de objetivo y gestión de fallos») y desde IA-3a `order_changed` (`companion_id`, `order_id`, `previous_order_id`) y el error `unknown_order`. IA-4a añade `morale_change` y `flee`. En Windows los ficheros están en `%APPDATA%\Godot\app_userdata\Athelia_Desa\logs\combat`.
- **Integración:** `CombatProductionScene` guarda `_telemetry`, `_last_round`, `_roster_ids` y `_reinforcements`; abre al final de `_ready()` (antes de `combat_started`, ya con los estados de IA registrados) y construye el payload de `combat_end` en `_on_combat_result_ready()` (antes de que `Combat` borre huidos y buffs) y cierra desde `_on_combat_ended()` (a través del registrador de IA-1c, de forma diferida) antes de `_release_ai_context()` y en `_exit_tree()` (`aborted`). `rounds` y los estados finales salen de lo guardado por la escena, porque `GameLoop` vacía `participants`, `turn_order` y la ronda antes de emitir `combat_ended`. Imprime `IA-1b telemetría abierta (<fichero>) preparada en … ms (git: … ms, …)` y `IA-1b telemetría cerrada (<outcome>, N rondas)`.
- **Coste (depuración):** ~11 ms de hashes y cabecera por combate, más ~305 ms de git en el primer combate de cada ejecución.
- **Prueba:** `test/ia1b_test.tscn` (41 comprobaciones; dos errores rojos del Depurador son esperados, los provoca el propio test).

---

## Decisión de objetivo y gestión de fallos (IA-1c)

Primera lógica de decisión real (IA-1c). Spec en `docs/ia_combate_ia1c_spec.md`, informe en `docs/ia_combate_ia1c_informe.md`.

- **`TargetPicker`** (`core/ai/target_picker.gd`, estático, puro): `pick(snapshot, profile, context, attack_action_id := "", fallback_draw := true)` → `{preference, preferred_id, chosen_id, valid_targets, tie, rng_state_before, rng_state_after}`. Los objetivos válidos salen de las candidatas ofensivas del snapshot (0 PV y `FLED` quedan fuera; con `attack_action_id` solo cuenta esa acción). `weakest` (menor `hp_state`), `most_dangerous` (mayor `threat`), `last_attacker` (el del snapshot si sigue siendo válido; si no, sin preferido), `random`, `none`. Sin preferido, uno válido con el RNG de IA (con `fallback_draw = false`, que usa `CombatAI`, `chosen_id` queda vacío y no hay sorteo). El RNG de IA solo se consume en empates reales y nunca con un único candidato. No aplica `target_bonus` ni `decision_flexibility` (son de IA-2).
- **`AIActionRequester`** (`core/ai/ai_action_requester.gd`, `RefCounted`, uno por IA): `setup(actor)`, `shutdown()`, `begin(seq, skill, target)`, `begin_fallback(seq, reason)`, `skip(reason, p_decision_seq := -1)`, `is_busy()`, `pending_request_id()`, `attempt()`, `decision_seq()`. Pide `Combat.next_request_id()`, guarda el id pendiente **antes** de emitir `combat_action_requested` (las señales son síncronas) y filtra `combat_action_failed`/`combat_action_completed` por actor y `request_id` (los ajenos se ignoran). STALE (`ON_COOLDOWN`, `INSUFFICIENT_RESOURCES`, `INVALID_TARGET`, `NO_TARGET`, `DISARMED`): re-decide y reintenta con `request_id` nuevo y el mismo `decision_seq`, `MAX_RETRIES = 2` (3 intentos). ERROR (`SKILL_NOT_FOUND`, `NO_DEFINITION`, `INTERNAL`) o reintentos agotados: una reserva (defensa, luego recuperar, orden canónico) y, si no hay o también falla, `skipped`. `skip()` emite `combat_action_completed {skipped: true, success: false, actor, request_id, reason, decision_seq}`. **Toda acción de IA acaba en exactamente un `combat_action_completed`.** Puntos de inyección de las pruebas: `emitter`, `redecider`, `reserve_provider`, `require_combat`.
- **`AIDecisionRunner`** (`core/ai/ai_decision_runner.gd`, `RefCounted`, uno por IA; IA-3a): parte común de `EnemyAI` y `CompanionAI`. `decide_and_act()` construye el snapshot, llama a `CombatAI.decide()` con el perfil y la orden activa del estado de IA y el preferido de la decisión en curso, imprime el bloque de consola, emite `ai_decision_made` y pide la skill por el requester (objetivo `""` en las `SELF`); sin nada elegido, `begin_fallback(seq, "no_candidates")`. Ante un STALE repite la decisión conservando el preferido. `skip_turn(reason)` emite un `decision` con `kind: "skip"` y cierra el turno. Sin `ai_context` (escenas de prueba) usa un contexto propio, sin orden.
- **`EnemyAI`** y **`CompanionAI`:** solo escuchan su turno, esperan la presentación y llaman al runner; un companion incapacitado usa `skip_turn("incapacitated")`. No quedan selectores heredados ni `kind: "legacy_selector"`.
- **`CombatTelemetryRecorder`** (`core/ai/combat_telemetry_recorder.gd`, `RefCounted`; lo crea y libera `CombatProductionScene` tras abrir la telemetría, solo si está activa): escucha `ai_decision_made`, `combat_action_started`, `combat_action_failed` y `combat_action_completed`, correlaciona por `request_id` y escribe con `log_event()`. Eventos: **`decision`** (escribe el diccionario recibido; el evaluador añade las claves de §11.3 —ver «Evaluador de acciones»— a `decision_seq`, `actor_id`, `profile_id`, `used_fallback`, `kind`, `preference`, `preferred_id`, `valid_targets`, `chosen`, `tie`, `rng_state_before/after` como texto, resumen del snapshot) y **`action_result`** (por intento: `request_id`, `decision_seq` —`null` en el jugador—, `attempt`, `status` `OK`/`STALE`/`ERROR`/`SKIPPED`, `reason_code`, datos del resultado y antes → después). `_on_failed` registra STALE/ERROR (y un evento `error`); `_on_completed` registra SKIPPED/OK e ignora el cierre de una petición ya fallida; `finish(recorder, telemetry, payload)` es estático y se llama diferido (`call_deferred`) porque, con un golpe letal, `combat_ended` llega antes que `completed`.
- **Señales nuevas en `EventBus`:** `ai_decision_made(decision)` y `combat_action_started`. Nada de esto altera el combate con la telemetría desactivada.
- **Propiedad del log:** como la IA reacciona dentro de la misma emisión, el OK de un reintento recuperado tiene `event_seq` menor que el STALE que lo causó; se correlaciona por `decision_seq`/`request_id`. Arreglo opcional (crear el registrador antes que las IA) sin hacer.
- **Prueba:** `test/ia1c_test.tscn` (71 comprobaciones: TargetPicker, Requester con combate simulado, telemetría y contratos; las líneas `pasa el turno (...)` del Output están provocadas).

---

## Evaluador de acciones (IA-2)

Puro; lo usan `EnemyAI` desde IA-2b y `CompanionAI` desde IA-3a. Informes en `docs/ia_combate_ia2a_informe.md`, `ia2b` e `ia3a`, spec en `docs/ia_combate_ia2_spec.md`.

- **`CombatAI`** (`core/ai/combat_ai.gd`, estático): `evaluate(snapshot, profile, preferred_id, order := {})` (`order` es la orden ya resuelta, no el id) → candidatas puntuadas en orden canónico; `pick(scored, flexibility, context)` → `{chosen, flexibility, eligibles (con peso y probabilidad), drew, roll, rng_state_before/after}`; `decide(snapshot, profile, context, previous_preferred_id := "", order_id := &"", morale_state := &"")` (`&""` = sin orden; el resultado añade `order_id`, `order_applicable`, `order_reason` y `order_value`) → los datos del evento `decision` de §11.3 (`morale_state` `null` hasta IA-4; `chosen` vacío sin candidatas), con `preferred_kept` (el anterior se conserva si sigue siendo válido, sin consumir RNG), `valid_targets` y `discarded` (recuperar o defender con `effect_estimate` ≤ 0, que no se puntúan). `format_decision(decision, header)` da el bloque de consola, gobernado por `static var verbose` (activado). `resolve_reference_damage()`, `get_warnings()`/`reset_warnings()`. No consulta `Combat`, no muta el snapshot, no usa el RNG global.
- **Puntuación:** `Σ peso · C + target_bonus + order_bonus + survival_bonus`. `C` en 0..1: `expected_damage` y `action_utility` = valor / `reference_damage` (del perfil; 0 → el global, 10); `resource_cost` = mayor cociente coste / recurso actual (recurso 0 o ausente del snapshot con coste → 1); `target_vulnerability` 1,0 con `incapacitated`, `staggered` o `kill_possible`, 0,5 con `disarmed`/`bleeding`/`weakened`/`vulnerable`/`resource_drain`; `threat_level` 0,33/0,66/1,0; `self_risk` = (1 − `hp_ratio`) × el mayor factor entre las etiquetas. Sin objetivo, vulnerabilidad y amenaza 0. `ally_in_danger` no entra; `order_bonus` es la magnitud de la orden × `obedience` en las candidatas marcadas y 0 en el resto (y sin orden). `target_bonus` una vez por candidata contra el preferido; `survival_bonus` con `hp_ratio` < umbral en `defense`/`recover`/`flee`.
- **Selección:** elegibles las que puntúan ≥ mejor − flexibilidad (tolerancia 1e-6), peso `puntuación − suelo + 1`; desempate por orden canónico; una sola elegible no consume RNG.
- **Datos que llegan en las candidatas:** una skill `SELF` trae `target_ids` vacío; `costs` es `{recurso: cantidad}`. Un valor no finito vale 0 (y `null` en los datos) y un `effect_estimate` negativo se corta a 0; cada aviso sale una vez por proceso.
- **Pruebas:** `test/ia2a_test.tscn` (63 comprobaciones; 4 advertencias `[CombatAI]` provocadas; el bloque F reproduce las candidatas reales de un guerrero y un lobo) y `test/ia2b_test.tscn` (32: descarte, preferido conservado, pesos de los `.tres`, consola, evento `decision` y contratos).

---

## Órdenes de companion (IA-3)

Informe en `docs/ia_combate_ia3a_informe.md`; contrato en `ia_combate_spec_v1_7_1.md` §8. Selector en combate: IA-3b (`docs/ia_combate_ia3b_informe.md`); Party y guardado: IA-3c (`docs/ia_combate_ia3c_informe.md`).

- **`CombatOrders`** (`core/ai/combat_orders.gd`, estático, puro, sin RNG): `ORDER_IDS` (`free`, `protect`, `attack_weakest`, `attack_dangerous`, `defensive`, `conserve`), `is_valid()`, `normalize()` (vacío → `free`; desconocido → `free` con un aviso), `from_legacy_strategy()` (única tabla de migración, con constantes `LEGACY_STRATEGY_*`), `name_key()`, `description_key()`, `get_scale()`, `resolve(order_id, snapshot, candidates)` y `matches()`. Una orden marca candidatas, nunca las añade ni las quita; en empates de «más débil»/«más peligroso» se marcan todos. Sin nada que marcar queda `applicable = false` con `reason` (`free`, `no_attacker`, `attacker_not_valid`, `no_targets`, `no_matching_candidates`).
- **Magnitudes** (`ai_scales.json`, `orders`; provisionales): `protect` 8, `attack_weakest` 6, `attack_dangerous` 6, `defensive` 6, `conserve` −5. Medidas en IA-5c (`docs/ia_combate_ia5c_informe.md`): `attack_dangerous` es la mejor (menos daño de los soldados), `conserve` ahorra estamina sin coste en victorias, `defensive` es aceptable con `companion.defend` de 2 turnos, y `protect` solo bonifica el último atacante del protagonista (objetivo que rota) y no protege: con +20 las victorias de la cadena bajan del 79 % al 70 %.
- **Orden inicial:** `CombatProductionScene` la lee de `Party.get_default_order()` al crear la IA del companion; **no emite `mira_order_changed`**. La orden de combate no persiste ni modifica la de `Party`.
- **Cambio:** `EventBus.mira_order_requested(companion_id, order_id)`. La escena exige companion del combate, no incapacitado, y fase `PLAYER_ACTION_SELECT`; si cambia, `set_order()`, evento `order_changed` y `EventBus.mira_order_changed(companion_id, order_id)`. Los rechazos y las repeticiones solo se imprimen. Con el protagonista caído se mantiene la última orden.
- **Host de órdenes (IA-3b):** la escena de combate entra en el grupo `CombatOrders.HOST_GROUP` y ofrece `get_order_companion_id()`, `get_active_order(id)` y `get_order_lock(id)` (`""`, `LOCK_NOT_YOUR_TURN`, `LOCK_PLAYER_DOWN`, `LOCK_COMPANION_DOWN`). La interfaz no deduce el bloqueo por su cuenta.
- **Selector (IA-3b):** bajo la ficha del companion; botón con la orden activa, lista lateral y tecla T (`combat_cycle_order`). Avisa «sin efecto» a partir de `ai_decision_made` (`free` no avisa). Sin companion no hay selector; con varios, solo uno.
- **Pruebas:** `test/ia3a_test.tscn` (54 comprobaciones; dos advertencias provocadas) `test/ia3b_test.tscn` (54) y `test/ia3c_test.tscn` (51; cuatro advertencias provocadas).

---

## Moral y huida (IA-4a)

Informe en `docs/ia_combate_ia4a_informe.md`; contrato en `ia_combate_spec_v1_7_1.md` §9.

- **`MoraleModel`** (`core/ai/morale_model.gd`, estático, puro): `evaluate(morale_config, {events, hp_ratio, conditions}, previous_state)` → `{applicable, value, state, penalties, events, conditions, transition}`; además `next_state()`, `is_big_hit()` e `is_outnumbered()`. Todas las magnitudes salen del bloque `morale` del perfil (sin `big_hit_pct`, 25 %). El valor no se recorta; `BROKEN` es terminal.
- **`MoraleTracker`** (`core/ai/morale_tracker.gd`): `setup(context)`/`detach()`. Anota `ally_died:<id>` o `leader_died:<id>` en los demás enemigos en pie y `big_hit_taken:<n>` en el golpeado que sobrevive. No evalúa. Lo crea la escena tras el contexto de IA y lo desconecta antes de liberarlo.
- **Evaluación:** `EnemyAI.update_morale()`, una vez por turno antes de decidir; los reintentos leen el estado. `outnumbered` = menos enemigos en pie (él incluido) que oponentes en pie. Emite `enemy_morale_changed(enemy_id, state, details)` solo en transiciones.
- **Decisión:** `SHAKEN` (y `BROKEN` sin huida) multiplica `expected_damage` y `target_vulnerability` por `offensive_mult`, `self_risk` y `survival_bonus` por `defensive_mult`, y suma `flexibility_add` (`resolve_morale_modifiers()`; sin `shaken_modifiers`, nada cambia). `BROKEN` + `can_flee` + candidata `flee` → `kind: "morale_flee"`, sin puntuar ni sortear. En cualquier otro caso `flee` va a `discarded` (`flee_not_broken` o `cannot_flee`).
- **Líder:** `CharacterDefinition.is_leader`; va por definición. Ningún enemigo actual lo es.
- **Presentación:** ver «Combate — entrada y arena» (IA-4b).
- **Pruebas:** `test/ia4a_test.tscn` (69 comprobaciones).

## Resultado del combate (IA-4c)

Informe en `docs/ia_combate_ia4c_informe.md`; contrato en `ia_combate_spec_v1_7_1.md` §10.

- **`CombatResult`** (`core/combat/combat_result.gd`, estático, puro): `evaluate_outcome()`, `status_of()`, `build()` y `status_name()`. `CombatantStatus` = `ALIVE`, `INCAPACITATED`, `DEAD`, `FLED`, `SURRENDERED` (reservado).
- **Señal:** `EventBus.combat_result_ready(result)` justo antes de `combat_ended(String)`, que se mantiene. `result` = `{outcome, rounds, player_rescued, combatants: [{id, side, status}]}`, de solo lectura; `side` es `player` o `enemy` (la cabecera del log usa `ally`).
- **Contenido:** todos los que entraron (protagonista, party, enemigos y refuerzos llegados), desde un roster propio de `GameLoop`. Es la foto anterior a los oyentes de `combat_ended`: un companion caído figura `INCAPACITATED` aunque `Party` lo reviva después. Al emitirse, `GameState` ya es el final y las listas están vacías.
- **Consumidores:** solo la telemetría. No hay getter del último resultado.
- **Oyentes de `combat_ended` en producción, en orden:** `Skills`, `Combat` (borra buffs y huidos), `SceneOrchestrator` (cambia de escena dentro de la emisión), `SkillProgression`, `CombatLootSpawner`, `Party` (revive companions), y después `PlayerCombatController`, `CombatProductionScene` y los dos ViewModels de la arena.
- **Prueba:** `test/ia4c_test.tscn` (57).

## Banco de pruebas de combate (IA-5a, ampliado en 5b y 5c)

Informes en `docs/ia_combate_ia5a_informe.md`, `docs/ia_combate_ia5b_informe.md` y `docs/ia_combate_ia5c_informe.md`. Todo vive en `test/` salvo `CombatRunOverrides`; ningún fichero de `core/`, `scenes/` ni `ui/` referencia el banco (lo comprueba `ia5a_test`).

- **`kill_possible`:** `CombatSystem._get_apparent_hp_ceiling()` da el tope del tramo aparente × `health_max`; el golpe máximo posible lo alcanza o no. Los PV máximos son observables (spec §6).
- **`SimPlayer`** (`test/tools/sim_player.gd`): protagonista automático; escucha `turn_phase_changed`, elige por la política de `test/tools/data/sim_player_policy.json` (pesado, ligero, fallback `skill.combat.defend`; sin golpe de poder; no huye) y pide por `combat_action_requested`. Desde 5c bebe `health_potion` en turno (acción gratuita) al bajar de `potion_below_hp` (25 PV) y cuenta `potions_drunk` (`potions_in_turn` en `runs.jsonl`). `setup()`/`detach()`; `preview_choice()` para probarlo.
- **`CombatSimRunner`** (`test/tools/combat_sim_runner.tscn`): replica el arranque (reinicio de sesión, protagonista de referencia, `AdventureStarter`, enemigos como la escena narrativa), pone `presentation_time_scale = 0`, siembra el RNG global y el de IA por combate (`seed-base` + índice) y cierra cada combate por `combat_ended`, con límite de rondas y de fotogramas. Argumentos: `--scenario`, `--n`, `--label`, `--order`, `--seed-base`, `--variant`, `--no-report`.
- **Cadenas (5b):** escenarios `kind: "chain"` (`chain_forest_lair`, `chain_forest_lair_nopot`) juegan emboscada → guarida sin `SessionReset` entre pasos (`_skip_reset`); entre combates `GameLoop.enter_exploration()`, estamina de los aliados al máximo y `health_potion` si la salud baja de `potion_below`; `start_items` da las pociones tras el primer paso. `runs.jsonl` lleva `chain_steps` (salud al entrar, pociones). `--scenario=all` excluye cadenas.
- **Datos:** `test/tools/data/combat_scenarios.json` (valores por defecto, atributos del protagonista de referencia —los del personaje real de la partida guardada—, variantes `armor_0/1/2/3/4/6/12` y cinco escenarios: `wolves_3` y `weak_warriors_3` sintéticos; `forest_ambush`, `lair_alerted` y `lair_stealth` reales, que leen la escena narrativa).
- **`CombatRunOverrides`** (`core/ai/`): estáticos `ai_seed`, `combat_seed`, `run_label`, `max_files` (−1 = sin rotación); por defecto no cambian nada.
- **`CombatReport`** (`combat_report.gd`, `combat_report_cli.gd`): `parse_combat`, `load_dir`, `aggregate`, `group_by_hash`, `build_report`, `render_markdown`; bruto frente a aplicado (PV que pierde el objetivo), integridad y exclusión de `git_dirty` (`--include-dirty` la desactiva). Desde 5c agrupa las cadenas por paso (`chain:<escenario>`; los pasos 2+ como `cadena_paso2`) y añade la tabla «Indicadores IA-5c» por grupo: reparto de daño infligido (bruto) y recibido (aplicado), PV recibidos por combate de Mira y del protagonista, pesado y recuperar + defender de Mira, cambio de objetivo, `kill_possible` de las candidatas de Mira, huida por perfil con su rango y mediana de la primera huida.
- **Salida:** `%APPDATA%\Godot\app_userdata\Athelia_Desa\logs\combat_sim\<label>\` con un `.jsonl` por combate, `runs.jsonl`, `summary.json`, `report.md` y `report.json`.
- **Lanzamiento:**
  `& $godot --headless --path (Get-Location) res://test/tools/combat_sim_runner.tscn -- --scenario=all --n=300 --label=base_armor_3 --variant=armor_3`
  `& $godot --headless --path (Get-Location) --script res://test/tools/combat_report_cli.gd -- --dir=<carpeta> --include-dirty`
  Coste: ≈1 s por combate real; 1.500 combates ≈ 18 min y ≈ 400 MB.
- **Cabecera:** `scenario_hash` incluye `profile_id`, encuentro, `mira_order` y `armor_rating`; los logs anteriores a 0.5.1 no son comparables por hash.
- **Pruebas:** `test/ia5a_test.tscn` (61 comprobaciones); `.\test\run_ia_tests.ps1 -Solo ia5a`.

## Rediseño de la ventana de combate (Spike 25, en Fase 0)

La Fase 0 (`docs/spike_25_fase0.md`) comprobó el código real y encontró que lo descrito arriba no coincide en: teclas del HUD frente al loadout, Defender y Huir solo por teclado, pociones que no pasan por el sistema de turnos, log con el daño antes de mitigar y desbordamiento de fichas con 8 enemigos. Al cerrar cada subfase se corrigen aquí las secciones «Combate — entrada y arena» y «Datos de combate». Lo que la IA ofrece a la interfaz y las reglas que no se deben romper: `docs/ia_combate_legado_para_rediseno.md`.

## Nota de convenciones

Ver `athelia_lecciones_tecnicas.md`. Estructura de carpetas: `athelia_estructura_carpetas.md`. Historial de spikes: `athelia_historial_spikes.md`.
