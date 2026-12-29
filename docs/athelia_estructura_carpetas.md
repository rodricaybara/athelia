# Athelia — Estructura de carpetas
 
Árbol de carpetas y ficheros con una línea por entrada. El comportamiento de cada sistema está en `athelia_referencia_sistemas.md`; la historia de cada cambio, en `athelia_historial_spikes.md`. Revisado el 2026-12-13 contra el árbol real del repo y actualizado el 2026-12-16 con los Spikes 28 a 30 y M-1A a M-1C (tablero, movimiento y alcance en combate). Actualizado el 2026-12-23 al cerrar M-2C A2 (creación por profesiones, herramientas y pruebas de M-2C).
 
Leyenda: `[Autoload: X]` = singleton global · `[obsoleto]` = candidato a borrar, sin uso en el camino jugable · `[test]` = solo desarrollo.
 
```
athelia/
├── assets/                          # Assets globales (tiles, sprites)
│
├── core/                            # Núcleo: sistemas puros sin UI
│   ├── event_bus.gd                 # [Autoload: EventBus] (+ combat_preparing, M-1A; combatant_moved, M-1B)
│   ├── game_loop_system.gd          # [Autoload: GameLoop] estados globales + fases de turno; bloquea la entrada mientras el resumen de combate está abierto (25d)
│   ├── scene_orchestrator.gd        # [Autoload: SceneOrchestrator] overlays y escenas; retiene la salida del combate hasta continue_after_combat() (25d)
│   │
│   ├── characters/
│   │   ├── character_system.gd      # [Autoload: Characters]; restore_skill_values() fusiona los valores guardados de un compañero (27b-2)
│   │   ├── character_definition.gd  # Resource estático (+ token_color, type_icon, behavior_profile_id, threat_hint)
│   │   ├── character_state.gd       # Resource runtime (character_name solo se rellena para el jugador)
│   │   ├── loadout_state.gd         # estado de loadout (campo de CharacterState)
│   │   ├── attribute_resolver.gd    # atributos derivados
│   │   ├── culture_definition.gd    # CultureDefinition: datos de creación de una cultura, leídos de data/cultures/<id>.json (30a)
│   │   ├── creation_calculator.gd   # CreationCalculator: valores de habilidades y técnicas de una selección; puro (30a)
│   │   ├── creation_catalog.gd      # CreationCatalog: reúne base, característica y requisitos; única pieza que mira Skills (30a/30b)
│   │   ├── creation_outfitter.gd    # CreationOutfitter: objetos, equipo puesto y riqueza del personaje nuevo; puro (30b)
│   │   ├── character_builder.gd     # CharacterBuilder: da de alta al personaje con las APIs públicas (30b)
│   │   └── modifier_applicator.gd   # [Autoload: Modifiers]
│   │
│   ├── combat/
│   │   ├── combat_system.gd         # [Autoload: Combat] emite hechos (combat_feedback) y get_status_list(id); no crea números ni busca fichas (25b/25c); disparos múltiples y armadura ignorada por datos (29); posiciones del tablero por CombatBoardState con get_cell, get_board_size y get_occupant (M-1A)
│   │   ├── combat_loot_spawner.gd   # [Autoload: CombatLootSpawner] tira el botín en core al ganar (combat_result_ready) y lo entrega con deliver(); sin bolsas de mundo (25e)
│   │   ├── enemy_world_link.gd      # [Autoload: EnemyWorldLink] sin casos de uso reales
│   │   ├── combat_encounter_definition.gd  # refuerzos, sorpresa, background_path
│   │   ├── combat_result.gd         # CombatResult: CombatantStatus, desenlace y resultado del combate; estático y puro (IA-4c)
│   │   ├── defense_module.gd        # DefenseModule (class_name activo desde IA-0d; el respaldo _bak se borró)
│   │   ├── combat_board_state.gd    # CombatBoardState (RefCounted, puro): posiciones, ocupación, vecinos, distancia Chebyshev, colocación por zonas y pendientes; propiedad de Combat (M-1A); desde M-1B también reachable(), path_to() y move(): búsqueda en anchura de 8 vecinos, coste 1 por casilla, diagonal bloqueada solo si ambas ortogonales están ocupadas
│   │   ├── combat_movement_rules.gd # lector puro de data/combat/movement_rules.json (roles de IA que se mueven, tope de espera de la animación); sin class_name (M-2A)
│   │   ├── combat_movement_planner.gd  # CombatMovementPlanner: a qué casilla se acerca un actor de IA; puro, sin RNG (M-2A)
│   │   ├── combat_range_rules.gd    # lector puro de data/combat/range_rules.json (roles con alcance exigido, unarmed_range); sin class_name, se carga con preload (M-1C)
│   │   ├── escape_module.gd
│   │   ├── skill_roller.gd          # tiradas D100 de 5 grados; RNG estático inyectable y probabilidades por grado (IA-0c)
│   │   ├── combat_tags.gd           # CombatTags: constantes de etiquetas, estados de PV, amenaza (IA-0c) y bando SIDE_ALLY/SIDE_ENEMY (IA-1a)
│   │   └── enemy_ai.gd              # IA de enemigos (extends Node; se carga por ruta, sin class_name activo); solo escucha su turno y delega en AIDecisionRunner (IA-3a)
│   │
│   ├── ai/                          # infraestructura de la IA de combate (IA-1)
│   │   ├── combat_run_overrides.gd  # CombatRunOverrides: estáticos ai_seed, combat_seed, run_label y max_files que fija el banco de pruebas; por defecto no cambian nada (IA-5a)
│   │   ├── ai_scales.gd             # AIScales: lee data/ai/ai_scales.json (IA-0c)
│   │   ├── behavior_profile.gd      # BehaviorProfile (Resource): perfil de comportamiento + validate() (IA-1a)
│   │   ├── behavior_profile_registry.gd  # BehaviorProfileRegistry: carga recursiva, caché y perfil seguro (IA-1a)
│   │   ├── combat_ai_state.gd       # CombatAIState: perfil, orden y moral por combatiente (IA-1a/3a/4a)
│   │   ├── combat_ai_context.gd     # CombatAIContext: RNG de IA, estados de un combate y decision_seq (IA-1a/1c)
│   │   ├── combat_snapshot.gd       # CombatSnapshot: instantánea congelada en profundidad (IA-1a)
│   │   ├── combat_telemetry.gd      # CombatTelemetry: escritura .jsonl, sanitize(), eventos (IA-1b; decision/action_result en IA-1c)
│   │   ├── combat_telemetry_header.gd  # cabecera del fichero de telemetría: versiones, semillas y estado de RNG como texto (IA-1b)
│   │   ├── combat_telemetry_recorder.gd  # CombatTelemetryRecorder: observa EventBus y registra; no usa RNG ni await; cierre diferido (IA-1b/1c)
│   │   ├── target_picker.gd         # TargetPicker: elección pura de objetivo por target_preference; RNG de IA solo en empates reales (IA-1c)
│   │   ├── combat_ai.gd             # CombatAI: evaluador puro de candidatas y selección ponderada, con order_bonus (IA-2/3a; lo usan enemigos y companions)
│   │   ├── combat_orders.gd         # CombatOrders: ids de orden, migración de la estrategia de partidas v6 y qué candidatas bonifica; puro, sin RNG (IA-3a)
│   │   ├── morale_model.gd          # MoraleModel: moral de un enemigo; estático y puro (IA-4a)
│   │   ├── morale_tracker.gd        # MoraleTracker: anota en cada estado los sucesos que bajan la moral (IA-4a)
│   │   ├── ai_decision_runner.gd    # AIDecisionRunner: snapshot, decisión, evento decision y petición; común a EnemyAI y CompanionAI (IA-3a)
│   │   └── ai_action_requester.gd   # AIActionRequester: único gestor de fallos de acciones de IA (reintentos STALE, cierre del turno) (IA-1c)
│   │
│   ├── companions/
│   │   ├── party_manager.gd         # [Autoload: Party]
│   │   ├── party_event_handler.gd   # [Autoload: PartyEventHandler]
│   │   └── companion_ai.gd          # IA de compañeros; solo escucha su turno y delega en AIDecisionRunner (mismo evaluador que enemy_ai, IA-3a)
│   │
│   ├── dialogue/
│   │   ├── dialogue_system.gd       # [Autoload: Dialogue]
│   │   ├── dialogue_registry.gd     # [Autoload: DialogueDB] escaneo recursivo
│   │   ├── dialogue_definition.gd   # + portrait_folder, background_id
│   │   ├── dialogue_node_definition.gd  # + mood
│   │   └── dialogue_option_definition.gd  # + triggers_save
│   │
│   ├── economy/
│   │   ├── economy_system.gd        # [Autoload: Economy] (incluye préstamos quest_loan y reset_session())
│   │   ├── price_calculator.gd
│   │   ├── shop_definition.gd
│   │   ├── shop_instance.gd
│   │   ├── shop_item_state.gd
│   │   └── shop_view_state.gd
│   │
│   ├── items/
│   │   ├── item_registry.gd         # [Autoload: Items]
│   │   ├── inventory_system.gd      # [Autoload: Inventory]
│   │   ├── equipment_manager.gd     # [Autoload: Equipment]
│   │   ├── item_character_bridge.gd # [Autoload: Bridge] ítems ↔ Character/Resources/Skills
│   │   ├── item_character_integration.gd  # [obsoleto] código muerto
│   │   ├── item_definition.gd
│   │   ├── item_instance.gd
│   │   └── modifier_definition.gd
│   │
│   ├── narrative/                   # hitos y eventos recordados (NO confundir con narrative_scenes/)
│   │   ├── narrative_system.gd      # [Autoload: Narrative] flags y variables
│   │   ├── narrative_registry.gd    # [Autoload: NarrativeDB]
│   │   ├── narrative_event_definition.gd
│   │   ├── narrative_state.gd
│   │   ├── checkpoint_system.gd     # [Autoload: Checkpoints]
│   │   ├── checkpoint_registry.gd   # [Autoload: CheckpointDB]
│   │   ├── checkpoint_definition.gd
│   │   └── checkpoint_state.gd
│   │
│   ├── narrative_scenes/            # motor de escenas narrativas
│   │   ├── narrative_scene_registry.gd    # [Autoload: NarrativeSceneDB]
│   │   ├── narrative_scene_definition.gd
│   │   ├── narrative_scene_option.gd
│   │   └── narrative_scene_outcome.gd     # combate, victoria, dialogo, grant/take item, grant recurso
│   │
│   ├── interactive_scenes/          # motor de escenas interactivas (mapa de puntos de interés)
│   │   ├── interactive_scene_registry.gd  # [Autoload: InteractiveSceneDB] sin recursión
│   │   ├── interactive_scene_definition.gd  # scene_id, image_path, hotspots, on_first_visit
│   │   └── interactive_hotspot_definition.gd
│   │
│   ├── adventures/
│   │   └── adventure_starter.gd     # AdventureStarter.apply(): companions, kit inicial y objetos sin equipar (starting_items, 29); no idempotente
│   │
│   ├── resources/
│   │   ├── resource_system.gd       # [Autoload: Resources]
│   │   ├── resource_definition.gd
│   │   ├── resource_state.gd
│   │   └── resource_bundle.gd
│   │
│   ├── save/
│   │   ├── save_system.gd           # [Autoload: SaveManager]
│   │   └── save_data.gd
│   │
│   ├── session/
│   │   ├── entity_lifecycle.gd      # EntityLifecycle.unregister_everywhere()
│   │   └── session_reset.gd         # SessionReset.apply() al entrar en MENU
│   │
│   ├── skills/
│   │   ├── skill_system.gd          # [Autoload: Skills] (+ learn_skill(); ensure_skill_instance() añade la instancia sin señales, 27b)
│   │   ├── skill_materializer.gd    # SkillMaterializer: materialize(entity_id) rellena las 32 generales leyendo data/ui/skill_areas.json (valor primero, idempotente, nunca sobrescribe); register_kit() da de alta el kit sin las técnicas cuyo requisito no se cumple (28d); load_areas() es el lector público que reutiliza la UI (27b)
│   │   ├── skill_progression_service.gd  # [Autoload: SkillProgression]; _is_challenge_valid() compara con el valor de la entidad que entrena, no con el del jugador (27d)
│   │   ├── skill_event_handler.gd   # [Autoload: SkillEventHandler]
│   │   ├── stress_system.gd         # [Autoload: Stress]
│   │   ├── skill_definition.gd      # + roll_value_modifier / get_roll_value() (29)
│   │   ├── skill_instance.gd
│   │   └── learning_session.gd      # SourceType: TRAINER, BOOK, PRACTICE, NARRATIVE
│   │
│   └── world_objects/               # sin uso en el camino jugable
│       ├── world_object_system.gd   # [Autoload: WorldObjectSystem]
│       ├── world_object_registry.gd # [Autoload: WorldObjects]
│       ├── world_object_definition.gd
│       ├── world_object_state.gd
│       ├── world_object_bridge.gd
│       ├── interaction_definition.gd
│       ├── interaction_outcome.gd
│       ├── loot_table_definition.gd
│       └── loot_entry.gd
│
├── data/
│   ├── characters/
│   │   ├── player_base.tres         # plantilla de TEST/DEBUG
│   │   ├── player_new.tres          # plantilla real de Character Creation (kit fijo de skills; valores de prueba en las tres armas, 28)
│   │   ├── enemy_base.tres
│   │   ├── wolf_test.tres
│   │   ├── telmori/                 # personajes de la aventura Los Telmori
│   │   │   ├── telmori_warrior_base.tres / telmori_warrior_weak.tres
│   │   │   ├── telmori_wolf_base.tres / telmori_wolf_weak.tres
│   │   │   └── icons/               # iconos de tipo 128×128 PNG
│   │   ├── icons/                   # iconos de tipo de enemigos genéricos (se COPIA el fichero, no se apunta a carpetas de aventura)
│   │   ├── companions/
│   │   │   ├── companion_base.tres
│   │   │   ├── companion_piku.tres  # compañero de pruebas, copia de Mira; no está en ninguna aventura (M-1A)
│   │   │   └── companion_mira.tres  # kit de 8 skills (sin skill.attack.heavy desde el 28; companion.defend/recover sin starting_skill_values) y 1 mano en starting_skill_values; perfil companion
│   │   └── portrait/                # retratos PNG
│   │       └── telmori/             # por aventura (portrait_folder): <id>.png + <id>_<mood>.png
│   │
│   ├── combat/board_layout.json     # tablero 18×10: columns, rows, party_cells, enemy_cells, party_zone y enemy_zone (M-1A)
│   ├── combat/range_rules.json      # enforced_for (player, enemy y companion desde M-2D.4) y unarmed_range (M-1C)
│   ├── combat/movement_rules.json   # ai_movement_for (enemy y companion desde M-2C A1) y presentation_hold_max_seconds (M-2A)
│   ├── combat/backgrounds/telmori/  # mapas de batalla cenitales, uno por encuentro (background_path)
│   │
│   ├── adventures/
│   │   └── telmori.json             # companions + starting_gear y starting_items por entidad
│   │
│   ├── dialogue/                    # JSON de diálogos
│   │   ├── dialogue_prince_intro.json, dlg_companion_mira_01.json, dlg_maestro_01.json, dlg_trainer_01.json, …
│   │   ├── telmori/
│   │   │   ├── dlg_telmori_sheriff_briefing.json            # hub con guardado, DLG_TELMORI_SHERIFF_BRIEFING
│   │   │   ├── dlg_telmori_sheriff_reward.json
│   │   │   ├── dlg_telmori_sheriff_training.json
│   │   │   └── dlg_telmori_tavern_keeper.json    # esqueleto; retrato/fondo provisionales
│   │   └── backgrounds/
│   │       ├── telmori.png          # fondo genérico de la aventura
│   │       └── telmori/sheriff_office.png
│   │
│   ├── ui/
│   │   ├── inventory_categories.json  # categorías del inventario (versión 1, por prioridad)
│   │   ├── combat_icons.json          # iconos de acciones y estados de la ventana de combate (25c)
│   │   ├── combat_board.json          # solo cell_size; dimensiones y casillas pasaron a data/combat/board_layout.json (25c, M-1A); desde M-1B también move_step_seconds y move_max_seconds (animación del movimiento)
│   │   ├── character_creation.json    # Character Creation: derived_order, derived_groups y hidden_derived (26a/26c; M-1B añade movement_points a los ocultos)
│   │   └── skill_areas.json           # ventana de habilidades: áreas, orden, materialize, attribute (característica que mejora el valor inicial, 28e), iconos y known_filter del bloque «Armas y magia» (27b/27c)
│   │
│   ├── formulas/derived_attributes.json   # incluye movement_points = 1 + DES × 0,1667 (M-1B)
│   ├── cultures/barbarian.json      # orígenes, experiencias, profesiones, armas, técnicas, objetos y riqueza de la creación (30a)
│   │
│   ├── items/                       # .tres y PNG
│   │   ├── book_combat_basic, book_tanning, health_potion, stamina_potion_small, lockpick_quality, steel_sword …
│   │   ├── telmori/                 # ítems de la aventura: silver_arrow, telmori_magic_bag, obsidian_spearhead, wolf_tail_trophy
│   │   └── weapons/<slot>/          # por slot: weapon, body, head, feet, shield, accesory
│   │       ├── weapon/enchanted_spear.tres   # tag quest_loan (préstamo)
│   │       └── weapon/iron_sword, shortbow, great_axe (2 manos), javelin (arrojadiza) .tres   # con habilidad y daño de arma (28c); gran hacha y jabalina aún no se consiguen
│   │
│   ├── narrative/
│   │   ├── checkpoints.json
│   │   └── narrative_events.json
│   │
│   ├── interactive_scenes/
│   │   ├── poi_test_map.json        # mapa de PRUEBA
│   │   ├── telmori_village.json     # el pueblo real (hub, 11 hotspots)
│   │   ├── images/mapa_aldea_telmori.jpg
│   │   └── icons/telmori/           # medallones PNG: icon_sheriff / blacksmith / tavern / exit
│   │
│   ├── narrative_scenes/            # un JSON por escena (Los Telmori: pueblo, guarida, recompensa)
│   │   │                            # sin uso: telmori_equipment_arrows/_spear (telmori_sheriff_briefing ya no existe)
│   │   │                            # marcador: telmori_village_departure (salida final)
│   │   │                            # (telmori_lair_loot_obsidian ya está bien nombrado)
│   │   └── images/telmori/          # fondos de escena 16:9, por TIPO de escenario (no por escena)
│   │
│   ├── resources/                   # gold.tres, health.tres, stamina.tres
│   ├── shops/                       # blacksmith_01.tres, blacksmith_telmori.tres
│   ├── ai/ai_scales.json            # escalas de IA de combate: umbrales, effect_value, reglas de etiquetas y magnitudes de las órdenes (provisionales hasta IA-5)
│   ├── ai/profiles/                 # perfiles de comportamiento .tres (el id = nombre del fichero): beast, bandit, soldier, coward (IA-1a) y companion (IA-3a); valores provisionales
│   ├── skills/                      # combat/ (basic: defend y flee; melee: técnicas de arma (incl. attack_feint y attack_precise_thrust, 29), attack_light, throw_rock y dodge.tres, la técnica Esquiva; ranged: attack_aimed_shot, attack_crippling_shot, attack_rapid_shot y fireball; attack_ranged retirada en el 29), weapons/ (one_handed, two_handed y projectile: skill.weapon.*, 28b), enemy/ (basic_attack, heavy_attack, defend, recover, flee y las dos de Mira: companion_defend, companion_recover), exploration/ (incl. search, track, stealth, perception, lockpick y tanning), general/<área>/ (23 generales, id skill.general.*; con 6 de exploración y las 3 de arma forman las 32 de la ventana, 28e); sprint, dash y brute_force retiradas (27b); defend y flee del jugador como .tres sin coste (25a)
│   └── world_objects/               # chest, loot tables (la tabla de botín de combate sigue en enemy_base_drops)
│
├── debug/                           # herramientas de debug (no activas en producción)
│
├── docs/                            # informes de cierre, specs y referencias (ver nota abajo)
│
├── localization/                    # CSV → .translation (ES/EN)
│   ├── translations.csv             # textos generales
│   ├── dialogues.csv
│   ├── dialogues_scenes_telmori.csv
│   ├── skills.csv                   # SKILL_<ID>_NAME / _DESC de todas las habilidades (incl. SKILL_GENERAL_*, SKILL_SPOT_* y SKILL_AREA_<ÁREA>_NAME, 27b)
│   ├── shops.csv                    # SHOP_*
│   ├── inventory.csv                # INVENTORY_* (58 claves)
│   ├── party.csv                    # PARTY_* (30 claves)
│   ├── loadout.csv                  # LOADOUT_* (41 claves)
│   ├── skill_tree.csv               # SKILL_TREE_* (rejilla, detalle y Entrenar; las 27c/27d quitaron las de la lista antigua; recontar claves)
│   ├── player_menu.csv              # PLAYER_MENU_* (14 claves)
│   ├── main_menu.csv                # MAIN_MENU_* (13 claves; pantalla de inicio)
│   ├── options.csv                  # OPTIONS_* (8 claves; OptionsPanel)
│   ├── game_over.csv                # GAME_OVER_* (3 claves; GameOverUI)
│   ├── items.csv
│   ├── items_telmori.csv
│   ├── world_objects.csv
│   ├── menus.csv                    # LOADING_LABEL (las claves del menú principal pasaron a `main_menu.csv` en el 23 y las de Game Over a `game_over.csv` en el 24)  (columnas id,es,en)
│   ├── character_creation.csv       # CC_* (90 claves: etapas 1-3, derivados CC_DERIVED_<ID> y grupos CC_DERIVED_GROUP_<ID>, modal; Spike 26)
│   ├── narrative_scenes.csv
│   ├── narrative_scenes_telmori.csv
│   ├── characters_telmori.csv
│   ├── combat.csv                   # log de combate (incl. huida, moral y recuperación), selector de orden (COMBAT_ORDER_*) y resumen de fin de combate con botín (COMBAT_SUMMARY_*, 25d/25e); el término es «estamina»
│   └── (cada .csv genera .en.translation y .es.translation; alta manual en Project Settings → Localization)
│
├── scenes/
│   ├── combat/
│   │   ├── combat_production_scene.gd / .tscn  # producción: sin UI (IA + PlayerCombatController); es SCENE_COMBAT; atajo de depuración F3 que une a companion_piku en combate (M-1A); _get_enemy_kit() lee el kit de la definición; crea y libera el CombatAIContext, registra un CombatAIState por IA (IA-1a) y crea el CombatTelemetryRecorder (IA-1b/1c)
│   │   ├── combat_test.tscn, combat_test.gd  # escena de test independiente (combat_test.tscn_bak es un respaldo)
│   │   ├── combat_arena_test_scene.gd / .tscn, combat_arena_viasual_test.gd, combat_arena_visual_test.tscn  # escenas de prueba de la arena de la 25 (el nombre «viasual» es una errata del fichero)
│   │   └── enemy_combat_node.gd / .tscn         # sin uso en producción; solo combat_test
│   ├── companions/                  # companion_base.tscn, companion_mira.tscn
│   ├── exploration/
│   │   ├── exploration_controller.gd   # input y request_interaction() (único punto de routing)
│   │   ├── exploration_hud.gd
│   │   ├── player_exploration.gd
│   │   ├── companion_follow_node.gd
│   │   ├── interactable.gd             # [obsoleto] vestigial
│   │   ├── interactive_map/            # escena raíz de producción (sin Player ni cámara)
│   │   │   ├── exploration_interactive_map.tscn   # es SCENE_EXPLORATION
│   │   │   └── exploration_interactive_map.gd
│   │   ├── exploration_test.tscn / .gd # [obsoleto]
│   │   ├── tutorial/                   # [obsoleto]
│   │   └── telmori_village/            # [obsoleto] sustituida por telmori_village.json
│   ├── player/
│   │   ├── player.gd / player.tscn     # [obsoleto] código muerto (los referencia test/test_shop_ui.gd)
│   │   ├── player_combat_controller.gd # dueño del targeting (request_target(id)) y de request_skill(); teclas según el loadout, una poción por turno (25a/25b); request_move(cell), can_request_move() y bloqueo temporizado de la entrada durante la animación del movimiento (M-1B)
│   │   ├── player_ui.gd / .tscn
│   │   └── save_feedback_ui.gd / .tscn
│   └── test/test.tscn
│
├── test/                            # [test] unitarios e integración
│   ├── test_character_creation_viewmodel.gd, test_narrative_scene_viewmodel.gd,
│   │   test_character_persistence.gd, test_spike6_investigacion.gd,
│   │   test_tokens_alias.gd, save_system_test.gd / .tscn (guardado y carga, T1-T17), run_ia_tests.ps1 (tests de IA) y los test_*.gd heredados de checkpoints, economía, inventario, tienda, diálogo, narrativa y localización (sin describir uno a uno),
│   ├── ia0c_test.gd / .tscn         # IA-0c: estimaciones, candidatas, SELF/FLEE
│   ├── ia0d_test.gd / .tscn         # IA-0d: máximos, kits, campos, skills nuevas, dodge, multi-objetivo por bando, DefenseModule
│   ├── ia1a_test.gd / .tscn         # IA-1a: perfiles, registry, estado y contexto de IA, RNG, snapshot congelado, contrato sin privados
│   ├── ia1b_test.gd / .tscn         # IA-1b: telemetría (cabecera, sanitize, escritura, estado de RNG como texto)
│   ├── ia1c_test.gd / .tscn         # IA-1c: TargetPicker, AIActionRequester, telemetría decision/action_result, contratos (71 comprobaciones)
│   ├── ia2a_test.gd / .tscn         # IA-2a: consideraciones, puntuación, selección, determinismo y contratos (63 comprobaciones)
│   ├── ia2b_test.gd / .tscn         # IA-2b: descarte, preferido conservado, pesos de los .tres, consola, evento decision y contratos (32 comprobaciones)
│   ├── ia3a_test.gd / .tscn         # IA-3a: órdenes, perfil companion, runner, cambio de orden y telemetría (54 comprobaciones)
│   ├── ia3b_test.gd / .tscn         # IA-3b: textos, ViewModel y View del selector, API de la escena y contratos (54 comprobaciones)
│   ├── ia3c_test.gd / .tscn         # IA-3c: orden por defecto, migración v6 → v7, combate, Party y contratos (51 comprobaciones)
│   ├── ia4a_test.gd / .tscn         # IA-4a: modelo de moral, estados, SHAKEN, huida, tracker, telemetría y contratos (69 comprobaciones)
│   ├── ia4b_test.gd / .tscn         # IA-4b: huida y moral en la arena, líneas de defender y recuperar, localización y contratos (33 comprobaciones)
│   ├── ia4c_test.gd / .tscn         # IA-4c: desenlace, estados, roster, cierre, telemetría, muerte por tick y contratos (57 comprobaciones)
│   ├── ia5a_test.gd / .tscn         # IA-5a: kill_possible observable, SimPlayer, runner, informe y contrato «el código de producción no conoce el banco» (61 comprobaciones)
│   ├── ia26a_test.tscn              # Spike 26: ejecuta test_character_creation_viewmodel.gd (resolver sin entidad, ViewModel, resumen, formato de nombre, grupos de derivados, confirmación; 138 tras la 26c)
│   ├── iam1a_test.gd / .tscn        # M-1A: CombatBoardState puro (límites, ocupación, vecinos, distancia, colocación, pendientes, determinismo; 79 comprobaciones)
│   ├── iam1a_combat_test.gd / .tscn # M-1A: integración con Combat y GameLoop (combat_preparing, refuerzos, compañero en combate, tablero 2×2, huida y caído, Piku, contratos; 57 comprobaciones)
│   ├── iam1b_test.gd / .tscn        # M-1B: movimiento en CombatBoardState puro (alcanzables, rutas, esquinas, ocupación, determinismo; 55 comprobaciones)
│   ├── iam1b_combat_test.gd / .tscn # M-1B: Combat y controlador reales (request_move y sus motivos, presupuesto por turno, combatant_moved, consumible; 75 comprobaciones)
│   ├── iam1b_arena_test.gd / .tscn  # M-1B: arena (modo movimiento, teclado, animación, bloqueo de entrada, teclas sin choques; 72 comprobaciones)
│   ├── iam1c_test.gd / .tscn        # M-1C: resolución del alcance y consultas de Combat (49 comprobaciones)
│   ├── iam1c_combat_test.gd / .tscn # M-1C: rechazo, candidatas e impactos con el alcance exigido por rol y apagado (85 comprobaciones)
│   ├── iam1c_arena_test.gd / .tscn  # M-1C: área de alcance, fichas fuera de alcance, tecla V y botones (40 comprobaciones)
│   ├── iam2a_test.gd / .tscn        # M-2A: planificador, lector de reglas y retenciones de presentación (60 comprobaciones)
│   ├── iam2a_combat_test.gd / .tscn # M-2A: movimiento con Combat e IA reales, interruptores y telemetría (107 comprobaciones)
│   ├── iam2a_arena_test.gd / .tscn  # M-2A: sincronía entre animación y acción (33 comprobaciones)
│   ├── iam2b_test.gd / .tscn        # M-2B: políticas de movimiento del jugador automático y argumentos del runner (43 comprobaciones)
│   ├── iam2b_combat_test.gd / .tscn # M-2B: evento move, aturdido, moral rota y OUT_OF_RANGE con combate e IA reales (55 comprobaciones)
│   ├── iam2b_arena_test.gd / .tscn  # M-2B: línea «Movimiento» clicable, ataques apagados por alcance y mensajes (63 comprobaciones)
│   ├── iam2r_stagger_test.gd / .tscn # M-2R: aturdimiento único en atacar, Defender, Huir y turno saltado (23 comprobaciones)
│   ├── iam2r_fall_test.gd / .tscn   # M-2R: caídos que liberan casilla, cola de recuperación, veto de recursos y GameLoop (107 comprobaciones)
│   ├── iam2r_arena_test.gd / .tscn  # M-2R: cadáveres V1–V5 en la arena y clic a través del caído (39 comprobaciones)
│   ├── iam2r_continuations_test.gd / .tscn # M-2R: una espera de turno solo actúa si el combate y el paso que la crearon siguen vigentes (32 comprobaciones)
│   ├── test_movement_rules.gd / .tscn  # M-2A: integridad de movement_rules.json (5 correctas)
│   ├── test_range_integrity.gd / .tscn  # M-1C: integridad de weapon_range, range_cells y range_rules.json (10 correctas)
│   ├── ia25e_test.gd / .tscn        # 25e: tirada de botín en core, solo abatidos, entrega, estados de la lista del resumen, localización y contratos (27 comprobaciones)
│   ├── test_skill_catalog_integrity.gd / .tscn  # integridad del catálogo de habilidades y de skill_areas.json (27b; 21 correctas)
│   ├── test_skill_grid_viewmodel.gd / .tscn     # ViewModel de la ventana de habilidades sin UI: rejilla, detalle, Entrenar a jugador y compañero, destello (27c/27d; 62 correctas)
│   ├── test_spike28_armas.gd / .tscn            # Spike 28: progresión, tirada según arma, objetos y daño, técnicas, áreas, textos y guardado (146 OK)
│   ├── test_spike29_tecnicas.gd / .tscn         # Spike 29: técnicas nuevas, sin arma no hay técnicas, porcentaje reducido, armadura ignorada y dos disparos (112 OK)
│   ├── test_spike30_creacion.gd / .tscn         # Spike 30a/30b: datos de la cultura, calculadora, reparto de equipo, alta, guardado y aventura (97 OK)
│   ├── test_spike30c_pantallas.gd / .tscn       # Spike 30c: pantallas de elecciones (102 OK)
│   ├── iam2c1a_sim_test.gd / .tscn      # M-2C.1a: contador de intentos y tope de rechazos de SimPlayer, política kite (47 comprobaciones)
│   ├── iam2c1a_tools_test.gd / .tscn    # M-2C.1a: armas del simulador, muestreo observacional e informe (61 comprobaciones)
│   ├── iam2c1b_compare_test.gd / .tscn  # M-2C.1b: comparación emparejada con datos sintéticos (48 comprobaciones)
│   ├── iam2c2a_extract_test.gd / .tscn  # M-2C.2a: extracción de métricas con datos sintéticos (32 comprobaciones)
│   ├── iam2c_a2_test.gd / .tscn     # M-2C A2: alcance exigido al protagonista: datos de producción, roles, rechazo, Defender, Huir, Lanzar piedra y Barrido (40 comprobaciones)
│   ├── iam2d4_test.gd / .tscn       # M-2D.4: alcance exigido a la compañera: candidatas, rechazo, turnos de IA, órdenes y arco (65 comprobaciones)
│   ├── run_m2c1b.ps1                # M-2C.1b: matriz de series y comparaciones; fases Medir, Series, Armas, Comparar y Comprimir
│   ├── run_m2c2a.ps1                # M-2C.2a: extrae métricas de series ya ejecutadas; no juega combates
│   ├── tools/                       # herramientas solo de pruebas; salida de las series en user://logs/combat_sim/
│   │   ├── skill_values_dump.gd / .tscn   # volcado de valores de habilidades; admite --bump=skill_id:delta (27b)
│   │   ├── sim_player.gd, combat_sim_runner.gd / .tscn      # jugador automático y ejecutor de series (IA-5)
│   │   ├── combat_report.gd, combat_report_cli.gd           # informe de una serie (IA-5)
│   │   ├── bank_hero.gd, reference_hero.gd                  # héroes del banco: por profesión (30d) y el de pruebas anterior (30b)
│   │   ├── creation_driver.gd       # completa las elecciones de creación por las intenciones del ViewModel (30c)
│   │   ├── board_sampler.gd, combat_metrics.gd              # muestreo del tablero y métricas de movimiento y alcance (M-2C.1a)
│   │   ├── combat_compare.gd, combat_compare_cli.gd         # comparación emparejada de dos series (M-2C.1b)
│   │   ├── combat_extract.gd, combat_extract_cli.gd, combat_extract_tables.gd  # métricas por turno y tablas (M-2C.2a)
│   │   └── data/                    # combat_scenarios.json, sim_player_policy.json, creation_bank.json, creation_selections.json
│   └── test_narrative_system.gd     # eventos narrativos, NO el motor de escenas
│
└── ui/
    ├── damage_number.gd / .tscn     # (duplicado en ui/combat/: limpieza pendiente)
    ├── entity_animation_controller.gd
    │
    ├── combat/
    │   ├── combat_arena_viewmodel.gd    # compone a combat_hub_viewmodel como action_menu; construye el resumen y gestiona el botín (summary, summary_loot); modo movimiento, casillas alcanzables y cursor (M-1B)
    │   ├── combat_arena_panel.gd / .tscn  # pantalla de producción (OVERLAY_COMBAT_HUD): tablero 18×10, paneles flotantes en _hud y registro plegable (25c)
    │   ├── combat_hub_viewmodel.gd      # menú de acciones según el loadout
    │   ├── combat_order_viewmodel.gd    # CombatOrderViewModel: estado del selector de orden (IA-3b)
    │   ├── combat_order_selector.gd     # CombatOrderSelector: botón y lista de órdenes (IA-3b)
    │   ├── combat_summary_data.gd       # CombatSummaryData: datos del resumen de fin de combate, con botín (25d/25e)
    │   ├── combat_summary_view.gd       # CombatSummaryView: capa modal del resumen; «Recoger», «Recoger todo» y «Continuar» (25d/25e)
    │   ├── combat_token_data.gd (+ cell, M-1A), log_entry_data.gd
    │   ├── combat_board_view.gd, combat_figure.gd, combat_unit_card.gd  # tablero (configure(board_size); dibuja la casilla que da el core, M-1A), fichas y tarjetas de la arena (25c; roles por nombre: confirmar en spike_25_informe.md); desde M-1B la vista tiene capa de casillas alcanzables, clic, animación y recolocación en sync(), y la tarjeta muestra «Movimiento [M] n/m»
    │   ├── combat_movement_timing.gd  # CombatMovementTiming: duración de la animación del movimiento (move_step_seconds, move_max_seconds, escalada por presentation_delay) (M-1B)
    │   ├── combat_action_bar.gd, combat_action_button.gd  # barra y botones de acción (25; confirmar)
    │   ├── combat_log_view.gd           # registro de combate (25c; confirmar)
    │   ├── combat_icons.gd              # CombatIcons: resuelve iconos desde data/ui/combat_icons.json; for_skill() lo usa la ventana de habilidades (25c/27c)
    │   ├── combat_arena_divider_line.gd # [obsoleto] sin uso desde la 25c
    │   ├── combat_hud.gd / .tscn        # solo para combat_test
    │   └── damage_number.tscn           # [obsoleto] parece no usarse (script incrustado)
    │
    ├── character_creation/
    │   ├── character_creation_viewmodel.gd  # estado y API de lectura (get_derived_preview, get_derived_groups, get_attribute_info, get_summary_data, formato del nombre); Spike 26
    │   ├── character_creation_screen.gd / .tscn  # View L1 de tres columnas con las tres etapas; sin class_name (ya existe una clase global con ese nombre)
    │   ├── cc_die.gd                # CCDie: dado (AVAILABLE/SELECTED/ASSIGNED), local a la pantalla (26b)
    │   ├── cc_attribute_card.gd     # CCAttributeCard: tarjeta de atributo (UNASSIGNED/ASSIGNED/TARGET/DIMMED), señal info_requested (26b)
    │   ├── cc_choice_stage.gd         # CCChoiceStage: elecciones de cultura en tres columnas (30c)
    │   ├── cc_option_card.gd          # CCOptionCard: tarjeta de una opción (30c)
    │   └── cc_pip_glyph.gd          # CCPipGlyph: pictograma de dado de las instrucciones (26b)
    ├── dialogue/                    # viewmodel, panel (.gd/.tscn), dialogue_panel_test, option_button.tscn
    ├── gameover/                    # game_over_viewmodel.gd, game_over_ui.gd / .tscn (TitleBackdrop + UIButton LG)
    ├── interactive_scene/           # interactive_scene_viewmodel.gd, interactive_scene_view.gd (vista permanente, capa -1)
    ├── inventory/
    │   ├── inventory_viewmodel.gd
    │   ├── inventory_ui.gd / .tscn
    │   ├── bag_capacity.gd          # BagCapacity: único punto de capacidad
    │   ├── item_detail_panel.gd / .tscn   # extends UIPanel; set_compact() para Party
    │   ├── item_detail_data.gd            # ItemDetailData (+ ModLine, CompareLine)
    │   ├── item_detail_builder.gd         # ItemDetailBuilder: modificadores, comparación y formato por entidad
    │   └── feedback_popup.gd / .tscn
    ├── loadout/
    │   ├── loadout_viewmodel.gd         # selección y candidatos; FIXED_SLOTS = ["escape"]
    │   ├── loadout_screen.gd / .tscn    # View (UIPanel OVERLAY con marco)
    │   └── loadout_card.gd              # LoadoutCard (class_name): tarjeta de slot/candidato, STACKED o INLINE
    ├── loading_screen/              # loading_screen.gd / .tscn  (sin conectar al orquestador)
    ├── main_menu/                   # viewmodel + screen + tscn  (Main Scene del proyecto); instancia TitleBackdrop, OptionsPanel y dos UIPanel (Créditos, Confirmar)
    ├── narrative_scene/             # viewmodel, panel (.gd/.tscn)
    ├── options/                     # game_settings.gd (GameSettings), options_viewmodel.gd, options_panel.gd / .tscn (OptionsPanel; botón «Abrir carpeta de logs» de combate en depuración, IA-1b)
    ├── party/
    │   ├── party_viewmodel.gd
    │   └── party_ui.gd / .tscn
    ├── player_menu/                 # viewmodel + screen + tscn + player_menu_row.gd (PlayerMenuRow: fila, solo script)
    ├── shop/
    │   ├── shop_viewmodel.gd
    │   ├── shop_ui.gd / .tscn
    │   └── shop_item_slot.gd / .tscn  # fila de lista (extends UIPanel)
    ├── skill_tree/
    │   ├── skill_tree_viewmodel.gd      # estado, GridBlock/GridCell, SkillDetail, EntityData, TrainResult; razones de changed: opened, entity_changed, selection, grid, grid_values, training_done, error, closed (27c/27d)
    │   ├── skill_tree_screen.gd / .tscn # View (UIPanel OVERLAY con marco)
    │   ├── skill_grid_view.gd           # SkillGridView: seis áreas a la vez + columna «Armas y magia» / «Otras habilidades»; flash_cells() (27c/27d)
    │   ├── skill_icon_cell.gd           # SkillIconCell: icono + %, estados, flash() (27c/27d)
    │   └── skill_detail_card.gd         # SkillDetailCard: detalle, probabilidades con rango de tirada y botón Entrenar (27d)
    ├── world_objects/               # panel vestigial
    │
    └── design_system/
        ├── components/
        │   ├── ui_button/           # + min_square, icon_backdrop
        │   ├── ui_panel/            # + decorative_frame, corner_texture
        │   ├── ui_slot/             # + owner_id, slot_item_dropped
        │   ├── ui_resource_bar/
        │   ├── ui_radial_gauge/     # [en realidad está en ui/design_system/ui_radial_gauge/, fuera de components/, junto a test_gauge.tscn] anillo de progreso (_draw())
        │   ├── ui_combat_token/     # ficha de combate (3 scripts helper sin class_name)
        │   └── title_backdrop/      # title_backdrop.gd / .tscn: fondo + título (Spike 23; lo usan MainMenu y GameOver; title_tone ACCENT/DANGER desde el 24)
        ├── assets/
        │   ├── icons/icon_item_placeholder.png   # silueta 64×64, se tiñe con COLOR_TEXT_MUTED
        │   ├── icons/combat/                     # iconos propios de acciones y estados de combate (25c; los enlaza data/ui/combat_icons.json)
        │   └── frames/frame_corner_64x64.png     # en uso (96×96 de reserva)
        ├── tests/                   # [test] ui_slot_drag_test.gd / .tscn
        ├── theme/main_theme.tres    # sin aplicar al proyecto
        └── tokens/ui_tokens.gd      # [Autoload: UITokens]
```
 
## Notas
 
- **Documentos de `docs/`:** un informe de cierre por spike (`docs/spike_N_*.md`) más referencias (`characters.md`, `referencia_buff_types.md`, `referencia_skill_definition.md`) y especificaciones. La creación bárbara (Spikes 28 a 30) tiene `creacion_personaje_diseno_barbaro.md` (diseño vigente), `profesiones_*` (Fase 0, multiplicadores y tablas de armas), `spike_28.md` con su prompt y `spike_29.md`. El Spike 25 tiene `spike_25_fase0.md`, `spike_25_plan.md` e `spike_25_informe.md` (el informe es el de cierre). La IA de combate tiene su propia serie (`ia_combate_*`: specs e informes por subfase; en el proyecto de Claude solo quedan la spec vigente, los informes 5a y 5c y `ia_combate_legado_para_rediseno.md`; el resto vive solo en el repo) y `ai_changelog.md` (versiones de `AI_VERSION`; la vigente es 0.6.0). El Spike 27 (habilidades) tiene `habilidades_ventana_spec.md` (spec vigente), `habilidades_27a…27d_prompt.md` y `habilidades_27a…27d_informe.md` (más `habilidades_27b2_*`). M-1A (modelo espacial del tablero) tiene `movimiento_m1a_spec.md` (spec vigente), `movimiento_m1a_prompt.md` y `movimiento_m1a_informe.md` (cierre). El resto del movimiento táctico (M-1B a M-2C) sigue el mismo patrón `movimiento_<fase>_spec/_informe.md`; para M-2C: `movimiento_m2c_spec.md`, `movimiento_m2c_medidas.md` (decisiones) y `movimiento_m2c_a1_informe.md` (cierre de A1); A2 tiene `movimiento_m2c_a2_spec.md`, `movimiento_m2c_a2_prompt.md` y `movimiento_m2c_a2_informe.md`. Los ficheros del tipo `spike_N_actualizaciones_docs.md` son bloques de inserción de trabajo, no documentación vigente.
- **Scripts de apoyo (`tools/`, PowerShell):** `limpiar_claves_27d.ps1` y `prueba_extensibilidad_27d.ps1` (27d; la prueba restaura el repo byte a byte). `test/run_ia_tests.ps1` lanza los tests de IA (39 con M-2C).
- **Telemetría de combate:** los `.jsonl` se escriben en `user://` (no en el árbol del proyecto); el botón de OptionsPanel abre esa carpeta.
- **Convención de nombres de escena:** `<tipo>_<identificador_semántico>.tscn`, nunca numeración secuencial. Scripts compartidos en la raíz de `scenes/<tipo>/`; cada zona en su subcarpeta.
- **Datos por aventura:** personajes e ítems propios van en subcarpeta de la aventura; ítems de arma con ranura se agrupan por tipo en `data/items/weapons/<slot>/`. Localización en un CSV propio por aventura.
- **Ficheros `*_bak.*`** son backups; `.gd.uid` es metadato de Godot. `.tres` son Resources de Godot; `.json` son datos legibles de narrativa, diálogos y escenas. Los cinco respaldos de combate se borraron en IA-0d; queda `core/economy/economy_system_bak.gd`.
