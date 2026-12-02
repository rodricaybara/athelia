# Athelia — Estado actual (hito de rediseño de interfaces cerrado)

*Actualizado: 2026-12-02, tras cerrar y validar IA-5a (`kill_possible` observable y banco de pruebas de combate). Siguiente: IA-5b (equilibrio del escenario).*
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

Spec vigente: `docs/ia_combate_spec_v1_7_1.md`. IA-4: `docs/ia_combate_ia4_spec.md` (informes `docs/ia_combate_ia4a_informe.md`, `ia4b`, `ia4c`; specs `docs/ia_combate_ia4b_spec.md`, `ia4c`). IA-3: `docs/ia_combate_ia3_spec.md` (informes `docs/ia_combate_ia3a_informe.md`, `ia3b`, `ia3c`; specs `docs/ia_combate_ia3b_spec.md`, `ia3c`). IA-2: `docs/ia_combate_ia2_spec.md` (informes `docs/ia_combate_ia2a_informe.md`, `ia2b`). IA-1: `docs/ia_combate_ia1_spec.md` (subfases: `docs/ia_combate_ia1b_spec.md`, `docs/ia_combate_ia1c_spec.md`; informes `docs/ia_combate_ia1a_informe.md`, `ia1b`, `ia1c`). Prerrequisitos de motor: `ia_combate_ia0_plan.md`. Fase 0: `docs/ia_combate_fase0.md`. Versión de la IA: `0.5.1` (`docs/ai_changelog.md`). IA-5: `docs/ia_combate_ia5_spec.md` (informe de 5a: `docs/ia_combate_ia5a_informe.md`).

| Fase | Contenido | Estado |
|---|---|---|
| Fase 0 | Código real y 7 decisiones de diseño | cerrada (2026-11-11) |
| IA-0 (a–d) | Robustez de acciones, combate por turnos, estimaciones y candidatas, datos | **cerrada** (2026-11-14 a 16), informes `docs/ia_combate_ia0<x>_informe.md` |
| IA-1 (a–c) | Contratos, telemetría, `TargetPicker` y gestión de fallos | **cerrada** (2026-11-19 a 25) |
| IA-2 (a–b) | Evaluador `CombatAI`; los enemigos eligen skill y objetivo | **cerrada** (2026-11-26 y 27) |
| IA-3a | Motor de órdenes: `CombatOrders`, `AIDecisionRunner`, Mira con el evaluador y perfil `companion`, señales y telemetría | **cerrada** (2026-11-28), `ia3a_test` 54 OK, resto de pruebas de IA en verde y dos partidas (seis enemigos con Mira, con y sin telemetría): `docs/ia_combate_ia3a_informe.md` |
| IA-3b | Selector de orden en combate (botón y atajo T) | **cerrada** (2026-11-29), `ia3b_test` e `ia3a_test` 54 OK y combates reales: `docs/ia_combate_ia3b_informe.md` |
| IA-3c | Orden por defecto en `Party` y su pantalla, guardado v7 y retirada de `CompanionStrategy` | **cerrada** (2026-11-29), `ia3c_test` 51 OK y validada en partida: `docs/ia_combate_ia3c_informe.md` |
| IA-4a | Moral individual y huida (motor); fuera la moral de grupo | **cerrada** (2026-11-30), `ia4a_test` 69 OK, resto de pruebas de IA en verde y validada en partida: `docs/ia_combate_ia4a_informe.md` |
| IA-4b | Arena y registro de combate ante la huida | **cerrada** (2026-12-01), `ia4b_test` 33 OK, resto de pruebas de IA en verde y validada en partida: `docs/ia_combate_ia4b_informe.md` |
| IA-4c | Contrato de resultados (`CombatResult`, `combat_result_ready`) | **cerrada** (2026-12-01), `ia4c_test` 57 OK, resto de pruebas de IA en verde y cinco partidas: `docs/ia_combate_ia4c_informe.md` |
| IA-5a | `kill_possible` con información observable y banco de pruebas (jugador automático, ejecutor, informe, línea base de armadura 0-12) | **cerrada** (2026-12-02), `ia5a_test` 61 OK, resto de pruebas de IA en verde y dos partidas: `docs/ia_combate_ia5a_informe.md` |
| IA-5b | Equilibrio del escenario (armadura de los objetos o suelo del daño, regeneración, huida del jugador, amenaza) | **siguiente paso** |
| IA-5c | Ajuste de la IA (pesos, órdenes, moral, `coward`) y cierre | pendiente |

## Alcance de lo pendiente

**IA-5b.** Equilibrio del escenario sobre la línea base de 5a (`docs/ia_combate_ia5a_informe.md`): con la armadura actual (12) los enemigos no amenazan; el tramo útil está en armadura 0-3. Decisiones 8 (rangos), 9 (palanca) y 11 abiertas. Después, 5c (ajuste de la IA). Los pendientes marcados «IA-5» están más abajo.

**21c — Árbol visual (propuesto, fuera del hito).** Nodos y líneas de prerrequisitos con un selector «Lista/Árbol» en la cabecera, sobre el `SkillTreeViewModel` del 21 (ya entrega niveles, requisitos y estado). Decidir en la Fase 0 la disposición (por nivel/subcategoría) y qué hace el scroll/zoom.

**24 — Game Over (cerrado, 2026-11-11).** `TitleBackdrop` opaco con título en tono `DANGER`, mensaje de dos líneas y `UIButton` `LG` con foco inicial; `GameOverViewModel` intacto. Limpieza de cierre del hito (trazas, etiqueta de depuración, `.bak`/`.tmp`, comentarios) y arreglo del `TRANSITIONING` atascado del menú principal. Ver `docs/spike_24_game_over.md`.

## Pendientes sin spike asignado

**Motor**
- IA de combate (IA-0a): `DISARMED` del jugador sin probar (hoy consume el turno); `Combat.get_last_attacker()` solo comprobado vacío al terminar; `Skills.can_use` no comprueba `is_unlocked`; el jugador no tiene registrada `skill.attack.stunning_blow` aunque la tecla 3 apunta a ella (da `SKILL_NOT_FOUND`); el HUD (`combat_hud.gd`) emite `combat_action_requested` sin pasar por el controlador (solo cuenta la recuperación de `GameLoop`).
- IA de combate (IA-0b): `EventBus.skill_used` no tiene emisor en `SkillSystem` (emite una señal local del mismo nombre) y el HUD ya no depende de ella; queda por confirmar con la búsqueda 1 de la spec si lo emite otro sitio (si no, la señal está huérfana) y los oyentes de `cooldown_started`/`cooldown_finished`. Ya comprobado: el combate pasa por `Skills.request_use` (`combat_system.gd:_on_execute_combat_action`) y los buffs de sorpresa sobreviven a `combat_started`.
- IA de combate (IA-0c): la evasión y `DefenseModule` solo funcionan para `PLAYER_ID` (el `dodge` de Mira solo da `guaranteed_hit` y no es candidata; spike propio); `threat_thresholds`, la fracción de `costly`, `effect_value` y `self_risk_factor` de `ai_scales.json` son provisionales y `estimate_threat` usa `base_damage` como proxy del arma (IA-5); `test/ia0c_test.gd` deja desactivada la prueba de integración con `GameLoop` (`RUN_GAMELOOP_TEST = false`) y hoy da 64 comprobaciones (antes 67; sin investigar); desde IA-0d comprueba el barrido como el de un atacante no aliado; el barrido de aliado contra `GameLoop` lo cubre `ia0d_test` (bloque F).
- IA de combate (IA-0d): costes y valores de `heavy_attack`, `companion.defend` y `companion.recover`, y el valor 60 del ataque pesado de Mira, son provisionales (IA-5); la rama `AREA` pura no se ejercita (ninguna skill cargada es `AREA`; `sweep` es `MULTI_ENEMY`); `warrior_base` y `warrior_weak` tienen la misma vida (60) y solo difieren en la estamina.
- IA de combate (IA-1a): `Combat.get_combatant_ids()` duplica la lógica de bandos de `_get_opponents()` (unificarlas); valores de los perfiles y `threat_hint` provisionales (IA-5), `coward` sin asignar; `estimate_threat()` ignora el bando del observador; la línea de log `estado de IA` repite el id del perfil (cosmético).
- IA de combate (IA-1b): el primer combate de cada ejecución paga ~0,3 s de git (solo depuración; opcional precalentar `get_git_info()` desde el menú); sin `build_info.json` para exportaciones (git no disponible fuera del editor); `profile_id` y `used_fallback` del jugador van a `null` (sin IA del protagonista); `combat_rng_seed` es `null` (el RNG de combate es el global y `SkillRoller` no expone la semilla).
- IA de combate (IA-1c): en el log, el OK de un reintento recuperado tiene `event_seq` menor que el STALE que lo causó (la IA reacciona dentro de la misma emisión); se correlaciona por `decision_seq`/`request_id`; arreglo opcional: crear el registrador antes que las IA en `combat_production_scene.gd`; el test no cubre la integración con `GameLoop` (la cubren las partidas reales).
- IA de combate (IA-4a): con los umbrales reales los soldados casi nunca huyen (medido en 5a: ≈4 % de los enemigos del bosque; los bandidos sí, 73 % en `lair_stealth`) (IA-5); `is_leader` va por definición (un líder único necesita su propio `.tres`) y ninguno lo tiene.
- IA de combate (para IA-5): el guerrero sano nunca defiende y el bandido sano elige entre las cinco candidatas; `beast` (5) queda por debajo de `bandit` (10) en flexibilidad; jugador y Mira tienen la misma amenaza y el preferido se sortea cada turno; basta el mejor grado posible para `kill_possible` (+5) y el daño de Mira (19–26) satura la referencia 10, así que ligero y pesado puntúan igual en daño; la magnitud de las órdenes (+6) supera la flexibilidad de Mira (5); un `recover` parcial compite y recibe `survival_bonus`; el bloque F de `ia2a_test` fija flexibilidad 15. De IA-3a: la orden `defensive` (+6) apenas cambia decisiones; Mira se estanca en 22,5 de estamina y deja de poder usar el ataque pesado; con tres niveles de `hp_state` y `threat` las órdenes empatan a menudo.
- IA de combate (IA-3b): `kill_possible` ya usa solo información observable (corregido en IA-5a, `AI_VERSION` 0.5.1). El aviso de «sin efecto» (naranja, pequeño) se lee poco sobre el mapa; el selector solo cubre un companion.
- UI de combate (para su rediseño): Tab no cambia de objetivo tras pulsar un botón de acción, que se queda con el foco (arreglo: `focus_mode = FOCUS_NONE`); el texto de las acciones desactivadas no se lee. De IA-4b (2026-12-01, decidido dejarlo para el rediseño): a 1152×648 con 8 enemigos la fila superior de fichas queda casi fuera de pantalla (hipótesis sin verificar: `_rescale_enemy_tokens()` mide una columna ya agrandada por las propias fichas y no las encoge); el diseño visual de la huida y de la moral; los enemigos con el mismo nombre no se distinguen; el registro no avisa cuando un combatiente de IA pierde la guardia. De IA-4c: las líneas de la huida del último enemigo y del golpe letal no llegan a verse porque la arena se cierra (pausa o resumen de fin de combate).
- Localización: sin entrada en CSV las claves `..._weak_desc` de las variantes débiles Telmori ni `character_enemy_base_name`.
- Avisos del Depurador anteriores a la IA: `Skill value -5 clamped to 0` (`skill_roller.gd:109`) en una tirada narrativa; `REDUNDANT_AWAIT` en `ia0d_test.gd:54`; `INTEGER_DIVISION` en `skill_roller.gd:142` y `148`; `CONFUSABLE_LOCAL_DECLARATION` en `save_system.gd:497`; `UNUSED_PARAMETER` en `modifier_applicator.gd:123`. Los enemigos muertos siguen registrados en `Skills` hasta acabar el combate y el log anuncia sus cooldowns.
- Progresión de habilidades (observado en una partida de validación de IA-2a, sin investigar): el log dice `effective_value: 60 + 5 (attrs) = 65` y a continuación `threshold 68` (y 84 frente a 88; en IA-3a, 82 frente a 86).
- Progresión (IA-4c): el golpe que termina el combate no cuenta, porque `notify_skill_outcome` llega después de `combat_ended`.
- Narrativa (IA-4c): `combat_result_ready` solo lo consume la telemetría; las escenas aún no reaccionan a quién murió o huyó.
- Equilibrio de combate (IA-5b): `armor_rating = 12` del jugador y de Mira (casco 3 + cuero 5 + escudo 4) lleva el 94–99 % de los impactos enemigos al mínimo de 1: 100 % de victorias y 83–87 % de PV finales. Medido en 5a: 50 % de victorias con armadura 1, 78 % con 2, 96 % con 3, 100 % desde 4; los combates duran 11–13 rondas con cualquier armadura; el golpe pesado del grupo sale 2-3 veces por combate (límite de estamina); Mira casi nunca defiende ni se recupera con armadura ≥ 4. Condiciona cualquier estimación de amenaza. Con IA-0b además: valor de `combat_regen_per_round` (10 por defecto) y conversión de cooldown (`int()`); el umbral de huida del jugador es `20 + 10 × enemigos` de estamina (80 contra 6, 50 contra 3), así que huir de un grupo grande es muy difícil o imposible (comprobar la estamina máxima real al ajustar).
- Combate/Loadout (replantear con el combate): `skill.combat.defend`/`flee` sin `.tres`; ids hardcodeados en el controlador (`combat_defense` → defend, `combat_scape` → flee, `SPECIAL_ACTIONS`); sin skill COMBAT con tag `escape`; el HUD muestra vacíos los slots de Defensa y Huida con el loadout actual (la tarjeta de Huida del Loadout dice «Acción de combate»); preselección de Defender/Esquiva/Huida; el combate solo lee el loadout del jugador (`PLAYER_ID`); `SLOT_KEYBIND_LABEL` vive en `CombatHudViewModel` (moverlo a un sitio compartido).
- Una skill aprendida con requisitos no cumplidos se puede asignar y sale atenuada en el HUD; la lista del Loadout no muestra disponibilidad.
- `fireball` (tags `magic`, `ranged`) no es asignable a ningún slot (ya sin coste de `focus`: la magia no está diseñada).
- Teclas F y G de consumibles sin acción en el InputMap (la etiqueta se muestra igualmente).
- `CombatLootSpawner.spawn_pending_loot()` solo se llama desde `scenes/exploration/exploration_test.gd`, y `combat_loot_bag_spawned` solo lo escucha esa escena de prueba: el botín no aparece en producción ni hay quién cree la bolsa visible. Decidir dónde se llama en el flujo real (al volver a exploración tras la escena de victoria) y quién la crea. No depende de la IA de combate.
- `ItemCharacterIntegration` es código muerto (el autoload `Bridge` es `item_character_bridge.gd`).
- `PartyManager._register_in_systems()` conserva un acceso privado (`_entity_skills.get(...).keys()`): falta un listador público en `SkillSystem`.
- Las mejoras de habilidad (`skill_values`) de los companions no se guardan (detectado en IA-3c).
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
- `PARTY_*`: el mensaje «Equipado en Jugador» usa nombre genérico.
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
- **IA-0c:** `defend` y `recover` de Mira por el camino real (en las partidas de IA-3a fueron candidatas y no salieron elegidas); los de enemigos quedaron validados en IA-2b. La reserva de IA-1c (defensa o recuperar tras un fallo) solo se ejercitó con simulación en `ia1c_test`.
- **IA-3b:** combate sin companion (sin selector) y texto de «protagonista caído» en pantalla (ambos cubiertos por `ia3b_test`).
- **IA-3a:** rechazo de un cambio de orden fuera de la selección del jugador en partida (cubierto por `ia3a_test`); que con la telemetría desactivada no se cree ningún fichero (solo se comprobó el Output).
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
- **IA-1a:** refuerzos con estado de IA (se registran con `_register_ai_state()`, no ejercitado en partida); combate con `wolf_test` (sin aviso de perfil en el Depurador).
- **IA-1c:** refuerzos con decisión de IA (la decisión del refuerzo y su `action_result` en el log) y un combate que termine con el golpe de una IA justo en el cierre (el orden `character_died` → `combat_ended` → `completed` está resuelto con `finish.call_deferred`, validado en combates normales).
- **IA-2b:** un perfil `coward` decidiendo en partida.
- **IA-4a:** umbrales reales de moral, perfil `coward`, `leader_died`, `BROKEN` con `can_flee = false`, moral de un refuerzo y golpe grande causado por un tick.
- **IA-4b:** línea «empieza a flaquear» en pantalla (no se llegó a mirar); retícula al huir el objetivo actual; combate siguiente o refuerzo sin huecos; líneas de recuperar (aliento y salud, solo cubiertas por `ia4b_test`).
- **IA-5a:** series con otras órdenes de Mira (decisión 6; pasan a 5c) y series con armadura 0 y 3 con el informe de daño aplicado (los logs ya lo permiten; solo hay que regenerar el informe).
- **IA-4c:** muerte por tick y protagonista caído por tick (ningún contenido aplica `bleeding`; solo `ia4c_test`), refuerzos en el resultado y huida con Mira incapacitada.
