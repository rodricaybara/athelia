# Spike 27d — Parches «buscar → sustituir» (core y documentación de cierre del Spike 27)

Cada parche indica fichero, ancla (aparece **una sola vez**; comprobar con `Select-String`) y texto de sustitución. «Línea completa» = sustituir la línea entera cuyo inicio se da. Los ficheros de documentación están en el proyecto de Claude y en el repo; aplicar en ambos.

---

## 0. Core: `core/skills/skill_progression_service.gd`

Se entrega el fichero completo en `27d/core/skills/skill_progression_service.gd`. Equivale a estas 4 sustituciones (cada ancla es única):

1. buscar `	if not _is_challenge_valid(instance, context):` → `	if not _is_challenge_valid(instance, context, entity_id):`
2. buscar `	if not _is_challenge_valid(instance, anti_grind_context):` → `	if not _is_challenge_valid(instance, anti_grind_context, session.entity_id):`
3. buscar `func _is_challenge_valid(instance: SkillInstance, context: Dictionary) -> bool:` → `func _is_challenge_valid(instance: SkillInstance, context: Dictionary, entity_id: String) -> bool:`
4. buscar `	# El reto debe superar el 50% del valor actual de la skill` → `	# El reto debe superar el 50% del valor actual de la skill DE LA ENTIDAD que aprende`
   y buscar `	var current = float(_character_system.get_skill_value(PLAYER_ID, instance.definition.id))` → `	var current = float(_character_system.get_skill_value(entity_id, instance.definition.id))`

Comprobación: `Select-String -Path core\skills\skill_progression_service.gd -Pattern '_is_challenge_valid'` debe dar 3 líneas con `entity_id`/`session.entity_id`.

---

## 1. `athelia_historial_spikes.md`

**1a.** Buscar (línea completa): `## Spike 27 — Ventana de habilidades (27a, 27b y 27c)`
Sustituir: `## Spike 27 — Ventana de habilidades (27a, 27b, 27b-2, 27c y 27d)`

**1b.** Buscar (final del párrafo de la 27c): ``y validada en partida. Informe: `docs/habilidades_27c_informe.md`.``
Sustituir por ese mismo texto seguido de dos saltos de línea y:

```
**27b-2 y 27d, cierre** (2026-12-10 y 2026-12-11): la 27b-2 guarda la clave opcional `skill_values` de cada compañero (`SAVE_VERSION` sigue en 7; `CharacterSystem.restore_skill_values()` fusiona e ignora ids fuera del catálogo). La 27d completa la ventana: pie de detalle en la columna derecha (`SkillDetailCard`: icono, nombre, %, descripción, probabilidades Éxito/Especial/Crítico leídas de `SkillRoller`, «Atributos relacionados», motivo de «no entrenable» y botón Entrenar; las técnicas sin Entrenar), Entrenar gratuito e ilimitado también al 0 %, y destello de la celda cuando sube una habilidad (ids calculados en el ViewModel). Se retiran LIST, Comparar, filtros y `SkillCard`. Único cambio de core: `_is_challenge_valid` comparaba con el valor del jugador al entrenar a un compañero; ahora recibe el `entity_id`. La spec decía «acelera la mejora», pero el código sube el umbral (mejora más lenta): se usa el texto neutro «Atributos relacionados» y las reglas de creación y mejora pasan al spike de profesiones. Informes: `docs/habilidades_27b2_informe.md` y `docs/habilidades_27d_informe.md` (spec: `docs/habilidades_ventana_spec.md`).
```

---

## 2. `athelia_ui_architecture.md`

**2a.** Fila de SkillTree de «Referencia de pantallas existentes»: sustituir la **línea completa** que empieza por ``| SkillTree | `skill_tree_viewmodel.gd` / `skill_tree_screen.gd` (+ `skill_card.gd`, `SkillCard`) |`` por:

```
| SkillTree | `skill_tree_viewmodel.gd` / `skill_tree_screen.gd` (+ `skill_grid_view.gd` `SkillGridView`, `skill_icon_cell.gd` `SkillIconCell`, `skill_detail_card.gd` `SkillDetailCard`) | Rediseñada en los Spikes 21 y 27 (informes `docs/habilidades_27c_informe.md` y `docs/habilidades_27d_informe.md`; spec `docs/habilidades_ventana_spec.md`). `Backdrop` + `Frame` (`UIPanel` OVERLAY con marco, tope 1400×820). Cabecera con selector de entidad (‹ nombre ›) y cierre. **Rejilla layout C:** las seis áreas generales en 3×2 y, a la derecha, «Armas y magia», «Otras habilidades» (solo si la entidad tiene habilidades que ningún bloque cita) y, como **pie**, la tarjeta de detalle (`SkillGridView.set_side_footer()`, estiramientos 1.0 / 0.45 / 2.0). Cada habilidad es un `SkillIconCell` (icono o siglas provisionales, % debajo, atenuada con «—» si está bloqueada, marca de técnica); el foco del teclado **selecciona** (el detalle y Entrenar siempre actúan sobre lo mostrado). Áreas y `known_filter` de «Armas y magia» en `data/ui/skill_areas.json`. `SkillDetailCard` (pasivo, recibe texto traducido): icono, nombre, %, descripción, probabilidades Éxito/Especial/Crítico (de `SkillRoller.get_grade_probabilities()`, sin recalcular), «Atributos relacionados», motivo de «no entrenable» y botón Entrenar (`SECONDARY` si está deshabilitado); una técnica solo muestra etiqueta y descripción. **ViewModel:** datos tipados `GridCell`, `GridBlock`, `SkillDetail`, `EntityData`, `TrainResult`; estado `grid_blocks`, `selected_grid_id`, `grid_changed_ids`, `grid_flash_ids`; intenciones `open`, `request_close`, `request_select_entity`, `request_step_entity`, `request_select_grid_skill`, `request_train_selected_skill` y consultas `grid_cell`, `selected_detail`, `detail_for`. Entrenar usa `SkillProgression.execute_learning_session(…"PRACTICE")` (gratuito, ilimitado, funciona al 0 %) y entrega `TrainResult`; la comparación anti-grinding usa el valor de la entidad entrenada. Razones de `changed`: `opened/entity_changed/selection/grid/grid_values/training_done/error/closed`; `grid` repinta la estructura y `grid_values` actualiza celdas en sitio sin perder selección ni foco. **Destello:** `grid_flash_ids` lleva los ids que subieron en la entidad mostrada (solo con `grid`/`grid_values`; ni al abrir, ni al cambiar de entidad, ni al cambiar de idioma) y la celda lo anima con un tween propio cancelado en `_exit_tree()`. Esc cierra (`ui_cancel`), `closed` sin auto-liberarse; cambio de idioma en caliente. Textos `SKILL_TREE_*` (`skill_tree.csv`) y `SKILL_<ID>_NAME/_DESC` y `SKILL_AREA_*` (`skills.csv`). Comparar y filtros retirados (aplazados). |
```

---

## 3. `athelia_referencia_sistemas.md`

**3a.** Buscar (línea completa): `## ItemCharacterBridge`
Sustituir por la sección siguiente **seguida de una línea en blanco y de `## ItemCharacterBridge`**. (Si el proyecto ya contiene «Habilidades generales» y «Cómo añadir una habilidad» por las fases 27b y 27b-2, fusionar con ese texto en lugar de duplicar.)

```
## Habilidades generales y ventana de habilidades (Spike 27)

Spec: `docs/habilidades_ventana_spec.md`; informes `docs/habilidades_27a_informe.md`, `27b`, `27b2`, `27c` y `27d`.

- **Catálogo:** 27 habilidades generales (23 `.tres` en `data/skills/general/<área>/` + 4 de exploración reutilizadas). `base_success_rate` es interruptor de progresión (`> 0`), valor al aprender de un libro y **valor inicial de materialización**. Las áreas y los iconos viven en `data/ui/skill_areas.json` (categoría y subcategoría de `SkillDefinition` son enums cerrados); «Armas y magia» lleva `known_filter` y `materialize: false`.
- **Materialización:** `SkillMaterializer.materialize(entity_id)` (valor primero, instancia después; idempotente; nunca sobrescribe) y `SkillSystem.ensure_skill_instance()`. Enganches: creación del jugador, `SaveSystem.load_save_state` tras restaurar `skill_values` y `PartyManager._register_in_systems`; nunca en `register_entity` (los enemigos no se materializan). `SkillMaterializer.load_areas()` es el lector público que reutiliza la UI.
- **Guardado de compañeros:** cada miembro de `party_members` guarda la clave **opcional** `skill_values` (`SAVE_VERSION` sigue en 7). `CharacterSystem.restore_skill_values(entity_id, values) -> int` fusiona (los guardados ganan) e ignora ids fuera del catálogo; `PartyManager.load_save_state` restaura y luego materializa. Un compañero que sale del grupo y vuelve pierde sus mejoras (no hay reserva).
- **Entrenar (27d):** `SkillProgression.execute_learning_session()` con `LearningSession.create(entity, skill, source_level, "PRACTICE")`. `_is_challenge_valid(instance, context, entity_id)` compara el reto (`opposed_value`) con el **50 % del valor de la entidad que aprende** (antes, siempre el del jugador). Mejora si la tirada supera el umbral (los atributos relacionados lo **suben**: la mejora es más lenta, no más rápida).
- **Cómo añadir una habilidad general (solo datos):** (1) `.tres` `SkillDefinition` en `data/skills/general/<área>/` con `id`, `name_key`, `description_key`, `base_success_rate`, `attribute_weights` (claves en minúscula, suma 1.0); (2) claves `…_NAME` y `…_DESC` en `localization/skills.csv`; (3) su `skill_id` en la lista de un área de `skill_areas.json`; sin ningún cambio de código. Una habilidad que ningún bloque cita pero que la entidad tiene aparece en «Otras habilidades». La prueba de integridad exige hoy `base_success_rate` 1–100 y exactamente 27 generales. Prueba en vivo: `tools/prueba_extensibilidad_27d.ps1`.
```

**3b.** (solo si el apartado «Guardado» no menciona ya `skill_values` de compañeros) Buscar (inicio de línea): `- Las opciones del jugador (idioma, pantalla completa, volúmenes) **no** van en el guardado de partida`
Sustituir por la línea siguiente + salto de línea + el texto buscado:
```
- Compañeros: `party_members` guarda además la clave opcional `skill_values` (una partida sin ella carga como antes); ver «Habilidades generales y ventana de habilidades».
```

---

## 4. `athelia_lecciones_tecnicas.md`

Buscar (inicio de línea): `- **Un campo de datos con varias funciones se documenta con todas:**`
Sustituir por ese mismo texto completo (la línea entera, sin cambios) seguido de estas líneas nuevas:

```
- **Una clave opcional en el guardado no exige subir `SAVE_VERSION`:** una partida sin ella carga exactamente igual y un build anterior la ignora. La restauración debe **fusionar** sobre lo ya registrado (los guardados ganan) y **filtrar** ids fuera del catálogo, para no crear valores sin instancia (S27b-2).
- **Una validación que compara con «el jugador» falla en silencio cuando la función se extiende a otras entidades:** `_is_challenge_valid` leía `PLAYER_ID` y entrenar a Mira se juzgaba con el valor del jugador. Al reutilizar un camino para otra entidad, buscar las constantes `PLAYER_ID` del camino (S27d).
- **Una spec puede describir un efecto al revés del código:** «acelera la mejora» frente a un umbral que sube con los atributos. Se comprueba el signo contra el código antes de escribirlo en pantalla; mientras no se decide la regla, texto neutro (S27d).
```
Buscar (inicio de línea): `- **La réplica de la creación del personaje del banco no pasa por los enganches nuevos:**`
Sustituir por esa línea completa + :
```
- **Una acción de pantalla debe actuar sobre lo que se ve:** si el foco del teclado y la selección son estados distintos, «Entrenar» puede actuar sobre otra habilidad que la mostrada; la selección sigue al foco y la View no guarda un segundo estado (S27d).
- **Un destello se calcula donde están los datos, no donde se pinta:** el ViewModel compara el valor anterior y el nuevo **de la misma entidad** y entrega los ids; no se destella al abrir, cambiar de entidad ni al retraducir, y el tween se cancela en `_exit_tree()` (S27d).
- **Una prueba en vivo que modifica el repo lo restaura por copia byte a byte (en `finally`) y no con `git checkout`**, que descartaría cambios sin confirmar del usuario; imprime `git status --porcelain` antes y después y no se combina con la prueba de integridad si crea datos que la incumplen (una general al 0 %) (S27d).
```

---

## 5. `estado_actual.md`

**5a.** Buscar: `(hito de interfaces y Spikes 25, 26, 27b y 27c cerrados)` → `(hito de interfaces y Spikes 25, 26 y 27 cerrados)`

**5b.** Buscar: `*Actualizado: 2026-12-10, tras el Spike 27c (` → ``*Actualizado: 2026-12-11, tras el Spike 27d (detalle completo, Entrenar y cierre de la ventana de habilidades; informe `docs/habilidades_27d_informe.md`; pendiente de validar en partida). Antes: 2026-12-10, tras el Spike 27c (``

**5c.** Buscar: ``y `docs/habilidades_27c_informe.md`.`` (la que sigue a «27b2_informe.md»: ``` `docs/habilidades_27b2_informe.md` y `docs/habilidades_27c_informe.md`.```) → ``` `docs/habilidades_27b2_informe.md`, `docs/habilidades_27c_informe.md` y `docs/habilidades_27d_informe.md`.```

**5d.** Buscar: `implementada, pendiente de validación (docs/habilidades_27b2_informe.md)` → ``**cerrada** (2026-12-10): `save_system_test` 20/20 (`docs/habilidades_27b2_informe.md`)``

**5e.** Fila de la 27d: sustituir la **línea completa** que empieza por `| 27d Detalle completo |` por:
```
| 27d Detalle completo | `SkillDetailCard` como pie de la columna derecha (probabilidades de `SkillRoller`, atributos relacionados, motivo, Entrenar), Entrenar gratuito e ilimitado también al 0 %, destello en `skill_improved`, `_is_challenge_valid` con el `entity_id` entrenado (core, 4 líneas), retirada de LIST/Comparar/filtros/`SkillCard`, prueba de extensibilidad en vivo, documentación de cierre | implementada (2026-12-11); **pendiente de validar** (tests, banco y partida; `docs/habilidades_27d_informe.md` §5) |
```

**5f.** Buscar (línea completa): `**Rejilla de habilidades (Spike 27c)**` → `**Ventana de habilidades (Spikes 27c y 27d)**`

**5g.** Sustituir la línea completa que empieza por ``- Informe `docs/habilidades_27c_informe.md`. La pantalla solo muestra la rejilla`` por:
```
- Informes `docs/habilidades_27c_informe.md` y `docs/habilidades_27d_informe.md`. La pantalla tiene rejilla + detalle completo + Entrenar; Comparar, filtros y la lista se retiraron (aplazados por la spec). Si se borraron las claves huérfanas con `tools/limpiar_claves_27d.ps1`, anotar aquí el resultado.
- **Spike de profesiones (pendiente de fijar):** reglas de creación y de mejora en partida (la ventana no promete «acelera la mejora»: en el código los atributos relacionados suben el umbral; la mejora real es por libro, entrenador o tirada inversa), Curtir y Forzar cerraduras como generales de Manipulación y la regla de integridad (1–100 y exactamente 27 generales) frente a una general al 0 %.
- Entrenar es gratuito e ilimitado (decisión de diseño sin revisar: coste o límite, pendiente).
- Prueba de extensibilidad en vivo: `tools/prueba_extensibilidad_27d.ps1` (no se debe pasar la prueba de integridad con sus datos temporales).
```

**5h.** Sustituir la línea completa que empieza por ``- Prueba de extensibilidad (añadir una general solo con datos) sin ejecutar`` por:
```
- Prueba de extensibilidad (añadir una general solo con datos): script preparado en la 27d (`tools/prueba_extensibilidad_27d.ps1`); anotar aquí o en el informe 27d §5 el resultado de su ejecución.
```

**5i.** Borrar (sustituir por nada, junto con su salto de línea) la línea completa que empieza por ``- No actualizado a propósito: `athelia_ui_architecture.md` y `athelia_referencia_sistemas.md` ``.

**5j.** Borrar la mención obsoleta: en la línea que empieza por ``- Siglas repetidas (ES ×3`` no hay nada que cambiar; las claves `SKILL_TREE_VIEW_GRID/LIST` ya no existen en `skill_tree.csv` (la línea que las citaba es la de 5g).

---

## 6. `docs/habilidades_ventana_spec.md`

**6a.** Buscar: `- **27d:** detalle completo, Entrenar (con la corrección de `_is_challenge_valid`), destello, retirada de la lista antigua, prueba de extensibilidad en vivo, validación en partida y documentación de cierre. Prompt: `docs/habilidades_27d_prompt.md`.`
Sustituir: ``- **27d (implementada, pendiente de validar):** detalle completo, Entrenar (con la corrección de `_is_challenge_valid`), destello, retirada de la lista antigua, prueba de extensibilidad en vivo y documentación de cierre. Informe: `docs/habilidades_27d_informe.md`.``

**6b.** Buscar (en el principio 3): ``la ventana lo describe así («Acelera la mejora de»), igual que la creación de personaje.``
Sustituir: ``la ventana lo muestra como «Atributos relacionados», sin prometer aceleración (el código sube el umbral: la mejora es más lenta; la regla se revisa en el spike de profesiones).``

Recordatorio: copiar al repo `docs/` la spec y los prompts 27a–27d.
