# Athelia — Estado actual (hito de rediseño de interfaces cerrado)

*Actualizado: 2026-11-27, tras cerrar y validar IA-2b (los enemigos eligen skill y objetivo con el evaluador; cierra IA-2). Siguiente: IA-3 (órdenes de Mira).*
Contrato de pantalla, tokens, resolución y antipatrones: ver `athelia_ui_architecture.md`. Historia y diagnósticos de los spikes cerrados: `athelia_historial_spikes.md` y `docs/spike_N.md`. Resumen del hito: `docs/cierre_hito_rediseno_interfaces.md`.

## Spikes del hito

| # | Spike | Estado | Depende de |
|---|---|---|---|
| 14 | Reinicio de sesión y teardown | cerrado | — |
| 15 | Cimientos del Design System | cerrado | — |
| 16 | Tienda (A y B) | cerrado | 15 |
| 16c | Devolución del préstamo `quest_loan` al sheriff | cerrado (resuelto en el 19b) | 16 |
| 17 | Inventario A (MVVM) | cerrado | 15 |
| 18 | Inventario B (rediseño con `UISlot`) | cerrado | 17 |
| 19a | Party | cerrado | 18 |
| 19b | Party: mochila a mochila, detalle, estado del compañero, regla de préstamo | cerrado | 19a |
| 20 | Loadout | cerrado | 18 |
| 21 | Árbol de habilidades (21a pantalla, 21b comparación) | cerrado | 15 |
| 21c | Árbol visual con relaciones (selector Lista/Árbol) | propuesto, fuera del hito; numeración por decidir | 21 |
| 22 | Menú del jugador | cerrado | 18, 20, 21 |
| 23 | Pantalla de inicio | cerrado | 15 |
| 24 | Game Over: rediseño visual y cierre del hito | cerrado | 14, 15, 23 |

**El hito está terminado:** las ocho pantallas usan el Design System y cumplen el contrato de `athelia_ui_architecture.md`. Lo que sigue son spikes independientes, sin orden fijado.

## IA de combate

Spec vigente: `docs/ia_combate_spec_v1_7_1.md`. IA-2: `docs/ia_combate_ia2_spec.md` (informes `docs/ia_combate_ia2a_informe.md`, `ia2b`). IA-1: `docs/ia_combate_ia1_spec.md` (subfases: `docs/ia_combate_ia1b_spec.md`, `docs/ia_combate_ia1c_spec.md`; informes `docs/ia_combate_ia1a_informe.md`, `ia1b`, `ia1c`). Prerrequisitos de motor: `ia_combate_ia0_plan.md`. Fase 0: `docs/ia_combate_fase0.md`. Versión de la IA: `0.3.0` (`docs/ai_changelog.md`).

| Fase | Contenido | Estado |
|---|---|---|
| Fase 0 | Código real y 7 decisiones de diseño | cerrada (2026-11-11) |
| IA-0a | Robustez de acciones y estado de combate | **cerrada** (2026-11-14), `docs/ia_combate_ia0a_informe.md` |
| IA-0b | Combate por turnos: regeneración y cooldowns por ronda, HUD desde `ResourceSystem`, iniciativa determinista, retardos anulables | **cerrada** (2026-11-15), validada en partida (Output y pruebas manuales) y decisiones 1-A, 2-A, 3-A confirmadas: `docs/ia_combate_ia0b_informe.md` |
| IA-0c | Estimaciones y candidatas de `Combat`, RNG inyectable, skills `SELF`/`RESTORE`/`FLEE` | **cerrada** (2026-11-15), prueba automática 67 OK y validada en partida (huida de uno, de varios y de todos los enemigos): `docs/ia_combate_ia0c_informe.md` |
| IA-0d | Datos: vida y estamina derivadas sin datos inertes, recursos completos también en refuerzos, kits de enemigos y de Mira leídos de su definición (`heavy_attack`, `companion.defend`/`recover`), `behavior_profile_id` y `threat_hint`, `dodge` unificado, `AREA`/`MULTI_ENEMY` por bando, `fireball` sin `focus`, `DefenseModule` real activado y respaldos borrados | **cerrada** (2026-11-16), `ia0d_test` 85 OK, `ia0c_test` 67 OK (tras ajustar la prueba del barrido), Depurador sin avisos y validada en partida (combate de seis enemigos con Mira, esquiva y victoria): `docs/ia_combate_ia0d_informe.md` |
| IA-1a | Contratos: `BehaviorProfile` con `validate()`, registry y 4 perfiles base, `CombatAIState` y `CombatAIContext` (RNG de IA por combate), `CombatSnapshot` congelado en profundidad, `Combat.get_side()`/`get_combatant_ids()`, `behavior_profile_id` y `threat_hint` asignados a los `.tres` | **cerrada** (2026-11-19), `ia1a_test` 159 OK y validada en partida (seis enemigos con Mira, contexto liberado con 7 estados, sin cambios jugables): `docs/ia_combate_ia1a_informe.md` |
| IA-1b | Telemetría mínima: `CombatTelemetry` con `.jsonl` incremental (`combat_start`, `combat_end`, `error`), `config_hash`/`scenario_hash` (SHA-256), git, rotación (50), botón «Abrir carpeta de logs» en depuración | **cerrada** (2026-11-24), `ia1b_test` 41 OK, dos combates reales con `.jsonl` correcto (seis enemigos con Mira), Depurador sin avisos y sin cambios jugables: `docs/ia_combate_ia1b_informe.md` |
| IA-1c | `TargetPicker` (objetivo por `target_preference`), `AIActionRequester` (reintento STALE, reserva, `skipped`; único gestor de fallos de IA), `CombatTelemetryRecorder` (eventos `decision` y `action_result`), `ai_decision_made`/`combat_action_started`, `AI_VERSION` 0.2.0; los enemigos ya no atacan siempre al jugador; Mira conserva su selector (`legacy_selector`) | **cerrada** (2026-11-25; **cierra IA-1**), `ia1c_test` 71 OK, Depurador limpio, combates reales (normal de 115 eventos con 51 decisiones correlacionadas, fallos forzados y telemetría desactivada): `docs/ia_combate_ia1c_informe.md` |
| IA-2a | Evaluador puro `CombatAI` (consideraciones normalizadas, bonus, desglose y selección ponderada), escalas nuevas en `ai_scales.json`, `TargetPicker.pick(…, fallback_draw)`; **todavía no conectado a `EnemyAI`** | **cerrada** (2026-11-26), `ia2a_test` 63 OK (4 advertencias provocadas), `ia1c_test` 71 OK, `ia0c_test` 67 OK y combate real sin cambios: `docs/ia_combate_ia2a_informe.md` |
| IA-2b | Pesos en los 4 perfiles (`beast` con flexibilidad 5), `EnemyAI` decide con `CombatAI` (preferido conservado en reintentos, recuperar/defender sin efecto descartados), `decision` completo, consola `CombatAI.verbose`, `AI_VERSION` 0.3.0 | **cerrada** (2026-11-27; **cierra IA-2**), `ia2b_test` 32 OK, resto de pruebas de IA en verde y validada en partida (seis enemigos con Mira, fallos forzados, `defend` y `recover` por el camino real): `docs/ia_combate_ia2b_informe.md` |
| IA-3 a IA-5 | Órdenes de Mira (**el siguiente paso**), moral y huida (incluye `_evaluate_outcome()` y `combat_result_ready`), ajuste | pendiente |

## Alcance de lo pendiente

**21c — Árbol visual (propuesto, fuera del hito).** Nodos y líneas de prerrequisitos con un selector «Lista/Árbol» en la cabecera, sobre el `SkillTreeViewModel` del 21 (ya entrega niveles, requisitos y estado). Decidir en la Fase 0 la disposición (por nivel/subcategoría) y qué hace el scroll/zoom.

**24 — Game Over (cerrado, 2026-11-11).** `TitleBackdrop` opaco con título en tono `DANGER`, mensaje de dos líneas y `UIButton` `LG` con foco inicial; `GameOverViewModel` intacto. Limpieza de cierre del hito (trazas, etiqueta de depuración, `.bak`/`.tmp`, comentarios) y arreglo del `TRANSITIONING` atascado del menú principal. Ver `docs/spike_24_game_over.md`.

## Pendientes sin spike asignado

**Motor**
- IA de combate (IA-0a): `DISARMED` del jugador sin probar (hoy consume el turno); `Combat.get_last_attacker()` solo comprobado vacío al terminar; `Skills.can_use` no comprueba `is_unlocked`; el jugador no tiene registrada `skill.attack.stunning_blow` aunque la tecla 3 apunta a ella (da `SKILL_NOT_FOUND`); el HUD (`combat_hud.gd`) emite `combat_action_requested` sin pasar por el controlador (solo cuenta la recuperación de `GameLoop`). Los fallos de acción de enemigos y companions ya tienen gestor desde IA-1c (`AIActionRequester`).
- IA de combate (IA-0b): `EventBus.skill_used` no tiene emisor en `SkillSystem` (emite una señal local del mismo nombre) y el HUD ya no depende de ella; queda por confirmar con la búsqueda 1 de la spec si lo emite otro sitio (si no, la señal está huérfana) y los oyentes de `cooldown_started`/`cooldown_finished`. Ya comprobado: el combate pasa por `Skills.request_use` (`combat_system.gd:_on_execute_combat_action`) y los buffs de sorpresa sobreviven a `combat_started`.
- IA de combate (IA-0c): la evasión y `DefenseModule` solo funcionan para `PLAYER_ID` (el `dodge` de Mira solo da `guaranteed_hit`; IA-3); la base de moral de grupo cuenta al enemigo huido y el token `FLED` de la arena no se retira porque `CombatArenaViewModel` no escucha `enemy_fled`, y su log no tiene líneas para defender, recuperar ni huir (IA-4); `threat_thresholds`, la fracción de `costly`, `effect_value` y `self_risk_factor` de `ai_scales.json` son provisionales y `estimate_threat` usa `base_damage` como proxy del arma (IA-5); `test/ia0c_test.gd` deja desactivada la prueba de integración con `GameLoop` (`RUN_GAMELOOP_TEST = false`) y, desde IA-0d, comprueba el barrido como el de un atacante no aliado (golpea al jugador); el barrido de aliado contra `GameLoop` lo cubre `ia0d_test` (bloque F).
- IA de combate (IA-0d): `threat_hint` y `behavior_profile_id` ya tienen valor en los `.tres` desde IA-1a (provisional, IA-5); desde IA-2b los enemigos usan todo su kit; las dos skills de Mira solo cuentan como candidatas y como reserva ante un fallo (IA-3); `ai_scales.json` no convierte `guaranteed_hit` ni `evasion` en `effect_value` y por eso `dodge` no es candidata de Mira; costes y valores de `heavy_attack` (valor de habilidad = el de `basic_attack`), `companion.defend` y `companion.recover` son provisionales (IA-5); la rama `AREA` pura no se ejercita (ninguna skill cargada es `AREA`; `sweep` es `MULTI_ENEMY`); las skills de Mira no tienen entrada en `starting_skill_values` a propósito (los selectores heredados de `CompanionAI` no las ven); no se probó cargar un guardado antiguo con Mira para comprobar que recibe las dos skills nuevas; `warrior_base` y `warrior_weak` tienen la misma vida (60) y solo difieren en la estamina.
- IA de combate (IA-1a): `Combat.get_combatant_ids()` duplica la lógica de bandos de `_get_opponents()` (unificarlas); `companion_base.tres` no tiene perfil, y usarlo en combate da un aviso en el Depurador (perfil seguro); `wolf_test.tres` (mapa `poi_test_map`) recibe `beast` y `threat_hint = "medium"` con un parche entregado, pendiente de aplicar y validar; valores de los cuatro perfiles y `threat_hint` provisionales (IA-5), `coward` sin asignar y Mira con `soldier` hasta IA-3; `estimate_threat()` ignora el bando del observador; la línea de log `estado de IA` repite el id del perfil (cosmético).
- IA de combate (IA-1b): `combat_end.statuses` no distingue «muerto» (`Combat.get_hp_state()` no tiene ese valor y los enemigos caídos salen como `badly_hurt`): valorar un campo `hp` o un estado de combatiente con el contrato §10 (IA-4); el primer combate de cada ejecución paga ~0,3 s de git (solo depuración; opcional precalentar `get_git_info()` desde el menú); sin `build_info.json` para exportaciones (git no disponible fuera del editor); `profile_id` y `used_fallback` del jugador van a `null` (sin IA del protagonista); `combat_rng_seed` es `null` (el RNG de combate es el global y `SkillRoller` no expone la semilla).
- IA de combate (IA-1c): en el log, el OK de un reintento recuperado tiene `event_seq` menor que el STALE que lo causó (la IA reacciona dentro de la misma emisión); se correlaciona por `decision_seq`/`request_id`; arreglo opcional: crear el registrador antes que las IA en `combat_production_scene.gd`; el test no cubre la integración con `GameLoop` (la cubren las partidas reales).
- IA de combate (IA-2, para IA-5): el guerrero sano nunca defiende y el bandido sano elige entre las cinco candidatas; `beast` (5) queda por debajo de `bandit` (10) en flexibilidad; jugador y Mira tienen la misma amenaza y el preferido se sortea cada turno; un `recover` parcial compite y recibe `survival_bonus`; el bloque F de `ia2a_test` fija flexibilidad 15.
- Avisos del Depurador anteriores a la IA: `name` sombrea `Node` en `combat_arena_viewmodel.gd:434`; `Skill value -5 clamped to 0` en una tirada narrativa; `REDUNDANT_AWAIT` en `ia0d_test.gd:54`. Los enemigos muertos siguen registrados en `Skills` hasta acabar el combate y el log anuncia sus cooldowns.
- Progresión de habilidades (observado en una partida de validación de IA-2a, sin investigar): el log dice `effective_value: 60 + 5 (attrs) = 65` y a continuación `threshold 68` (y 84 frente a 88).
- Equilibrio de combate (IA-5): `armor_rating = 12` del jugador y de Mira reduce todo daño enemigo (4,7–6,6) al mínimo de 1,0; los combates duran 12–22 rondas y los enemigos no amenazan. Condiciona cualquier estimación de amenaza. Con IA-0b además: valor de `combat_regen_per_round` (10 por defecto) y conversión de cooldown (`int()`); el umbral de huida crece con los enemigos vivos (60 contra 6, 40 contra 3, con ≈ 46 de estamina máxima), así que huir de un grupo grande es casi inalcanzable.
- Combate/Loadout (replantear con el combate): `skill.combat.defend`/`flee` sin `.tres`; ids hardcodeados en el controlador (`combat_defense` → defend, `combat_scape` → flee, `SPECIAL_ACTIONS`); sin skill COMBAT con tag `escape`; el HUD muestra vacíos los slots de Defensa y Huida con el loadout actual (la tarjeta de Huida del Loadout dice «Acción de combate»); preselección de Defender/Esquiva/Huida; el combate solo lee el loadout del jugador (`PLAYER_ID`); `SLOT_KEYBIND_LABEL` vive en `CombatHudViewModel` (moverlo a un sitio compartido).
- Una skill aprendida con requisitos no cumplidos se puede asignar y sale atenuada en el HUD; la lista del Loadout no muestra disponibilidad.
- `fireball` (tags `magic`, `ranged`) no es asignable a ningún slot (ya sin coste de `focus`: la magia no está diseñada).
- Teclas F y G de consumibles sin acción en el InputMap (la etiqueta se muestra igualmente).
- `CombatLootSpawner.spawn_pending_loot()` solo se llama desde `scenes/exploration/exploration_test.gd`, y `combat_loot_bag_spawned` solo lo escucha esa escena de prueba: el botín no aparece en producción ni hay quién cree la bolsa visible. Decidir dónde se llama en el flujo real (al volver a exploración tras la escena de victoria) y quién la crea. No depende de la IA de combate.
- `ItemCharacterIntegration` es código muerto (el autoload `Bridge` es `item_character_bridge.gd`).
- `PartyManager._register_in_systems()` conserva un acceso privado (`_entity_skills.get(...).keys()`, línea ≈227): falta un listador público en `SkillSystem`.
- `equip_item` ignora el slot de destino; motivos de `equip_failed`/`item_use_failed` en texto libre en inglés (hace falta código de motivo).
- Una poción se consume aunque no tenga efecto (puente de ítems).
- Los modificadores `attribute.<base>` no afectan a los derivados (`_resolve_linear_combination` lee `state.get_base_attribute()`); el menú del jugador muestra el bono declarado (Spike 22). Arreglarlo es un cambio de motor con spike propio.
- `ModifierApplicator` no emite `temporary_state_added/removed/expired` y nadie aplica estados temporales en producción (el menú del jugador sondea con un `Timer`).
- `Inventory.add_item` sobrescribe una pila no apilable ya existente y recorta al tope de pila devolviendo `true` (reproducido en el 19b; Party lo evita con pre-validación en el ViewModel; sin arreglar en el core).
- `PartyManager.MAX_PARTY_SIZE = 3` (la documentación decía 2): decidir. La interfaz no impone máximo; a 1152×648 con 2 compañeros el margen vertical es ≈2 px.
- `InventorySystem.load_save_state()` comprueba `item_added` pero desconecta y reconecta `item_use_success`.
- Cajetín de Party: sin línea «Categoría» a pantalla completa (las categorías se cargan en `InventoryViewModel`); con selección a 1152×648 la mochila del jugador muestra un scroll vertical mínimo.
- `Inventory.add_item` no valida capacidad y sobrescribe si `can_stack_with` falla; `buy_item` omite validación de espacio.
- Vender un objeto equipado sin resolver (`sell_item` solo comprueba `has_item`).
- `accepted_tags` sin aplicar en `ShopInstance.can_buy_from_player` (`TODO`); `INSUFFICIENT_STOCK` sin traducir en `ShopViewModel._error_message`.
- Un `NarrativeScene` con id inexistente abre un panel vacío sin salida desde cualquier origen (solo se protegió la ruta de victoria).
- Capacidad de mochila: cualquier mecanismo de ampliación (premium, monedas, magia) entra por `BagCapacity`.
- `base_damage` frente a `melee_damage` incoherentes (`steel_sword`/`iron_sword`); `amulet_strength` sin tag de slot.

**Pantalla de inicio y opciones (Spike 23)**
- Audio: no existe ni audio ni buses `Music`/`SFX`. Diseñarlo, crear los buses, dar estilo a los sliders y poner `OptionsPanel.SHOW_VOLUME_SLIDERS = true` (hoy `false`). La persistencia de volúmenes ya está preparada en `GameSettings`.
- Menú de pausa / Opciones desde la partida: reutiliza `OptionsPanel`; exige orquestador y `GameLoop` (spike propio) y que cada pantalla retraduzca al cambiar de idioma.
- `fullscreen` se guarda aunque no se aplique (ventana incrustada del editor, que solo admite modo ventana): mejora opcional, guardar el modo realmente aplicado.
- Tiempo jugado del guardado: `playtime_seconds` suma también el tiempo de menú y no se reinicia en una partida nueva (core). Por eso «Cargar partida» no lo muestra.
- Limpieza de quickload: `consume_pending_quickload()` (`MainMenuViewModel`) y `_quickload()` (`ExplorationController`) siguen vivos, aunque F9 está desestimado.
- Versión en el pie (requiere `config/version` en `project.godot`); sustituir los «Por definir» de Créditos; asignar arte a `TitleBackdrop` (compartido con el Game Over) y comprobar la legibilidad con el velo.

**Contenido y datos**
- Marcador `telmori_village_departure` (salida final del pueblo): sale un aviso al cargar la exploración; decidir qué ocurre al salir.
- Retrato del posadero es un placeholder (muestra el del sheriff).
- Menú del jugador (Spike 22): los seis slots de equipo no se muestran (spike propio); Loadout sin atajo de teclado (exige una acción nueva en el InputMap); los atributos base mostrados no aplican `mul` ni `override`.
- Falta `RESOURCE_FOCUS_NAME` (el coste de `focus` en el Loadout cae a `id.capitalize()`); solo existen las claves de salud, estamina y oro. Ya ninguna skill cargada cuesta `focus`; se retoma con el sistema de magia.
- `ITEM_HEALTH_POTION_DESC`: espacio inicial en ES y efecto inconsistente (EN «10», ES «50», `value = 10.0`).
- `telmori_lair_loot_obsidian.json.json` pendiente de renombrar (carga igual).
- Claves `INVENTORY_BAG_HEADER`/`INVENTORY_STATS_HEADER` sin uso; `INVENTORY_STAT_FOCUS` oculta.
- Descripciones de estrategia inexistentes en datos; `PARTY_*`: el mensaje «Equipado en Jugador» usa nombre genérico.
- Spike 21: la `duration` de un buff en combate son turnos del dueño (confirmado en IA-0c) y el árbol la muestra con «s»: cambiar `SKILL_TREE_EFFECT_DURATION`; «Evasión 100» sin unidad; `SKILL_ATTACK_LIGHT_DESC` («atack», espacios); subcategoría de la esquiva `EXPLORATION` (la documentación dice `MELEE`); `NONE`/`ENEMY` tratados al revés de la documentación; entrenamiento `PRACTICE` ilimitado y gratuito (decisión de diseño).
- `UIButton` `PRIMARY` deshabilitado es ilegible (las pantallas lo evitan pasando a `SECONDARY`); arreglarlo en el componente afecta a todas las pantallas.

**Auditoría de contrato del cierre del hito (fuera de las ocho pantallas)**
- Literales de color: `dialogue_panel.tscn:30` (`Color(0,0,0,1)`), `loading_screen.tscn:25`, y constantes y `modulate` en `world_object_interaction_panel` (vestigial).
- `interactive_scene_view.gd:78` crea `UIButton.new()` en vez de instanciar `ui_button.tscn`.
- `narrative_scene_panel.gd:118` llama a `Dialogue.start_dialogue()` desde la View (su docstring dice lo contrario).
- `combat_hud.gd` y `combat_arena_panel.gd` acceden a `Characters`, `Inventory` y `EventBus` directamente (UI de combate, fuera del hito).

**Limpieza (barrido final)**
- Candidatos a borrar: `exploration_tutorial`, `exploration_test`, `exploration_test_bak` (+ su `StateDebugLabel`), `exploration_telmori_village` (+ líneas comentadas de `SCENE_EXPLORATION`), `player.gd`/`player.tscn` (bloqueado por `test/test_shop_ui.gd`), `combat_test.tscn`/`combat_hud.tscn` si se deja de usar.
- Ficheros `*_bak`: los cinco de combate (`combat_system_bak.gd`, `defense_module_bak.gd`, `enemy_ai_backup.gd`, `player_combat_controller_bak.gd`, `entity_animation_controller_bak.gd`) se borraron en IA-0d; queda `economy_system_bak.gd` (fuera de alcance, comprobar y borrar). `scenes/combat/combat_test.gd` conecta `Combat.combat_action_executed`, que no existe.
- `ui/dialogue/dialogue_panel_test.gd` (fichero de prueba en carpeta de producción).
- `Interactable` vestigial; su camino físico nunca se validó y ya no se va a validar.
- `SceneOrchestrator.open_loadout()` y `close_skill_tree()` sin llamadores (comentarios ya actualizados; estudiar su eliminación).
- Acción `toggle_inventory` del InputMap sin uso.
- Duplicado `damage_number.tscn` (`ui\` y `ui\combat\`); doble `create_shop_snapshot` y `print` de depuración en la tienda.
- Fuga de la instancia de `SCENE_COMBAT` en `SceneOrchestrator` (mitigada localmente en `combat_production_scene.gd`).
- `docs/athelia_estructura_proyecto_actualizado.md`: nombre antiguo del documento de estructura (el vigente es `athelia_estructura_carpetas.md`).
- Fuera del hito, para el final: CharacterCreation (6 offsets fijos y fondo gris plano sin el estilo del hito), HUD de exploración, combate (`UICombatToken` de tamaño fijo), `main_theme.tres` sin aplicar (fuentes y tema sin decidir), comentario erróneo en `interactive_scene_view.gd:15`.
- Decisión cerrada: F9/quickload en sesión activa queda no operativo; no se vuelve a tratar.

## Sin validar en partida (no es trabajo de código)

- **IA-0b:** Mira sin estamina pasando el turno sigue sin ejercitarse en partida. Un enemigo ya no puede quedarse sin acción: `basic_attack` no cuesta estamina. El camino de pasar turno se ejercitó en IA-2b con un fallo forzado.
- **IA-0c:** `defend` y `recover` de Mira por el camino real (IA-3); los de enemigos quedaron validados en IA-2b. La reserva de IA-1c (defensa o recuperar tras un fallo) solo se ejercitó con simulación en `ia1c_test`.
- Spike 16 (parte B): puntos 4-7 del plan de validación, tooltips `NO_BUDGET`/`NO_SLOTS`, tienda vacía, camino `LOAN_ITEM`.
- Spike 17/18: mochila con más de 20 ítems con redimensionado en caliente.
- Saludo del sheriff de 3 líneas con 6 opciones a 648 de alto (recorte previsto de ~4 px, no observado).
- Idioma inglés de lo tocado en el Spike 15.
- Spike 19b: Party con 2 compañeros y un ítem seleccionado a 1152×648 (margen vertical ≈2 px); un tercer compañero.
- Spike 14 y 24: derrota en un combate lanzado desde narrativa (mismo código que producción) y con 0 o 2 compañeros (solo se probó con `companion_mira`); rescate y muerte permanente de un companion (sin camino jugable).
- Spike 10: camino de fallo del libro (`item_use_failed`) y guardado/carga con Curtido aprendido.
- Spike 21: detalle de Ataque Pesado, refresco ante una mejora externa con la pantalla abierta, contexto PlayerMenu → SkillTree, 1680×1050 de la versión final, lista larga (>15 habilidades).
- Spike 20: el contexto `open_loadout()` (sin llamadores) y los errores de asignación (`LOADOUT_ERROR_*`), que la interfaz no puede provocar porque la lista ya filtra; asignación con un compañero en la party (el Loadout es solo del jugador).
- Spike 22: scroll de la lista de buffs con más de seis, captura en inglés a 1680×1050 y buffs con modificadores reales sobre atributos (los de depuración llevan lista vacía).
- Spike 24: Game Over con arte real de fondo (hoy plano) y captura en inglés a 1680×1050.
- **IA-1b:** `profile_fallback` con `wolf_test` (no hay combate real que lo dispare; solo se cubre `log_error` en `ia1b_test`), y `combat_end.reinforcements` con refuerzos.
- **IA-1a:** refuerzos con estado de IA (se registran con `_register_ai_state()`, no ejercitado en partida); combate con `wolf_test` tras asignarle `beast` (sin aviso de perfil en el Depurador).
- **IA-1c:** refuerzos con decisión de IA (la decisión del refuerzo y su `action_result` en el log) y un combate que termine con el golpe de una IA justo en el cierre (el orden `character_died` → `combat_ended` → `completed` está resuelto con `finish.call_deferred`, validado en combates normales).
- **IA-2b:** confirmar expresamente que la partida final con telemetría desactivada no creó fichero; un perfil `bandit` o `coward` decidiendo en partida (el combate de validación solo tiene `beast` y `soldier`).
