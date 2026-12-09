# Spike 27a — Fase 0 de la ventana de habilidades: informe

Fecha: 2026-12-09 · Modo: solo lectura (no se ha modificado nada del proyecto) · Base: `docs/habilidades_ventana_spec.md` (spec vigente) y `00_indice.md`.
Método: lectura del código real de `C:\Users\familia\Documents\athelia` y búsquedas por texto; los números de línea son de los ficheros tal como están en disco hoy. No se ha ejecutado el juego: lo que depende de ejecución se marca como «no verificado».

> Nota de entorno: `docs/habilidades_ventana_spec.md` y `docs/habilidades_27a_prompt.md` **no están en `docs/` del disco**; solo viven en el Proyecto de Claude. Conviene copiarlos al repo para que 27b-27d los tengan junto al código.

---

## 0. Resumen (lo que cambia el plan)

1. **No existe un «valor definitivo con bono de atributos».** Las tres vías de tirada (combate, narrativa, objetos del mundo) leen el valor crudo `Characters.get_skill_value()` (= `CharacterState.skill_values[id]`). `attribute_weights` solo interviene en el **umbral de la tirada de mejora** (`SkillProgressionService._get_effective_value`, privado). La pantalla actual muestra ese mismo valor crudo. El principio 3 de la spec se cumple hoy trivialmente (mostrado = tirado), pero **no hay bono que mostrar**: el detalle «atributos que influyen» describe una influencia sobre la *mejora*, no sobre la tirada.
2. **`SkillDefinition` no tiene `from_dict()` ni registry**: es un `Resource` cargado con `load()`. La regla «campo nuevo = `from_dict()` + registry» no aplica a esta clase (sí a las de JSON). La decisión de la spec (áreas/iconos en un JSON de UI) sigue siendo buena, pero por otra razón: `category` y `subcategory` son `@export_enum` cerrados.
3. **`base_success_rate` NO es el valor inicial de un personaje.** El valor inicial sale de `CharacterDefinition.starting_skill_values`. `base_success_rate` hace de (a) interruptor de progresión (`> 0` ⇒ mejorable) y (b) valor por defecto al aprender por libro. La spec lo trata como «valor inicial del catálogo»: hay que decidir si pasa a serlo (D1 lo necesita).
4. **Tirada sin suelo en 0**: con valor 0 el éxito es imposible (no hay suelo en `SkillRoller`). Una habilidad al 0 % **no puede mejorar por uso** (nunca acierta ⇒ nunca genera tick). Sí puede mejorar por **entrenamiento/libro/entrenador** (`execute_learning_session`), siempre que `base_success_rate > 0`.
5. **Hoy casi ninguna habilidad no-combate mejora por uso**: el único canal de progresión por uso es el combate; en narrativa ninguna opción de «Los Telmori» tiene `challenge_level > 0`, y los objetos del mundo llaman a `notify_skill_outcome()`, que descarta todo fuera de combate. Las 27 generales solo subirían con el botón Entrenar, libros o entrenadores.
6. **Materialización (D1)**: no existe un punto único. `register_entity_skills()` es de un solo uso (avisa y sale si la entidad ya existe) y `learn_skill()` emite señales de desbloqueo; hace falta una API nueva en `SkillSystem` (añadir-si-falta, sin señales). Puntos de enganche identificados en §9.
7. **Los ids de habilidad se guardan en las partidas** (`skill_values`, `skills`). Renombrar `skill.exploration.stealth`, `search`, `track`… rompe partidas y escenas narrativas.
8. **Telmori depende de valores concretos del jugador** (Buscar 80, Rastrear 50, Sigilo 60, Percepción 25 en `player_new.tres`) y de que ciertas habilidades **no** existan (Curtido, cerraduras, fuerza bruta). Materializar «a base» sin cuidado cambia la aventura (§5 y §9).

---

## 1. Valor definitivo de una habilidad

### 1.1 Qué lee cada consumidor

| Consumidor | Fichero:línea | Valor que usa |
|---|---|---|
| Combate (tirada real y estimaciones, misma función) | `core/combat/combat_system.gd:658-659` (`_get_roll_params`), tirada en `:376` | `Characters.get_skill_value(entity, skill)` **+** buff `precision_up` (`:662-664`). Sin atributos. |
| Narrativa | `ui/narrative_scene/narrative_scene_viewmodel.gd:225-232` (`_get_effective_skill_value`), tirada en `:139-140` | `Characters.get_skill_value()` (o min/max del grupo con `group_aggregate`) **+ `option.roll_modifier`**. Sin atributos. |
| Objetos del mundo | `core/world_objects/world_object_system.gd:168-172` | `int(valor / interaction.difficulty)` con `clampi(…, 1, 100)`; la interacción no está disponible si el valor es `<= 0` (`:109-111`). |
| `SkillRoller` | `core/combat/skill_roller.gd:106` y `:159` | `clampi(valor, 0, 100)`; crítico = `valor/20`, especial = `valor/5`, pifia ≥ 98 absoluta. |
| Pantalla actual | `core/skills/skill_system.gd:526-527` (`get_entity_skill_snapshot`) → `ui/skill_tree/skill_tree_viewmodel.gd:420` (`current_value`) | `Characters.get_skill_value()` crudo. |

**No hay una función única «valor definitivo».** El punto común es `CharacterSystem.get_skill_value()` (`character_system.gd:316`) → `CharacterState.get_skill_value()` (`character_state.gd:193`, devuelve 0 si falta). Cada vía añade luego sus propios modificadores de situación (buff, `roll_modifier`, `difficulty`).

### 1.2 Dónde sí entra `attribute_weights`
`core/skills/skill_progression_service.gd:350-391` (`_get_effective_value`, privada): `bonus = int(media_ponderada(atributos) × 0,5)` (`ATTRIBUTE_WEIGHT_SCALE`, `:348`), sumado al valor y dividido luego por el modificador de estrés (`:279-280`). Solo se usa para el **umbral de mejora** (`:289`: mejora si `tirada > umbral`). Con atributos de creación 3d6 u 2d6+6 el bono va de 1 a 9 puntos.

### 1.3 Consecuencia para la spec
- Principio 3 («valor mostrado = valor de la tirada, incluido el bono de atributos»): hoy se cumple leyendo `Characters.get_skill_value()`. La parte «incluido el bono» **no existe**.
- §6 «atributos que influyen (`attribute_weights`)» es información válida, pero hay que redactarla como «acelera la mejora», igual que ya hace la creación de personaje (`creacion_personaje_spec.md` D2: «Acelera la mejora de»).
- Dos modificadores de tirada previstos por el diseño **no están conectados**: `pending_skill_modifiers` (ver §11, R7).
- Si se quisiera que el bono de atributos afecte a la tirada, es un cambio de reglas de juego (ver Decisión 1).

---

## 2. Campos reales de `SkillDefinition` y `SkillInstance`

### 2.1 `SkillDefinition` (`core/skills/skill_definition.gd`, `extends Resource`)
`id` (:16) · `name_key` (:17) · `description_key` (:18) · `mode` enum COMBAT/EXPLORATION/DIALOGUE/NARRATIVE, def. EXPLORATION (:20) · `category` enum PHYSICAL/MENTAL/MAGIC/UTILITY, def. PHYSICAL (:21) · `subcategory` enum MELEE/RANGED/EXPLORATION/DIALOGUE/NARRATIVE/ENEMY/NONE, def. NONE (:26) · `costs` (:28) · `base_cooldown` (:29) · `target_type` (:31) · `range_type` (:32) · `effects` (:34) · `tags` (:35) · `base_success_rate` int, def. 0 (:42) · `stress_type` PHYSICAL/MENTAL (:43) · `attribute_weights` (:44) · `prerequisite_requirements` (:54) · `difficulty` (:56) · `max_ticks_per_combat` (:57) · `difficulty_scaling` (:58) · `requires_unlock` (:63).

- **No hay campo de icono** (confirmado: ni en la clase ni en los 29 `.tres`). Tampoco existen imágenes de habilidades en `assets/` ni `data/`.
- **No hay `from_dict()` ni registry**: `SkillSystem._load_skill_from_resource` hace `load(path) as SkillDefinition` (`skill_system.gd:127-128`) y `validate()` (`:135`). `validate()` (`skill_definition.gd:70-94`) solo exige `id` y `name_key` no vacíos; **`description_key` es opcional** y `validate_progression()` (`:101`) **no se llama en ningún sitio** (comprobado por búsqueda).
- `duplicate_definition()` (`:163-185`) copia los campos a mano; no tiene usos en `core/`, `ui/` ni `scenes/`. Un campo nuevo debería añadirse ahí por coherencia.
- `has_progression()` = `base_success_rate > 0` (`:128-129`). Es la clave que activa mejora, ticks, aprendizaje y el botón Entrenar.
- El snapshot que consume la UI (`skill_system.gd:545-567`) enumera los campos a mano: un campo nuevo que deba verse en pantalla exige añadirlo ahí.

### 2.2 `SkillInstance` (`core/skills/skill_instance.gd`, `RefCounted`)
Persistente: `current_cooldown`, `total_uses`, `is_unlocked` (def. `true`, `:302`). Volátil de combate (no se guarda): `ticks_this_combat`, `consecutive_failures`, `pity_triggered`, `marked_for_improvement`. La instancia **no guarda el porcentaje**: vive solo en `CharacterState.skill_values`.

---

## 3. Suelo de la tirada y habilidades al 0 %

- `SkillRoller.roll_skill` (`skill_roller.gd:91-130`): `clampi(valor, 0, 100)` (`:106`). Con 0, `crítico = 0` y `especial = 0`, y `roll <= 0` nunca ocurre ⇒ **solo FALLO o PIFIA; éxito imposible**. Valores negativos: se recortan a 0 con `push_warning` (`:108-109`).
- Con 1-4 %: crítico y especial valen 0 (división entera); el éxito solo es una tirada de 1-4.
- Objetos del mundo sí tienen suelo en 1 (`world_object_system.gd:170`), pero la interacción ni se ofrece con valor `<= 0` (`:109-111`).
- Narrativa y combate **no tienen suelo**. Caso real: `telmori_day2_approach` usa Buscar con `roll_modifier = -85` y `group_aggregate = "best"`: con Buscar 80 (jugador) y 75 (Mira) el valor efectivo es −5 ⇒ 0 ⇒ **éxito imposible** (el aviso «clamped» saldrá en cada tirada). Parece intencionado (la oposición va en el modificador), pero conviene confirmarlo.
- **Mejora por uso con valor 0: no.** Combate: `notify_skill_outcome` → `_handle_success` solo corre con acierto (`skill_progression_service.gd:128-130`), y con 0 % no hay aciertos. Narrativa: `_try_narrative_progression` exige `roll.success` (`narrative_scene_viewmodel.gd:305`).
- **Mejora por sesión de aprendizaje con valor 0: sí**, si `has_progression()`: `execute_learning_session` (`:147-178`) no tira la habilidad y `_attempt_improvement` (`:259-307`) mejora cuando `tirada > umbral`; con umbral bajo mejora casi siempre.
- Una habilidad con `base_success_rate = 0` **no puede mejorar de ninguna forma** (`:164`, `:246`, `:121`). Todas las del catálogo de 27 deben llevar `base_success_rate ≥ 1` (la spec ya fija mínimos de 5).
- Error latente: `_is_challenge_valid` compara siempre con el valor **del jugador** (`:323`, `PLAYER_ID`), también al entrenar a un compañero. No afecta a Mira con las habilidades actuales, pero sí con las 27 si Mira y el jugador difieren.

---

## 4. `skill_values`: inicialización, guardado y carga

### 4.1 Inicialización
- `CharacterState._init` copia `definition.starting_skill_values` (`character_state.gd:91-95`). Es el **único** origen del valor inicial.
- **Jugador**: `CharacterCreationViewModel._create_player_entity` (`character_creation_viewmodel.gd:487`): `Characters.register_entity("player", "player_new")` (`:495`) y luego `skills.register_entity_skills("player", definition.skills)` (`:529`) con el kit explícito.
- **Compañeros**: `PartyManager._register_in_systems` (`party_manager.gd:197-239`): `Characters.register_entity` + `register_entity_skills(companion_id, definition.skills)` (`:220`) y marca todas como desbloqueadas (`:221-224`).
- **Dos registros que deben coincidir**: `CharacterState.skill_values` y `SkillSystem._entity_skills`. Si una skill está en `list_known_skills()` y no en el registro: aviso «Skill '…' not found for entity» (`skill_system.gd:224`) al terminar combate (`SkillProgressionService._process_improvement_rolls` itera `list_known_skills`, `:242-250`). La doc ya lo recoge (`athelia_referencia_sistemas.md:189-191`).

### 4.2 Guardado (`SaveSystem._collect_player_state`, `save_system.gd:147-203`)
`skill_values` se guarda **dos veces** en la partida: dentro de `player_state["character"]` (`CharacterState.get_save_state`, `character_state.gd:318`) y en `player_state["skill_values"]` (`:184`). Además `player_state["skills"]` (`SkillSystem.get_save_state`, `skill_system.gd:573-586`: cooldown, usos, `is_unlocked`). `SAVE_VERSION = 7` (`save_data.gd:8`).

### 4.3 Carga (`SaveSystem._restore_state`, `:304-403`)
1. `Characters.load_save_state("player", …)` (`:318`): si no existe lo registra por `definition_id`; `CharacterState.load_save_state` **reemplaza** `skill_values` entero (`character_state.gd:336-337`).
2. `Skills`: si el jugador no está registrado, `register_entity_skills("player", skills_data.keys())` (`:345`, el universo sale **de las claves del snapshot**) y `load_save_state` (`:347`).
3. `skill_values` otra vez por `set_skill_value` (`:355-356`).
Carga desde el menú = arranque en frío: `SessionReset` (`core/session/session_reset.gd:49-90`) da de baja jugador y compañeros antes. La rama «entidad ya registrada» solo ocurre en pruebas (`test/save_system_test.gd`).
- **Compañeros**: `PartyManager.get_save_state` (`party_manager.gd:263-276`) guarda `resources`, `skills`, `inventory`, `equipment` y **no `skill_values`**; al cargar, `_register_in_systems` los recrea desde la definición (`starting_skill_values`). Las mejoras de Mira se pierden al cargar (pendiente ya anotado en `estado_actual.md:108`).

### 4.4 Partidas anteriores si se añaden habilidades
- Jugador: tras cargar, `skill_values` no contiene las nuevas (valor 0) y `_entity_skills` tampoco (se registra con las claves del snapshot). **Sin avisos** y sin habilidades nuevas: solo faltan. No rompe nada, pero la ventana las vería a 0 / ausentes.
- Compañeros: se reconstruyen desde la definición: recibirían lo que traiga la definición.
- Si una partida guardada contiene un id que ya no está en el catálogo: `load_save_state` lo ignora (`skill_system.gd:598-603`, solo recrea si hay definición) pero el valor sigue en `skill_values` ⇒ aviso «Skill not found for entity» al terminar combate.

---

## 5. Inventario real de habilidades (29 `.tres` en `data/skills/`)

Todos con `id` único (comprobado). Valores iniciales: `starting_skill_values` de `player_new.tres` (P) y `companion_mira.tres` (M). «Tirada narrativa»: usada como `skill_id` en `data/narrative_scenes/*.json`.

### 5.1 Exploración / generales candidatas
| id | mode | category | subcat. | `base_success_rate` | pesos de atributo | P | M | Uso en Telmori |
|---|---|---|---|---|---|---|---|---|
| `skill.exploration.search` | EXPL | MENTAL | EXPLORATION | 35 | INT .7 / SAB .3 | **80** | 75 | `telmori_day2_approach` (mod −85, grupo «best») |
| `skill.exploration.track` | EXPL | MENTAL | EXPLORATION | 35 | INT .5 / SAB .5 | **50** | 60 | `telmori_hills_search_day1` (individual); `telmori_post_ambush_tracking` (3 éxitos, «best») |
| `skill.exploration.stealth` | EXPL | PHYSICAL | EXPLORATION | 30 | DES 1.0 | **60** | 50 | `telmori_lair_approach` (mod −20, «worst») |
| `skill.exploration.perception` | EXPL | MENTAL | EXPLORATION | 40 | INT .4 / SAB .6 | 25 | 60 | `chest_01.tres` (objeto del mundo) |
| `skill.exploration.lockpick` | EXPL | PHYSICAL | EXPLORATION | 35 | DES .7 / INT .3 | — | — | `chest_01.tres` ×3 |
| `skill.exploration.brute_force` | EXPL | PHYSICAL | EXPLORATION | 45 | CON .2 / FUE .8 | — | — | `chest_01.tres` |
| `skill.exploration.tanning` | EXPL | PHYSICAL | EXPLORATION | 15 | DES 1 | — (0) | — | `telmori_sheriff_pelts` (tirada); libro `book_tanning_basics` |
| `skill.exploration.sprint` | EXPL | UTILITY | EXPLORATION | **0** | — | — | — | — |
| `dash` (sin prefijo) | EXPL | PHYSICAL | EXPLORATION | **0** | — | — | — | solo `scenes/player/player.gd:41` (escena heredada) |

### 5.2 Combate (técnicas y ataques)
`skill.attack.light` (40, MELEE; P 80 / M 75) · `heavy` (25, **`requires_unlock = true`**; P 60 / M 60) · `power_strike` (35; P 50) · `bleeding_strike` (40) · `reckless_strike` (40) · `stunning_blow` (35) · `sweep` (30, MULTI) · `ranged` (35, RANGED) · `throw_rock` (35, RANGED, AREA) · `skill.combat.dodge` (**0**, COMBAT/UTILITY, subcat. **EXPLORATION**, P 20 / M 35) · `skill.combat.defend` y `flee` (**0**, subcat. NONE) · `skill.magic.fireball` (**0**, MAGIC) · `skill.companion.defend/recover` y `skill.enemy.*` ×5 (todas 0). Todos los `attack.*` con peso DES/FUE.

### 5.3 Solapes con el catálogo de 27
| Catálogo de la spec | Existente | Observación |
|---|---|---|
| **Esquivar** (5 %, Agilidad) | `skill.combat.dodge` | **No es la misma cosa.** Es una técnica de combate (coste 15 de estamina, enfriamiento 2, efectos BUFF `guaranteed_hit` y `evasion`). Su porcentaje (P 20 / M 35) **no se tira nunca**: la evasión se consume automáticamente cuando el objetivo recibe un ataque (`combat_system.gd:608-610`, `_process_dodge` `:1472`). Hoy el % mostrado en la ventana no significa nada. `base_success_rate = 0` ⇒ no mejora. Está en el kit y el Loadout del jugador (`player_new.tres`, slot `dodge`). |
| **Esconderse / Deslizarse en silencio** (10 % c/u, Sigilo) | `skill.exploration.stealth` (P 60) | Una sola habilidad existente para dos del catálogo. Telmori la tira (`lair_approach`). |
| **Buscar** (25 %) | `skill.exploration.search` (P 80) | Mismo concepto; valores distintos (base 35 / jugador 80 / spec 25). |
| **Rastrear** (5 %) | `skill.exploration.track` (P 50) | Idem. |
| **Percepción** | `skill.exploration.perception` (P 25) | **No listada en la spec**; el catálogo trae Escuchar y Otear. La usa un objeto del mundo. |
| lockpick | `skill.exploration.lockpick` | Sin área en la spec. Lo usan cofres; el jugador nuevo no lo tiene ⇒ esas interacciones no se le ofrecen hoy. |
| tanning | `skill.exploration.tanning` | Sin área. Hoy el jugador **no la tiene** hasta leer el libro: la tirada de las pieles falla siempre y la lectura la **enseña** (`item_character_bridge.gd:166-167`). Si se materializa, `has_skill` pasa a true y el libro pasaría a ser una sesión de mejora, no un aprendizaje. |
| brute_force, sprint, dash | existentes | Sin área en la spec. |

Detalle: el nombre de `skill.exploration.brute_force` **no tiene claves** `SKILL_BRUTE_FORCE_NAME/DESC` en ningún CSV (se vería la clave en bruto). Es un caso real del fallo silencioso descrito en §8.

---

## 6. Funciones de `SkillTreeScreen` / `SkillTreeViewModel` que la spec no menciona

La spec cita selector de personaje (se mantiene) y Comparar (aplazado). Además existe y habría que **conservar o decidir expresamente** (criterio de aceptación: «no se pierde ninguna función sin decisión»):

| Función actual | Dónde | Observación |
|---|---|---|
| **Entrenar** (sin coste ni límite) | VM `request_train_selected_skill` `:304-339` → `execute_learning_session` con fuente PRACTICE y `max(valor, 20)` | **No tiene coste, límite ni enfriamiento**: se puede pulsar sin fin. Con 27 habilidades baratas de subir, es farmeo gratuito. El snapshot trae `training_cost: {}` sin usar (`skill_system.gd:559`). |
| **Comparar** (tabla de la party) | VM `:295-299`, `:591-654`; Screen `_render_comparison` `:523` | Aplazado por la spec. Hoy es una tabla por personaje con una fila por habilidad desbloqueada en alguno. |
| **Selector de personaje** | VM `request_select_entity`/`request_step_entity` `:247-264`; botones < > en Screen | Se mantiene. Jugador + `Party.get_active_members()`. |
| **Requisitos y bloqueo** | VM `_evaluate_trainability` `:473-483`, `PrereqData`, `_compute_tier` `:549`, razones `REASON_PREREQS/TEACHER/NO_PROGRESSION` | La spec los elimina para las generales («sin requisitos ni desbloqueos»); siguen vigentes para combate (p. ej. `attack.heavy` con `requires_unlock`). |
| **Filtros** Todas/Mejorables/Desbloqueadas/Bloqueadas | VM `:67-72`, `:536-544` | No mencionados. |
| **Pestañas por subcategoría** y niveles (`tier`) | VM `:52-53`, `:502-514`, `:517-533` | La subcategoría `NONE` **se oculta** (`:54`, `:513`): las habilidades con `NONE` hoy no se ven en la pantalla. |
| **Detalle de combate**: objetivo, alcance, enfriamiento, coste, efectos/buffs | Screen `_render_detail` `:317-366`, `_make_meta_grid` `:407-431`, `_make_effect_row` `:450` | Es lo que la spec llama «técnicas» (Loadout). |
| **Resultado de entrenamiento** («Mejoró a % → b %», «No mejoró») y errores | VM `TrainResult`, `_fail`; Screen `_show_train_result` `:659` | Claves en `skill_tree.csv`. |
| **Barras de progreso** | `SkillCard`, `_add_detail_bar`, columnas de Comparar | **La spec las quita expresamente.** |
| **Contratos externos** | `open(entity_id)` `:119`, señal `closed` `:22`, Esc `:107-111` | Los usan `SceneOrchestrator.open_skill_tree` (`scene_orchestrator.gd:471-491`) y `PlayerMenuScreen` (`player_menu_screen.gd:176`, atajo `open_skill_tree`). Deben mantenerse. |
| **Refresco por EventBus** | VM `_ready` `:220-221`, `:661-689` | Escucha `skill_improved` y `skill_unlocked`. |

---

## 7. Eventos para refrescar

- `EventBus.skill_improved(entity_id: String, skill_id: String, old_value: int, new_value: int)` (`event_bus.gd:248`). Se emite **solo** desde `SkillProgressionService._attempt_improvement` (`:295`).
- También: `skill_unlocked(entity_id, skill_id)` (`:250`), `skill_improvement_attempted/failed(entity, skill, roll, threshold)` (`:247`, `:249`), `skill_tick_generated`, `skill_pity_triggered`, `skill_unlock_failed`.
- **No se emite evento** cuando el valor cambia por: bono permanente de un objeto (`ItemCharacterBridge._apply_to_skill` → `modify_skill_value`, `item_character_bridge.gd:339-344`), `set_skill_value` al cargar, ni por materialización. `CharacterSystem` no tiene señal de «valor de habilidad cambiado». La ventana abierta no se enteraría de esos cambios. La ventana es modal (se abre desde menú/overlay), así que el impacto práctico es bajo, pero es una decisión (Decisión 9).
- El destello de la spec (§6) puede engancharse a `skill_improved`: lleva todo lo necesario (entidad, id, valores antes y después).

---

## 8. Receta real para añadir hoy una habilidad y qué falla en silencio

### 8.1 Receta (hoy)
1. **`.tres`** en `data/skills/<subcarpeta>/` con script `SkillDefinition`: `id`, `name_key`, `description_key`, `category`, `subcategory`, `base_success_rate > 0`, `stress_type`, `attribute_weights`. El escaneo es **recursivo** (`skill_system.gd:78-123`) y **no requiere tocar código** para entrar en el catálogo.
2. **Claves** `…_NAME`/`…_DESC` en `localization/skills.csv` (`id,en,es`). Es un CSV ya registrado: no hace falta tocar Project Settings; Godot reimporta al guardar.
3. **Para que un personaje la tenga** hay que añadirla en su `CharacterDefinition`: a `skills` (kit, crea la instancia) **y** a `starting_skill_values` (da el %). Esto sí es edición de datos por personaje y **no escala** a 27.
4. **Partidas guardadas**: no se añade solo; ver §4.4.

### 8.2 Fallos silenciosos
| Si falta… | Síntoma | Ruido |
|---|---|---|
| Claves de texto `NAME` | Se ve la clave en bruto (caso real: `brute_force`) | Ninguno |
| `description_key` / clave `DESC` | Detalle sin descripción (`_translate_or_empty`) | Ninguno (`validate()` no lo exige) |
| Entrada en el kit (`skills`) pero valor sí | Aviso «Skill not found for entity» al terminar combate | `push_warning` |
| Valor (`starting_skill_values`) pero no kit | Igual que arriba | `push_warning` |
| Kit sin valor | La pantalla la muestra al 0 %; no entra en `list_known_skills` ⇒ no recibe tiradas de mejora al terminar combate | Ninguno |
| `subcategory` fuera del enum en el `.tres` | Godot no lo impide; la pantalla crea una pestaña nueva (`skill_tree_viewmodel.gd:511-514`) con clave `SKILL_SUBCATEGORY_X` inexistente | Ninguno |
| `subcategory = NONE` | La habilidad **no aparece** en la pantalla actual (`:54`, `:513`) | Ninguno |
| `id` duplicado | La última cargada sobrescribe (`skill_system.gd:140-143`) | `push_warning` |
| `.tres` sin script `SkillDefinition` o `validate()` falso | La habilidad **desaparece del catálogo** | `push_error` |
| `base_success_rate = 0` | Habilidad no mejorable ni en combate ni entrenando | Ninguno |
| Área de la spec (JSON nuevo) | n/a todavía | — |

### 8.3 ¿Se puede añadir una habilidad sin tocar código?
- **Catálogo:** sí (escaneo recursivo, `skill_system.gd:78-123`).
- **Valores:** **no**, hasta que exista D1: la carga de valores es por personaje (`starting_skill_values`). Para cumplir «sin cambios de código» hace falta el materializador que lee el JSON de áreas.
- **Partidas guardadas:** la carga de instancias aprendidas sí es genérica (`skill_system.gd:598-603`), pero no añade nada que la partida no traiga.
- No verificado: comportamiento de `DirAccess` con `.tres` en un **export** del juego (en Godot 4 los recursos exportados pueden aparecer como `.tres.remap`, y `ends_with(".tres")` (`:118`) no los vería). No hay `export_presets.cfg` en el proyecto, así que hoy es teórico.

### 8.4 Prueba mínima de integridad de datos (propuesta para 27b)
Fichero `test/test_skill_catalog_integrity.gd` (`extends Node`, estilo de `test_shop_data.gd`, salida ✓/✗ y `push_error`). **Escanea los ficheros directamente** (no `Skills.list_skills()`, porque el registro oculta los duplicados y los `.tres` que fallan). Comprobaciones:
1. Cuenta de `.tres` en `data/skills/**` = `Skills.list_skills().size()` (detecta cargas fallidas).
2. `id` duplicado entre ficheros.
3. `name_key` y `description_key` presentes **y** existentes en `skills.csv` (o el CSV de la aventura).
4. Cada habilidad general: `base_success_rate ≥ 1`; con área en el JSON; con icono (o declarada «sin icono» → placeholder); pesos de atributo con claves de atributo válidas.
5. JSON de áreas: toda habilidad citada existe; ninguna citada dos veces; avisar de habilidades generales sin área (irán al último grupo).
6. Coherencia de kits: `CharacterDefinition.skills` ⊂ catálogo; `starting_skill_values` ⊂ catálogo; kit sin valor (informativo: hoy lo cumplen Mira, enemigos).
7. Referencias cruzadas: `skill_id` de `narrative_scenes/*.json`, `required_skill` de `world_objects/*.tres`, `learning_data.skill_id` de ítems y `starting_loadout` existen en el catálogo.
Todo lo anterior hoy pasa salvo: claves de `brute_force` (§5) y los valores sin kit de `player_base.tres` (definición heredada, ver R10).

---

## 9. Dónde engancha la materialización (D1) y cómo evitar desincronizar

### 9.1 Pieza nueva necesaria
- `SkillSystem` necesita un método público **añadir-si-falta, sin señales**, p. ej. `ensure_skill_instance(entity_id, skill_id) -> bool` (crea `SkillInstance`, `is_unlocked = true`; no emite `skill_unlocked`). Motivos: `register_entity_skills` avisa y **sale** si la entidad ya existe (`skill_system.gd:172-174`); `learn_skill` (`:461-483`) deja la instancia bloqueada, pasa por `unlock_skill` y emite `skill_unlocked`/`skill_unlock_failed` por cada una (27 señales y 27 trazas).
- `CharacterSystem` no tiene un `has_skill_value` público: se puede usar `get_all_skill_values(id).has(skill)` (`:342`) o añadir el método.
- Un único «materializador» (servicio estático o función en `SkillSystem`) que: (1) toma la lista de ids generales del JSON de áreas; (2) por cada id, si falta el **valor** → `set_skill_value(id, definition.base_success_rate)`; si falta la **instancia** → `ensure_skill_instance`; (3) nunca escribe sobre un valor existente. Las dos mitades son independientes: un valor puede existir sin instancia y al revés.

### 9.2 Puntos de enganche
| Momento | Dónde | Notas |
|---|---|---|
| **Creación del jugador** | `character_creation_viewmodel.gd:529`, justo después de `register_entity_skills("player", …)`, dentro de `_create_player_entity`, **fuera** del `if/elif` (que se salta si ya hay entidad) | Orden: antes de `AdventureStarter.apply` (`:264`), que no toca habilidades. |
| **Carga del jugador** | `save_system.gd:357`, **después** del paso 3 (valores restaurados), antes de `_restore_narrative_state` | Debe ir tras la carga porque `CharacterState.load_save_state` **reemplaza** `skill_values` (`character_state.gd:337`) y porque el bootstrap solo registra las claves del snapshot (`:345`). Cubre partidas antiguas. |
| **Compañeros (nuevos y cargados)** | `party_manager.gd:220-225`, dentro de `_register_in_systems`, tras `register_entity_skills` | Esa función es común a `join_party` (`AdventureStarter.apply`) y a `PartyManager.load_save_state` (`:278`+). Los valores de Mira se rellenan desde su definición cada vez. |
| Registro en frío de `Skills` (`_ready`) | **No recomendado** | `Skills` solo conoce el catálogo; no hay entidades aún. |
| Enemigos | **No** materializar | `narrative_scene_viewmodel.gd:431-437` y `combat_encounter` los registran con `Characters.register_entity`; no deben pasar por el materializador. Por eso el enganche va en los tres puntos explícitos (jugador, compañeros), no en `register_entity` genérico. |

### 9.3 Sincronía de los dos accesores
- Orden recomendado en cada llamada: primero valor (`CharacterSystem`), luego instancia (`SkillSystem`) — ambos idempotentes — para no dejar nunca un valor sin instancia (causa del aviso «Skill not found for entity», que aparece al terminar combate, no al cargar).
- Con cargas en caliente (solo pruebas), el materializador debe poder ejecutarse repetido sin efectos.
- Guardar/cargar: no hay nada nuevo que guardar si `skills` y `skill_values` ya contienen las 27; en la carga, `SkillSystem.load_save_state` recrea instancias de ids presentes en el snapshot (`:598-601`) y el materializador completa el resto.

### 9.4 Efecto en compañeros (Mira)
- Mira hoy tiene 9 habilidades en el kit (7 con valor) y su `skill_values` se reconstruye en cada carga. Con D1 recibiría las 27 al valor base (la spec lo prevé), salvo que se decida darle valores propios.
- **Sus mejoras sobre cualquier habilidad no se guardan** (R6). Con 27 habilidades más y narrativa de grupo (`group_aggregate` hace que **todos** intenten progresión) el problema se amplifica.
- Efectos secundarios de dar a Mira habilidades que no tiene: `group_aggregate = "best"/"worst"` usa el mejor/peor valor del grupo. Con «worst» (p. ej. `lair_approach`, Sigilo −20): hoy min(60, 50) = 50; si Mira tuviera 10 por materialización, el grupo pasaría a 10 − 20 = 0 ⇒ éxito imposible. **D1 solo rellena lo que falta, y Sigilo ya está en el kit de Mira (50), por lo que no cambiaría**; el riesgo existe para habilidades **nuevas** usadas con `worst` y para cualquier habilidad existente que **no** esté en una definición hoy (ver Curtido, Cerraduras).

---

## 10. Discrepancias con la documentación y con la spec

| # | Documento dice | Código real |
|---|---|---|
| 1 | Spec §2.3 / §6: «el valor mostrado es el valor definitivo, **incluido el bono de atributos**» | No hay bono en la tirada; solo en el umbral de mejora (`skill_progression_service.gd:350-391`). |
| 2 | Spec §3: «porcentajes base = valor inicial del catálogo, previsto en `base_success_rate`» | El valor inicial vive en `CharacterDefinition.starting_skill_values`. `base_success_rate` solo activa la progresión y es el valor por defecto del libro (`item_character_bridge.gd:211-216`). |
| 3 | `referencia_skill_definition.md:255-257`: «`base_success_rate` = valor inicial al registrar al personaje» | Falso: `register_entity_skills` no escribe valores (`skill_system.gd:171-205`). |
| 4 | Spec §5: «un campo nuevo en una data class exigiría `from_dict()` y lectura en el registry» | No aplica a `SkillDefinition` (Resource con `load()`); sí aplica a clases JSON (`NarrativeSceneOption`, etc.). La decisión «JSON de UI» se mantiene por el enum cerrado de `subcategory`, no por esto. |
| 5 | Spec §3: «Esquivar ↔ `skill.combat.dodge`» como solape | `dodge` es una técnica con buffs; su % no se tira (`combat_system.gd:608-610`). No son equivalentes. |
| 6 | Spec §3: «`lockpick` y `tanning` no tienen área» (sin más solapes) | Faltan `perception`, `brute_force`, `sprint`, `dash`. |
| 7 | Spec §8: «cambiar valores iniciales de Buscar/Rastrear/Sigilo altera las tiradas de Telmori» | Cambiar `base_success_rate` de esos `.tres` **no** altera nada (Telmori lee `player_new.tres`: Buscar 80, Rastrear 50, Sigilo 60). Se alteran solo si se editan esos valores del personaje. |
| 8 | Spec §6: Entrenar como botón del detalle | Hoy es gratuito e ilimitado (`skill_tree_viewmodel.gd:304-339`). |
| 9 | `character_state.gd:63-65` y `character_system.gd:419-420`: el bono pendiente «se consume en el próximo roll… llamado por WorldObjectSystem/CombatSystem» | Nadie llama a `consume_pending_skill_modifier` (solo existen la definición y el alta en `item_character_bridge.gd:333`). Los bonos «próxima tirada» nunca se aplican. |
| 10 | `world_object_system.gd:200-207` pasa `out_of_combat: true` al notificar progresión | `notify_skill_outcome` descarta todo lo que no sea combate (`skill_progression_service.gd:112-113`): los objetos del mundo no hacen progresar nada. |
| 11 | `athelia_referencia_sistemas.md:189`: «`list_known_skills()` = claves de `starting_skill_values`, no el kit» | Correcto, pero conviene precisar: son las claves de `skill_values` **actuales** (incluye las añadidas luego con `set_skill_value`). |

---

## 11. Riesgos

- **R1 Telmori.** `player_new.tres` tiene valores muy por encima de la spec (Buscar 80 vs 25, Rastrear 50 vs 5, Sigilo 60 vs 10). Si 27b «los lleva a base» se rompen `lair_approach`, `hills_search_day1` y `post_ambush_tracking`.
- **R2 Habilidades que no existen hoy.** Dar valor a Curtido, Cerraduras o Fuerza bruta cambia el juego: las pieles pasan a tener tirada desde el principio, el libro deja de «enseñar» (`has_skill`), y los cofres (`chest_01`) ofrecen interacciones que hoy no ofrecen (`world_object_system.gd:109`).
- **R3 Ids persistidos.** Renombrar ids rompe partidas y escenas. El catálogo de 27 debe **reusar** los ids existentes en los solapes.
- **R4 Esquivar.** Mezclar `dodge` (técnica) con Esquivar (dominio) provoca que un % sin efecto se muestre como habilidad.
- **R5 Pantalla actual durante 27b.** 27b añade 27 habilidades *sin UI nueva*: la pantalla antigua las mostrará en la pestaña de su `subcategory` (`EXPLORATION`) o las ocultará (`NONE`). Hay que elegir cuál para no dejar la pantalla actual rota entre 27b y 27c.
- **R6 Compañeros.** No se guardan sus `skill_values`; se pierden las mejoras en cada carga (conocido).
- **R7 Bonos pendientes nunca consumidos** (§10-9): el valor «definitivo» de la ventana nunca los incluirá porque el motor tampoco.
- **R8 Progresión de las generales.** Sin `challenge_level > 0` en los `.json` y con los objetos del mundo mudos, las 27 solo mejoran por Entrenar/libro/entrenador (§0-5).
- **R9 Sin suelo en la tirada.** Un modificador negativo grande (Buscar −85) anula el éxito y emite aviso en cada tirada. Esto no es nuevo, pero la serie de pruebas antes/después debe contemplarlo.
- **R10 Datos heredados.** `player_base.tres` (definición antigua, 10 habilidades en el kit y 15 valores, 5 sin kit) y `scenes/player/player.gd:41` (`dash`) siguen en el repo; la prueba de integridad los marcará.
- **R11 Entrenar gratuito** con 27 habilidades (§6).
- **R12 Refresco.** Cambios por bonos permanentes o materialización no emiten evento (§7).
- **R13 Serie de pruebas antes/después.** `SkillRoller` admite `set_seed()` (`skill_roller.gd:60-63`), pero la mejora usa `randi_range` global (`skill_progression_service.gd:285`, `:290`) y no es determinista con esa semilla. Existe un banco de combate (`test/tools/combat_sim_runner.gd`, `sim_player.gd`) reutilizable para la parte de combate; la narrativa necesitaría un script de tiradas por escena (no verificado que exista).

---

## 12. Decisiones que debe tomar Fernando antes de la 27b

1. **Bono de atributos en la tirada.** (a) Se deja como está (solo acelera la mejora) y la ventana lo describe así; (b) se aplica a la tirada, lo que es un cambio de reglas que altera el equilibrio de combate y de Telmori. *Recomendación: (a).*
2. **Qué es `base_success_rate`.** ¿Pasa a ser oficialmente el valor inicial de materialización (D1) además del interruptor de progresión y valor del libro? Si sí, documentarlo y corregir `referencia_skill_definition.md`.
3. **Valores del jugador en `player_new.tres`.** ¿Se conservan los valores afinados para Telmori (Buscar 80, Rastrear 50, Sigilo 60, Percepción 25) y D1 solo rellena lo que falta, aunque contradiga «todos empiezan al valor base»? *Recomendación: conservarlos.*
4. **Ids de los solapes.** ¿Se mantienen `skill.exploration.search/track/stealth` como Buscar/Rastrear/Sigilo? Y Esconderse/Deslizarse: ¿una de ellas reutiliza `stealth` y la otra es nueva, o se fusionan? ¿Convención de ids para las nuevas (`skill.general.*` u otra)?
5. **Esquivar.** ¿La técnica `skill.combat.dodge` pasa a «Armas y magia» / técnicas y Esquivar es una habilidad nueva distinta? ¿O se retira el % de `dodge` de la pantalla?
6. **Habilidades existentes sin área:** `perception`, `lockpick`, `brute_force`, `tanning`, `sprint`, `dash`. Para cada una: general (materializa), de aventura (no materializa), técnica de armas y magia, o retirar. Especialmente `tanning` y `lockpick` (R2).
7. **Subcategoría de las 27 mientras exista la pantalla antigua:** `NONE` (ocultas, deja la pantalla antigua como está) o `EXPLORATION` (visibles y mezcladas). *Recomendación: `NONE` hasta 27c.*
8. **Materialización:** (a) aprobar la API nueva en `SkillSystem` (`ensure_skill_instance`) y un materializador único; (b) puntos de enganche de §9.2; (c) qué lista de ids es «general» (¿solo el JSON de áreas?). Si algún contrato cambia, avisar antes de implementar.
9. **Evento de cambio de valor.** ¿Se añade una señal (p. ej. `skill_value_changed`) que cubra bonos permanentes y materialización, o basta con `skill_improved`?
10. **Compañeros.** (a) ¿Mira recibe las 27 al valor base o valores propios? (b) ¿Se corrige ahora (en 27b) que no se guarden sus `skill_values`, o sigue como pendiente aparte?
11. **Entrenar.** ¿Se mantiene gratuito e ilimitado? ¿Se añade coste/límite (aparece `training_cost` vacío en el snapshot) o se aplaza?
12. **Progresión por uso de las generales.** ¿Se acepta que solo suban por Entrenar/libro/entrenador, o se pide habilitar `challenge_level > 0` en escenas y conectar los objetos del mundo (`notify_skill_outcome` fuera de combate)? Esto último es cambio de reglas de progresión (fuera de 27).
13. **Tirada: suelo en 0.** ¿Se acepta que 0 % = éxito imposible? ¿Y el caso narrativo de Buscar −85 (aviso por tirada)?
14. **Serie de pruebas antes/después.** ¿Qué se compara exactamente (combate con semilla, listado de valores por personaje, tiradas narrativas de Telmori por escena) y quién la ejecuta?
15. **Datos heredados:** `player_base.tres` y `dash` (`scenes/player/player.gd`): ¿se limpian en 27b o se dejan fuera de la prueba de integridad?
16. **Dónde viven spec y prompt:** copiar `habilidades_ventana_spec.md` y `habilidades_27a_prompt.md` a `docs/` del repo.
17. **Claves de `brute_force`:** ¿se corrigen en 27b (o se retira la habilidad si se decide en 6)?

---

## 12b. Decisiones tomadas por Fernando (2026-12-09)

Fernando acepta todas las recomendaciones. La 16 ya está hecha (spec y prompt copiados a `docs/`).

| # | Decisión |
|---|---|
| 1 | (a) El bono de atributos solo acelera la mejora; la ventana lo describe así. |
| 2 | `base_success_rate` = valor inicial de materialización, además de interruptor de progresión y valor del libro. Documentar y corregir `referencia_skill_definition.md`. |
| 3 | Se conservan los valores de `player_new.tres`; D1 solo rellena lo que falta. |
| 4 | Se mantienen `skill.exploration.search/track/stealth`. `stealth` = Deslizarse en silencio; Esconderse es nueva. Las nuevas usan `skill.general.*`. |
| 5 | `skill.combat.dodge` sigue como técnica de combate; Esquivar es una general nueva con id propio. |
| 6 | `perception` general; `lockpick`, `brute_force`, `tanning` de aventura (no materializan); `sprint` y `dash` se retiran. |
| 7 | Las 27 usan subcategoría `NONE` hasta la 27c. |
| 8 | Se aprueba `ensure_skill_instance` y un materializador único, enganchado en creación del jugador, carga de partida y `_register_in_systems`. Lista «general» = solo el JSON de áreas. |
| 9 | Aplazado: basta `skill_improved`. |
| 10 | Mira recibe las 27 al valor base. Guardar `skill_values` de compañeros: pendiente aparte, antes de la 27d. |
| 11 | Entrenar sigue gratuito; coste o límite queda como pendiente. |
| 12 | Las generales solo suben por Entrenar, libro o entrenador. |
| 13 | 0 % = éxito imposible se acepta; Buscar −85 no se toca (pendiente confirmar que es intencionado). |
| 14 | Volcado de `skill_values` por personaje, test de integridad y pasada del banco de combate con semilla. |
| 15 | `player_base.tres` y `dash` quedan fuera de la 27b (informativos en el test). |
| 16 | Hecho. |
| 17 | Corregir las claves de `brute_force` en `skills.csv` en la 27b. |

Nota: al retirarse `sprint` y `dash` hay que revisar `scenes/player/player.gd:41` y cualquier referencia antes de borrar los `.tres`.

---

## 13. Límites de este análisis

- Solo lectura y estático: no se ha arrancado Godot ni se han lanzado las pruebas.
- No se han leído `.tscn` salvo el de la pantalla de habilidades (no necesario para estos puntos), ni los scripts de escenas de exploración salvo `exploration_controller.gd`/`player.gd` por referencias.
- No he buscado más usos de `skill_id` fuera de los JSON de `data/narrative_scenes`, `data/dialogue`, `data/interactive_scenes`, `data/world_objects` e ítems indicados; si hay contenido en otras rutas, la lista de §5 podría ampliarse.
- El comportamiento en export (`.remap`) no está verificado.
