# Athelia — Character Creation, fase 26c: informe

*2026-12-09. Etapas 2 (nombre) y 3 (resumen) sobre la misma escena. Spec: `docs/creacion_personaje_spec.md` §8, §6, §11.*

**Estado: implementado y validado por Fernando en partida real** (nombre A y resumen C a 1152×648; runner de pruebas en verde, `ia26a` = 138 OK; sin errores en Output ni en Depurador). Quedan solo las tareas de 26d.

## Fase 0 — qué se comprobó y qué difiere de la spec

| # | Hallazgo (código real tras 26b) | Decisión |
|---|---|---|
| 1 | `get_summary_data()` devolvía solo **ids** (`skill_ids`, `gear_item_ids`). La View no puede resolver nombres sin tocar `Skills`/`Items` (rompe MVVM). | **Cambio aditivo del contrato §5, aprobado:** `skill_name_keys` `{skill_id: name_key}` y `gear_name_keys` `{item_id: name_key}`; la View hace `tr()`. |
| 2 | Registro público de objetos: autoload `Items`: `get_item(id)`, `has_item(id)`, `list_items()`. `ItemDefinition.name_key` es obligatorio. | El ViewModel usa `has_item()` + `get_item().name_key`. |
| 3 | Las 5 piezas de `starting_gear.player` de `telmori.json` tienen clave en `items.csv`. «Yelmo» es «Casco de hierro» en español. | Sin claves nuevas de objetos. |
| 4 | Las 8 skills del kit de `player_new` tienen `name_key` en `skills.csv`. | `tr(name_key)`. |
| 5 | El resumen de la View no usaba `get_summary_data()` (texto fijo con 3 skills y 2 objetos). | Reescrito desde `get_summary_data()`; claves `CC_SUMMARY_SKILLS`/`CC_SUMMARY_EQUIPMENT` retiradas. |
| 6 | Paneles de 520×420 fijos y el cambio de idioma solo repintaba la etapa 1. | Anchos por fracción; el cambio de idioma repinta el resumen. |
| 7 | `request_confirm_character()`: solo en `SUMMARY`; flujo `AdventureStarter.apply()` → `GameLoop.enter_exploration()`. | **Intacto.** |
| 8 | Copias huérfanas `character_creation_screen-1.*` en `ui/character_creation/`. | Las borra Fernando. |

## Decisiones tras la primera validación

- **Formato del nombre** (petición de Fernando): trim por ambos extremos, un único espacio entre palabras, solo letras latinas (acentos, ñ, ç, ü), máximo 20. `NAME_PATTERN = "^\p{Latin}+( \p{Latin}+)*$"` en el ViewModel; motivo nuevo `error_invalid_name` (con caso en la View y `CC_ERROR_INVALID_NAME`). Para admitir guion o apóstrofo basta cambiar la constante.
- **Nombre invisible en el resumen:** `SummaryNameLabel` con autowrap y recorte con puntos suspensivos; se desactivan ambos en código. Confirmado: el nombre se ve.
- **Composición** elegida sobre maquetas (lienzo de Design): **nombre A** (panel con marco decorativo de `UIPanel`, título «Dale un nombre a tu destino», frase de introducción, campo centrado, ayuda, error, «Tu historia está a punto de comenzar») y **resumen C** (tres columnas 1 · 1,1 · 1: características · identidad con marco y derivados agrupados · habilidades, equipo y oro; la columna central lleva scroll por seguridad).
- **Derivados agrupados — cambio aditivo del contrato §5, aprobado:** `data/ui/character_creation.json` gana `derived_groups` (`survival`: vida y estamina máximas; `combat`: daño cuerpo a cuerpo, base, a distancia e iniciativa). `get_derived_groups()` devuelve `[{id, derived: [entradas de preview]}]`; un derivado visible que ningún grupo cita va a un último grupo sin título (nunca se oculta). `get_summary_data()` añade `derived_groups`. La etapa 1 sigue con `derived_order` (lista plana).
- **Futuros derivados:** fórmula en los datos de `AttributeResolver`, nombre `CC_DERIVED_<ID>` en el CSV y el id en un grupo de `derived_groups`; un grupo nuevo necesita además `CC_DERIVED_GROUP_<ID>`. `hidden_derived` sigue ocultando.
- **Fuera de 26c (acordado):** iconos y tooltips de habilidades y objetos (necesitan campo de icono y claves de descripción, y no hay arte final).
- Parse error por un tabulador sobrante en `_on_vm_changed` (edición de la ronda del formato de nombre), corregido.

## Cambios y ficheros

| Fichero | Cambio |
|---|---|
| `ui/character_creation/character_creation_screen.tscn` | `Stage2Body` (NamePanel con `decorative_frame`: título, intro, campo, ayuda, error, frase, botones) y `Stage3Body` (`SummaryAttrPanel`, `SummaryIdentityPanel` con marco y scroll, `SummaryKitPanel` con scroll, barra inferior). |
| `ui/character_creation/character_creation_screen.gd` | Etapas 2 y 3, `error_invalid_name`, `_fill_derived_groups()` / `_append_derived_rows()` (la etapa 1 sigue con `_fill_derived_rows()`), sin anchos fijos en la etapa 3. |
| `ui/character_creation/character_creation_viewmodel.gd` | `skill_name_keys`, `gear_name_keys`, `derived_groups` en `get_summary_data()`; `get_derived_groups()`; `NAME_PATTERN` e `is_valid_character_name()`. `request_confirm_character()` sin tocar. |
| `data/ui/character_creation.json` | `derived_groups`. |
| `localization/character_creation.csv` | Nuevas: `CC_BTN_BACK_TO_ASSIGN`, `CC_NAME_HINT`, `CC_NAME_INTRO`, `CC_NAME_QUOTE`, `CC_ERROR_INVALID_NAME`, `CC_SUMMARY_ATTRIBUTES_TITLE`, `CC_SUMMARY_GOLD`, `CC_DERIVED_GROUP_SURVIVAL`, `CC_DERIVED_GROUP_COMBAT`. `CC_NAME_TITLE` reescrita. Retiradas: `CC_SUMMARY_SKILLS`, `CC_SUMMARY_EQUIPMENT`. |
| `test/test_character_creation_viewmodel.gd` | `_test_summary_data()` (claves), `_test_nombre_formato()`, `_test_derived_groups()`. |

## Pendientes (26d) — resueltos

La documentación, las lecciones y el borrado de las copias `-1` se cerraron en la 26d (informe: `docs/creacion_personaje_informe.md`). Sigue como futuro: iconos y tooltips del resumen, cuando haya arte y claves de descripción.
