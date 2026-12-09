# Athelia — Character Creation, fase 26b: informe

*2026-12-09 (actualizado tras la validación). Etapa 1 (tirada y asignación) con el layout L1. Spec: `docs/creacion_personaje_spec.md` §7, §6, §11. Contratos de §4 y §5 sin cambios.*

**Estado: implementado y validado por Fernando en partida real (2026-12-09)** a 1152×648 (español) y a 1680×1050 (inglés): la pantalla se ve correctamente y el Depurador no muestra errores ni avisos nuevos. `ia26a_test`: 108 OK, 0 fallos tras el parche del ViewModel. Cambio de idioma con la pantalla abierta y «Continuar» deshabilitado: OK. Resto de la lista de §11 recorrida también: todo OK (ver «Validación»).

## Fase 0 — qué se comprobó y qué difiere de la spec

| # | Hallazgo (código real) | Decisión |
|---|---|---|
| 1 | `SceneOrchestrator._handle_character_creation()` solo llama a `open()` (sin tirada). | La View llama a `request_roll_attributes()` dentro de su `open()`, justo tras `_vm.open()` (D8). Orquestador intacto. |
| 2 | Spec §7 pone «Repetir tirada» en la columna izquierda (sección 3) **y** en la barra inferior. La maqueta lo aclara: a 1680×1050 están los dos; a 1152×648 solo el de la izquierda. | Igual que la maqueta: el de la barra se oculta en modo compacto. |
| 3 | `get_attribute_info()` devolvía solo **ids** de skill. Las claves de `skills.csv` no siguen una regla única (`skill.attack.light` → `SKILL_ATTACK_LIGHT_NAME`, pero `skill.attack.power_strike` → `SKILL_POWER_STRIKE_NAME`), así que la primera versión de la View, que componía la clave a partir del id, falló (avisos «Falta la clave SKILL_…»). | **Resuelta con un cambio aditivo del contrato (§5), aprobado por Fernando:** `get_attribute_info()` devuelve además `skill_name_keys` (`{skill_id: SkillDefinition.name_key}`) y la View hace `tr(name_key)`. Sin adivinar. `derived_ids` y `skill_ids` no cambian. |
| 4 | El ViewModel solo guarda en `physical_pool`/`resilient_pool` los dados **sin asignar** (y `request_unassign` los añade al final). Para pintar «dado asignado → atributo» hace falta el orden de la tirada. | La View fija el orden visual al recibir `rolled`/`rerolled` (copia de los pools) y deduce disponible/asignado contando valores. Es estado de presentación; no cambia el contrato. Con valores repetidos, el hueco punteado cae en el último dado de ese valor. |
| 5 | `UIPanel` no tiene variante con borde de color de grupo. | Se sustituye su stylebox con `UITokens.make_stylebox()` tras su `_ready()` (sin `StyleBoxFlat.new()`). |
| 6 | `UIButton` deshabilitado: `PRIMARY` ilegible (como avisaba la spec). `SECONDARY` deshabilitado usa `COLOR_TEXT_DISABLED` (#4A4640) sobre fondo muy oscuro: **contraste bajo**. | «Continuar» pasa a `SECONDARY` al deshabilitar (spec). Revisar a ojo; si no se lee, es una decisión de DS (no tocada). |
| 7 | `UIButton`/`UIPanel` ya cubren foco (contorno `COLOR_ACCENT`) y hover. Dado y tarjeta son `Button` locales con los mismos estilos de foco, para que Tab y Enter/Espacio funcionen sin código extra. | — |
| 8 | Otras pantallas del hito resuelven el tamaño con `get_viewport().size_changed` + medidas por fracción/tope (Loadout, menú principal). | Igual: `_apply_layout()` interpola cada medida entre 1152×648 y 1680×1050 (menor de las dos proporciones) y mantiene todo en contenedores y anclas. Sin offsets fijos. |

## Cambios y ficheros

| Fichero | Cambio |
|---|---|
| `ui/character_creation/cc_die.gd` (nuevo) | `CCDie` (`Button`): estados AVAILABLE / SELECTED / ASSIGNED (hueco punteado con «→ atributo», deshabilitado). Datos por setters. |
| `ui/character_creation/cc_attribute_card.gd` (nuevo) | `CCAttributeCard` (`Button`): UNASSIGNED / ASSIGNED / TARGET / DIMMED; señal `info_requested(attribute_id)` al foco o hover. |
| `ui/character_creation/cc_pip_glyph.gd` (nuevo) | `CCPipGlyph`: pictograma provisional de dado (instrucciones). |
| `ui/character_creation/character_creation_screen.tscn` | Reescrita: cabecera (Volver al menú, título, etapas 1·2·3) y tres columnas en contenedores; etapas 2 y 3 en `StageCenter`; modal de repetir tirada. Conserva uid de escena y de script. |
| `ui/character_creation/character_creation_screen.gd` | Reescrita (mismo `open()`; **sin `class_name`**: ya existe una clase global `CharacterCreationScreen` y declararla de nuevo daba «hides a global script class»). Caso `"assigning"` incluido. Sin acceso a core ni fórmulas. |
| `ui/character_creation/character_creation_viewmodel.gd` | Parche aditivo: `get_attribute_info()` añade `skill_name_keys`. Documentado en `athelia_referencia_sistemas.md`. |
| `localization/character_creation.csv` | Claves `CC_…` de la etapa 1 (ver abajo). Se retiran `CC_ROLL_TITLE` y `CC_BTN_ROLL` (ya sin uso). |

## Claves nuevas (resumen)

Cabecera y etapas (`CC_TITLE`, `CC_STAGE_1..3`); instrucciones (`CC_INSTR_TITLE`, `CC_STEP1..3_*`, `CC_GROUP_*`); estado (`CC_ROLL_NUMBER`, `CC_LEGEND_*`, `CC_HINT_*`, `CC_CARD_*`, `CC_PROGRESS`, `CC_PENDING_LIST`, `CC_BTN_REROLL_ONE/NONE`); columna derecha (`CC_INFO_*`, `CC_DERIVED_TITLE/SUBTITLE`, `CC_PENDING`, `CC_DERIVED_<ID>` ×6); modal (`CC_REROLL_MODAL_*`); atributos (`CC_ATTR_<X>_SHORT`, `CC_ATTR_<X>_DESC`); `CC_DECIMAL_SEPARATOR` (`.` / `,`). Glosario D6: Vida/Estamina máxima, Max health/Max stamina. Campos con comas entrecomillados. **`CC_SUMMARY_SKILLS` y `CC_SUMMARY_EQUIPMENT` se conservan**: la etapa 3 aún los usa (se retiran en 26c).

## Comportamiento

- Tirada automática al abrir; «Tirada X de 2».
- Dado → tarjeta con un clic; deseleccionar con otro clic en el dado; liberar con un clic en la tarjeta asignada.
- Con un dado seleccionado, las tarjetas **sin asignar** del otro grupo se atenúan (opacidad `DISABLED_ALPHA`); las asignadas del otro grupo no, porque siguen siendo liberables. Pulsar una atenuada o una tarjeta sin dado muestra `CC_ERROR_WRONG_POOL` / `CC_ERROR_NO_CHIP_SELECTED` en la línea de pista (3 s).
- Foco o hover en una tarjeta actualiza la columna derecha; sin foco se mantiene la última; al abrir, Fuerza.
- Derivados: valor o «Pendiente · <atributos que faltan>» (siglas), solo de `get_derived_preview()`. Un decimal si hace falta.
- «Repetir tirada» (izquierda y barra) solo con `can_reroll()`; abre un modal (Esc cancela, Tab alterna sus dos botones, foco inicial en Cancelar); al aceptar llama a `request_reroll()`.
- «Continuar» deshabilitado hasta 6/6 (variante `SECONDARY`); `PRIMARY` cuando se puede.
- Atributo sin derivados ni skills (hoy CAR): «Sin efecto mecánico por ahora» (automático).

## Correcciones tras la primera ejecución

1. `class_name CharacterCreationScreen` duplicado → quitado.
2. Derivados sin valor visible: la etiqueta del valor tenía recorte con puntos suspensivos y el nombre ocupaba todo el ancho; ahora el valor se ajusta a su contenido.
3. Nombres de skill: ver discrepancia 3 (cambio de contrato).

## Validación

Validado por Fernando (2026-12-09): apertura, tirada automática, asignación completa, derivados con valor, columna de información y nombres de skill; 1152×648 en español y 1680×1050 en inglés; sin avisos nuevos; `test/ia26a_test.tscn` 108 OK / 0 fallos; cambio de idioma con la pantalla abierta (`NOTIFICATION_TRANSLATION_CHANGED`) OK; legibilidad de «Continuar» deshabilitado (`SECONDARY`) OK, sin cambio de DS; `character_creation-1.csv` duplicado borrado.

Resto de §11 validado después (2026-12-09), todo OK: liberar y reasignar; atenuado al cruzar de grupo; repetir tirada con el límite de tiradas respetado (Tirada X de 2); derivados «Pendiente» → valor al completar; foco en FUE, CON, INT y CAR; altura de la columna derecha a 1152×648.

**Sin pendientes de validación en la 26b.**

## Desviaciones y pendientes para 26c

- Etapas 2 y 3 sin rediseñar (misma lógica, ahora dentro de `StageCenter`); el error de nombre sale en `StageFeedbackLabel`, bajo el panel. «Volver a la asignación» no tiene botón aún: el caso `"assigning"` está listo en la View.
- Iconos de atributo: siglas (FUE, DES…) como arte provisional.
- No se añadió prueba automática (la pantalla es View pura; la lógica probada es la de 26a). El campo `skill_name_keys` no tiene aún comprobación propia: candidata a añadir a `ia26a_test` en la 26c.
