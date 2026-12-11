# Spike 27d — Detalle completo, Entrenar y cierre de la ventana de habilidades: informe de cierre

Estado: **cerrado** (2026-12-11): tests, banco, extensibilidad, integridad y validación manual en partida confirmados por Fernando. Spec vigente: `docs/habilidades_ventana_spec.md`. Antecedentes: 27a, 27b, 27b-2, 27c.

> **Cómo se validó.** El código se preparó sin Godot (análisis estático con `gdparse`) y Fernando ejecutó después todas las pruebas de §5 y la validación manual en partida; los resultados están en la columna «Resultado».

## 1. Resultado

La pantalla del árbol de habilidades conserva la rejilla de la 27c (layout C) y añade, como **pie de la columna derecha**, una tarjeta de detalle completa (`SkillDetailCard`): icono, nombre, %, descripción, probabilidades **Éxito / Especial / Crítico** (de `SkillRoller.get_grade_probabilities()`, sin recalcular) **con el rango de tiradas D100 de cada grado debajo** (p. ej. con 28 %: crítico 1, especial 2-5, éxito 6-28; añadido tras la primera validación manual, con los umbrales públicos de `SkillRoller`), «Atributos relacionados», motivo de «no entrenable» y botón **Entrenar**. Las técnicas de combate (Esquiva) muestran etiqueta y descripción, sin Entrenar.

- **Entrenar** es gratuito e ilimitado, funciona a 0 % (`source_level = max(valor, 20)`) y actúa siempre sobre la habilidad **mostrada** (la selección sigue al foco del teclado).
- **Destello** breve en la celda cuando sube una habilidad de la entidad mostrada; no se produce al abrir, al cambiar de entidad, al reabrir ni al cambiar de idioma.
- **Retirado** lo que dejó latente la 27c: modo `LIST`, Comparar, filtros, pestañas de subcategoría, barras de progreso, `SkillCard` y las claves que ya nadie usa.
- **Core (cambio mínimo, avisado y aprobado):** `SkillProgressionService._is_challenge_valid` comparaba siempre contra el valor del **jugador**; ahora recibe el `entity_id` de la entidad entrenada.

## 2. Fase 0 (resumen)

- `_is_challenge_valid` (`skill_progression_service.gd`, ≈ línea 314) leía `get_skill_value(PLAYER_ID, …)`: entrenar a Mira comparaba contra el valor del jugador. Dos llamadores (`_process_improvement_rolls` ≈ 124 y `execute_learning_session` ≈ 170). Confirmado y corregido.
- La spec decía que `attribute_weights` «acelera la mejora». **El código dice lo contrario** (los atributos suben el umbral: mejora más lenta). Decisión de Fernando: la ventana usa el texto neutro «Atributos relacionados» y no se toca ninguna regla; cómo mejora un personaje en partida (libro, entrenador, tirada de mejora inversa) y el uso de los pesos en la creación se tratan en el spike de profesiones.
- El conjunto de `SkillTreeViewModel` que ya no tenía consumidor tras retirar el conmutador (LIST, Comparar, filtros, `SkillData`/`EffectData`/`PrereqData`/`CostData`/`TierGroup`/`ComparisonRow`) era código latente cubierto solo por el test.
- Claves `SKILL_FILTER_*`, `SKILL_META_*`, `SKILL_TARGET_*`, `SKILL_RANGE_*`, `SKILL_EFFECT_*` y `SKILL_SUBCATEGORY_*` de `translations.csv`: posible huérfano; se borran con un script que las busca antes (§3).

## 3. Ficheros

Todos bajo `27d/` con la ruta del repo. Orden de aplicación: nuevos → sustituidos → core → borrados.

**Nuevo:** `ui/skill_tree/skill_detail_card.gd` (`SkillDetailCard`).
**Sustituidos (completos):** `ui/skill_tree/skill_tree_viewmodel.gd`, `skill_tree_screen.gd`, `skill_tree_screen.tscn`, `skill_grid_view.gd`, `skill_icon_cell.gd`, `localization/skill_tree.csv`, `test/test_skill_grid_viewmodel.gd`.
**Core:** `core/skills/skill_progression_service.gd` (4 líneas; ver `docs/habilidades_27d_parches.md`).
**Borrar:** `ui/skill_tree/skill_card.gd` y `skill_card.gd.uid`.
**Herramientas:** `tools/limpiar_claves_27d.ps1` (limpieza de claves huérfanas, con `-DryRun`), `tools/prueba_extensibilidad_27d.ps1` (prueba en vivo; restaura el repo byte a byte).

## 4. API y contratos (para `athelia_ui_architecture.md`)

### SkillTreeViewModel
- Estado público: `entities`, `selected_entity_id`, `grid_blocks: Array[GridBlock]`, `selected_grid_id`, `grid_changed_ids`, **`grid_flash_ids`** (ids que **subieron** de valor en la entidad mostrada; se vacía tras emitir), `train_result`, `error_message`.
- Datos tipados: `GridCell { skill_id, name_key, description_key, value, icon, locked, technique }`, `GridBlock { block_id, name_key, kind, cells }`, **`SkillDetail { skill_id, name_key, description_key, icon, value, locked, technique, has_odds, odds_success/special/critical (int %), range_success/special/critical (Vector2i de tiradas; (0, -1) = ninguna), attribute_ids (por peso desc.), show_train, can_train, reason_key }`**, `EntityData`, `TrainResult`.
- Intenciones: `open(entity_id)`, `request_close()`, `request_select_entity(id)`, `request_step_entity(±1)`, `request_select_grid_skill(id)` (sin efecto si ya está seleccionada), **`request_train_selected_skill()`**; consultas `grid_cell(id)`, `selected_detail()`, `detail_for(id)`.
- Razones de `changed`: `opened`, `entity_changed`, `selection`, `grid` (estructural), `grid_values` (en sitio), `training_done`, `error`, `closed`. Desaparecen `tab`, `filter_changed`, `mode_changed`, `view_mode`.
- Motivo de «no entrenable» por prioridad: requisitos → profesor → sin progresión (`REASON_PREREQS/TEACHER/NO_PROGRESSION`); sin instancia = `REASON_TEACHER`. Entrenar una técnica o una no progresable → `SKILL_TREE_ERROR_NO_PROGRESSION`; una bloqueada → `SKILL_TREE_ERROR_SKILL_LOCKED`.
- El % de la rejilla y del detalle sale de `Characters.get_skill_value()`; las probabilidades, de `SkillRoller` con ese mismo valor.

### Componentes de pantalla
- `SkillDetailCard` (pasivo): `set_icon_px()`, `show_empty(hint)`, `show_skill(Dictionary)`, `show_feedback(text, color)`, `hide_feedback()`; señal `train_pressed`. Texto ya traducido; no accede a autoloads.
- `SkillGridView`: `set_side_footer(Control)` (la tarjeta se coloca al final de la columna derecha, estiramiento 2.0, junto a «Armas y magia» 1.0 y «Otras» 0.45) y `flash_cells(ids)`.
- `SkillIconCell.flash()`: superposición `COLOR_SUCCESS_SOFT` con tween propio (`ANIM_DURATION_NORMAL` ↑, `ANIM_DURATION_SLOW` ↓), cancelado en `_exit_tree()`.

### Textos
`skill_tree.csv`: fuera 21 claves de la lista; nuevas `SKILL_TREE_DETAIL_ATTRIBUTES`, `SKILL_TREE_DETAIL_ODDS`, `SKILL_TREE_GRADE_SUCCESS/SPECIAL/CRITICAL`, `SKILL_TREE_ROLL_RANGE` («Tirada %s»). Abreviaturas de atributo: `ATTR_ABBR_<ID>` (se conservan).

## 5. Validación

### 5.1 Hecho sin Godot
| Comprobación | Resultado |
|---|---|
| `gdparse` de VM, `SkillDetailCard`, `SkillGridView`, `SkillIconCell`, `skill_tree_screen.gd`, test, `skill_progression_service.gd` y runner embebido de la prueba de extensibilidad | sin errores de sintaxis |
| Diff del core | 4 líneas; anclas únicas; `PLAYER_ID` sigue en uso en otros puntos |
| Claves `tr()` de la View frente a `skill_tree.csv` | revisadas a mano al escribir; comprobadas luego en partida y con `Select-String` |

### 5.2 A ejecutar por Fernando
| Prueba | Qué debe verse | Resultado |
|---|---|---|
| Abrir el editor una vez (nuevo `class_name`, CSV cambiado) | sin errores de carga | correcto |
| `test_skill_grid_viewmodel.tscn` | todo en verde | **62 correctas, 0 fallos** (59 + 3 de rangos de tirada) |
| `test_skill_catalog_integrity.tscn` | 21 correctas, 0 fallos | **21 correctas, 0 fallos**, 13 informativos |
| `run_ia_tests.ps1` | «0 fallos» y «errores de script: 0» en todas | **16 de 16 en verde** (`ia26a` da 142) |
| **Banco** `--scenario=all --n=50 --seed-base=1000` frente a 27b-2 (**idéntico**: 48/2, 49/1, 50/0, 50/0, 50/0 y mismas rondas medias) | desenlace y rondas idénticos en principio; **ojo:** `_process_improvement_rolls` también pasa por `_is_challenge_valid`, así que las mejoras de Mira tras combate ahora comparan con el valor de Mira y no con el del jugador. Si la serie se mueve, es por eso: anotarlo, no es un fallo | **idéntico** a 27b-2 (`after_27b_3`): 48/2, 49/1, 50/0, 50/0, 50/0 y mismas rondas medias |
| `limpiar_claves_27d.ps1` | lista de claves borradas y de las que se conservan por uso | **28 claves borradas** (`SKILL_SUBCATEGORY_*`, `SKILL_FILTER_*`, `SKILL_EFFECT_*`, `SKILL_META_*`, `SKILL_TARGET_*`, `SKILL_RANGE_*`); 0 conservadas |
| `prueba_extensibilidad_27d.ps1` | la general de prueba aparece en su área; la huérfana en «Otras habilidades»; repo restaurado; lista de ficheros tocados | 1.ª ejecución: el catálogo, el área y «Otras habilidades» OK; las 2 comprobaciones de Entrenar fallaron porque la prueba esperaba entrenar una general al 0 %. **Es comportamiento intencionado:** `base_success_rate = 0` ⇒ sin progresión, la habilidad existe al 0 % y solo se aprende por libro o entrenador. Prueba corregida (ahora comprueba Entrenar desactivado y sin cambio de valor); 2.ª ejecución: **CORRECTO** (7 comprobaciones, salida 0). Repo restaurado (sin diferencias) |
| Depurador → Errores | sin avisos nuevos | sin avisos (validación manual de Fernando) |

### 5.3 Manual en partida (hecha y correcta, según Fernando)
Puntos revisados: abrir con `H` y desde el menú del jugador; cerrar con Esc y con X; ratón y teclado (el detalle coincide con la celda); entrenar al jugador y a Mira (umbral con **el valor de la entidad entrenada**); destello; % actualizado en rejilla y detalle; entrenar una general al 0 %; guardar → cargar → reabrir (valores iguales); 1152×648 y 1680×1050; cambio de idioma en caliente (sin destello); técnica (Esquiva) sin botón; altura de la tarjeta a 1152×648 con «Otras habilidades» visible (el cuerpo hace scroll de seguridad). Hallazgo en la primera pasada: las probabilidades confundían sin su rango de tiradas, y se añadió bajo cada grado (con 28 %: crítico 1, especial 2-5, éxito 6-28).

### 5.4 Criterios de aceptación de la spec §9
| Criterio | Estado |
|---|---|
| Seis áreas a la vez, 27 habilidades, icono y % | cumplido |
| Nombre en tooltip y detalle; 0 % visible y seleccionable | cumplido |
| % igual al de la tirada; se actualiza | cumplido (el valor y los rangos se actualizan al entrenar) |
| Sin barras ni desglose | cumplido (barras retiradas) |
| 1152×648 / 1680×1050, teclado, idioma en caliente, Esc | cumplido |
| Sin `Color(...)`, `tr()`, MVVM | cumplido |
| Reglas de creación y progresión intactas | solo cambia el valor de comparación del anti-grinding, ahora de la entidad entrenada (corrección acordada) |
| No se pierde función sin decisión | Comparar y filtros retirados (aplazados por spec; confirmado en el plan) |
| Extensibilidad | cumplido (`prueba_extensibilidad_27d.ps1`, correcta) |
| Entrenar jugador y compañero; umbral de la entidad | cumplido (test en verde y partida) |
| Materialización / compañeros (27b, 27b-2) | sin cambios |

## 6. Decisiones (Fernando)

1. Layout **C**.
2. «Acelera la mejora de» no se muestra: texto neutro «Atributos relacionados»; reglas de creación y de mejora en partida, al spike de profesiones.
3. Corregir `_is_challenge_valid` con `entity_id` (core mínimo + banco).
4. Curtir y Forzar cerraduras en Manipulación: **aplazado** al spike de profesiones.
5. Plan aprobado; Comparar y filtros, retirados.

Decisiones de implementación a revisar: la selección sigue al foco; el destello se calcula en el ViewModel (por diferencia de valores de la misma entidad) y viaja con las razones `grid`/`grid_values`, sin razón nueva; cambiar de entidad sigue limpiando la selección (el test existente lo exige); la tarjeta vive como pie de la columna derecha, no como barra inferior.

## 7. Pendientes

0. **Decisión abierta sobre el borde del especial:** el core cuenta como especial hasta `habilidad / 5` inclusive (con 28 %: tiradas 2-5); Fernando contaba 2-4. Dejarlo o cambiar `SkillRoller.get_special_threshold` es un spike aparte (afecta a combate, narrativa y tests de IA); la ventana lo recogería sola.

1. **Spike de profesiones:** reglas de creación y de mejora en partida (incluida la discrepancia de «acelera»), Curtir y Forzar como generales de Manipulación, y la regla vigente (intencionada): una general con `base_success_rate = 0` existe al 0 %, no es entrenable y se aprende por libro o entrenador (como Curtir en los Telmori). «Tocar instrumento» al 0 % encaja tal cual; la prueba de integridad exige hoy `base_success_rate` 1–100, así que habrá que permitir 0 al añadirla.
2. Coste o límite de entrenamiento (hoy gratuito e ilimitado).
3. Siglas repetidas, arte final de iconos, subcategoría de las 4 generales reutilizadas, `chest_01`, `Buscar −85`, reserva de compañeros y estado de companion sin guardar (fuera de alcance, sin cambios).
4. Si «Otras habilidades» crece, revisar el reparto de alturas de la columna derecha.

## 8. Documentación

Parches «buscar → sustituir» en `docs/habilidades_27d_parches.md` para `athelia_historial_spikes.md`, `athelia_ui_architecture.md`, `athelia_referencia_sistemas.md`, `athelia_lecciones_tecnicas.md`, `estado_actual.md` y la spec. Copiar al repo (`docs/`): `habilidades_ventana_spec.md` y los prompts 27a–27d.
