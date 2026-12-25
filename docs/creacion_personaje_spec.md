# Athelia — Rediseño de Character Creation: especificación vigente

*Actualizada el 2026-12-15: el Spike 30 añadió elecciones de cultura, profesión, armas y técnicas entre el nombre y el resumen; ver §16, que **manda** donde difiera de lo que sigue (§3, §5, §7, §8 y §15 describen el Spike 26). 2026-12-09. Estado: **implementada** (26a-d cerradas; validada en partida el 2026-12-09). Puesta al día en la 26d con el código real: donde esta versión difiere de la spec cerrada con Fernando por la mañana, **manda esta versión** (resumen de lo que cambió en §15). Sustituye a la propuesta inicial (ChatGPT). Numeración «Spike 26 / 26a-d».*
Referencias: hallazgos de la Fase 0 en `docs/creacion_personaje_fase0.md` (histórico; si discrepa, **manda esta spec**) · informes `docs/creacion_personaje_26a_informe.md`, `26b`, `26c` y de cierre `docs/creacion_personaje_informe.md` · maqueta elegida **L1** en https://claude.ai/artifact/6x9KHSwEJYJVBfhR12xcVV (lienzo «Athelia — Creación de personaje: maquetas L1-L3»; la elegida es la artboard «L1 · Tres columnas», con «L1 a 1152×648» como prueba de estrés).

## 1. Objetivo y alcance

Mejorar la pantalla de creación de personaje para que el jugador entienda cómo se generan sus atributos, qué representa cada uno y qué atributos derivados (y mejoras de skills) dependen de ellos, **sin cambiar reglas, fórmulas ni el flujo de creación**.

**Dentro:** etapa 1 (tirada y asignación) rediseñada; etapas 2 (nombre) y 3 (resumen) con el mismo estilo y datos reales; cálculo previo de derivados con `AttributeResolver`; información dinámica por atributo.
**Fuera:** reglas de generación (3D6 / 2D6+6, un reroll), fórmulas de `derived_attributes.json`, habilidades, inventario, equipo, progresión; efectos nuevos para INT o CAR; arte final (iconos simples provisionales); audio.

## 2. Decisiones cerradas

| # | Decisión |
|---|---|
| D1 | Cálculo previo de derivados con una **función pública y pura** en `AttributeResolver` (sin entidad temporal ni fórmulas copiadas). |
| D2 | La información de cada atributo es **dinámica**: «Interviene en» sale de las fórmulas de `derived_attributes.json`; «Acelera la mejora de» sale de `attribute_weights` de las skills del kit inicial del jugador. Un derivado nuevo en el JSON aparece solo. |
| D3 | Los derivados se muestran como **«base, sin equipo»**, también en el resumen. |
| D4 | **Un clic** asigna o libera. La información sale por **foco/hover**, no por clic. |
| D5 | Sin efectos mecánicos inventados: si un atributo no tiene derivados ni skills, el texto dice «Sin efecto mecánico por ahora» (automático). |
| D6 | **Glosario:** ES «Vida» y «Estamina»; EN «Health» y «Stamina». (Id interno `stamina`; «Resistencia» no se usa.) |
| D7 | **Layout L1** (tres columnas); a 1152×648 se comprime según §7. |
| D8 | **Tirada automática** al entrar: la View llama a `request_roll_attributes()` justo tras `open()`. `ROLLING` se conserva en el ViewModel; `BtnRoll` desaparece de la escena. |
| D9 | Al elegir un dado se **atenúan** las tarjetas **sin asignar** del otro grupo (las asignadas siguen siendo liberables y no se atenúan). Pulsar una atenuada, o una tarjeta sin dado seleccionado, muestra `CC_ERROR_WRONG_POOL` / `CC_ERROR_NO_CHIP_SELECTED` en la línea de pista (3 s). |
| D10 | «Volver» desde el resumen va **solo a nombre**; nombre → asignación es un paso aparte (intención nueva). |

## 3. Flujo y estados (ViewModel)

`ROLLING → ASSIGNING → NAMING → SUMMARY → TRANSITIONING` (sin cambios). Intenciones existentes: `request_roll_attributes`, `request_reroll`, `request_assign_value`, `request_unassign_attribute`, `request_continue_to_naming`, `request_continue_to_summary`, `request_back_to_naming` (solo desde SUMMARY), `request_back_to_menu`, `request_confirm_character`. **Nueva:** `request_back_to_assigning()` (NAMING → ASSIGNING; conserva pools, `assigned_attributes` y `reroll_used`; emite `changed("assigning")`). El formato del nombre se valida en `request_continue_to_summary()` (razones de error `error_empty_name`, `error_name_too_long` y, desde la 26c, `error_invalid_name`). La confirmación de «Repetir tirada» es un modal de la View (al aceptar llama a `request_reroll()`).

## 4. Contrato de core (cambios mínimos, sin efecto en partida)

`core/characters/attribute_resolver.gd` — el bucle de `_resolve_linear_combination` pasa a un ayudante que lee un `Dictionary` de atributos; `resolve()` queda igual (con modificadores). Nuevas funciones **estáticas públicas**:
- `resolve_from_attributes(attributes: Dictionary, derived_id: String) -> float` — valor base, sin modificadores.
- `list_derived_ids() -> Array[String]` — ids con fórmula cargada.
- `get_formula_attributes(derived_id: String) -> Array[String]` — atributos base que aparecen en sus términos.

`core/adventures/adventure_starter.gd` — `read_adventure(adventure_id: String) -> Dictionary` (lectura del JSON, `{}` si falla); `apply()` la reutiliza; su comportamiento no cambia salvo que devuelve `false` también con un JSON `{}` (antes seguía adelante; caso irreal).

Documentar ambas en `athelia_referencia_sistemas.md`. Prueba: `resolve_from_attributes` coincide con `resolve()` de una entidad registrada sin modificadores.

## 5. Contrato del ViewModel (API de solo lectura que consume la View)

| Miembro | Descripción |
|---|---|
| `roll_number: int` | 1 o 2 («Tirada X de 2»). |
| `can_reroll() -> bool` | `state == ASSIGNING and not reroll_used`. |
| `get_derived_preview() -> Array[Dictionary]` | Una entrada por derivado visible y en orden: `{id, value: float, pending: bool, missing: Array[String]}`. `pending` si falta algún atributo de su fórmula (`missing` = ids de atributos que faltan). Usa `AttributeResolver`; nunca fórmulas propias. |
| `get_attribute_info(attr_id: String) -> Dictionary` | `{derived_ids: Array[String], skill_ids: Array[String], skill_name_keys: Dictionary}`: derivados cuya fórmula contiene el atributo (de `list_derived_ids()` + `get_formula_attributes()`, sin los ocultos) y skills del kit de `player_new` cuyas `attribute_weights` lo contienen con peso > 0 (`Characters.get_definition(PLAYER_DEFINITION_ID).skills` + `Skills.get_skill_definition()`). **`skill_name_keys` (26b, aditivo)** es `{skill_id: SkillDefinition.name_key}` de esas skills: las claves de `skills.csv` no siguen una regla única respecto al id (`skill.attack.light` → `SKILL_ATTACK_LIGHT_NAME`, `skill.attack.power_strike` → `SKILL_POWER_STRIKE_NAME`), así que la View hace `tr(name_key)` y nunca compone la clave. |
| `get_derived_groups() -> Array[Dictionary]` (26c, aditivo) | `[{id, derived: [entradas de get_derived_preview]}]` según `derived_groups` de `character_creation.json` (`survival`, `combat`). Un derivado visible que ningún grupo cita va a un último grupo de id `""` (sin título): añadir un derivado nunca lo oculta. Grupos vacíos se omiten. |
| `get_summary_data() -> Dictionary` | `{name, attributes, derived (igual que get_derived_preview), derived_groups, skill_ids, skill_name_keys, gear_item_ids, gear_name_keys, gold}`; `skill_ids` de la definición, `skill_name_keys` `{skill_id: name_key}`, `gear_item_ids` de `AdventureStarter.read_adventure(DEFAULT_ADVENTURE_ID)` (`starting_gear.player`), `gear_name_keys` `{item_id: ItemDefinition.name_key}` (vía `Items.has_item()` + `Items.get_item()`; un id sin definición no entra), `gold = STARTING_GOLD`. `derived_groups`, `skill_name_keys` y `gear_name_keys` son cambios aditivos de la 26c, aprobados. |
| `is_valid_character_name(name) -> bool` (26c) | `NAME_PATTERN = "^\\p{Latin}+( \\p{Latin}+)*$"`: solo letras latinas (tildes, ñ, ç, ü), un espacio entre palabras, tras trim por ambos extremos, máximo 20. Para admitir guion o apóstrofo basta cambiar la constante. |
| Razones de `changed` nuevas | `"assigning"` (de NAMING a ASSIGNING) y `"error_invalid_name"` (26c). Las existentes no cambian. |

Una razón nueva de `changed` lleva su caso en la View en el mismo cambio. Todos los tipos explícitos (`.get()` tipado).

## 6. Datos y localización

**`data/ui/character_creation.json`** (nuevo): `{"schema_version":1, "derived_order":["health_max","stamina_max","melee_damage","base_damage","ranged_damage","initiative"], "derived_groups":[{"id":"survival","derived":["health_max","stamina_max"]},{"id":"combat","derived":["melee_damage","base_damage","ranged_damage","initiative"]}], "hidden_derived":["armor_rating","armor_class"]}`. Los derivados no listados en `derived_order` se añaden al final, salvo ocultos; `derived_groups` (26c) agrupa los derivados del resumen y un grupo nuevo necesita además `CC_DERIVED_GROUP_<ID>` en el CSV. La etapa 1 usa la lista plana de `derived_order`.

**`localization/character_creation.csv`** (ya dado de alta; columnas `id,en,es`): claves nuevas con prefijo `CC_`: nombre de cada derivado `CC_DERIVED_<ID>` (si falta, se muestra el id y `push_warning`), descripción conceptual de cada atributo `CC_ATTR_<X>_DESC`, etiquetas («Interviene en», «Acelera la mejora de», «Atributos derivados», «base, sin equipo», «Pendiente», «Sin efecto mecánico por ahora», «Valores asignados», «Faltan», «Tirada X de 2», «Disponible/Seleccionado/Asignado», textos del modal de repetir), instrucciones, y las de las etapas 2 y 3. Campos con comas entrecomillados. Hoy 90 claves. Retiradas: `CC_ROLL_TITLE` y `CC_BTN_ROLL` (26b: la tirada es automática) y `CC_SUMMARY_SKILLS` y `CC_SUMMARY_EQUIPMENT` (26c, desfasadas; el resumen usa `CC_SUMMARY_SKILLS_TITLE` y `CC_SUMMARY_EQUIPMENT_TITLE`). Además: `CC_ATTR_<X>_SHORT` (siglas), `CC_DERIVED_GROUP_<ID>`, `CC_DECIMAL_SEPARATOR` (`.` / `,`) y las del formato del nombre. Los nombres de skill y de objeto no tienen clave `CC_`: salen de `name_key` (`skills.csv`, `items.csv`).

Glosario (D6): `Vida máxima` / `Max health`; `Estamina máxima` / `Max stamina`; `Daño base`, `Daño cuerpo a cuerpo`, `Daño a distancia`, `Iniciativa` (EN: `Damage`, `Melee damage`, `Ranged damage`, `Initiative`; alinear con `INVENTORY_MOD_*`).

## 7. Interfaz L1

Referencia de diseño 1680×1050; mínimo 1152×648; anclas y fracciones, sin `Color(...)` ni tamaños de fuente sueltos (`UITokens`), todo texto con `tr()`.

**Estructura:** cabecera (botón «Volver al menú» a la izquierda, título centrado, indicador de etapas 1·2·3 a la derecha) y tres columnas.

| Zona | 1680×1050 | 1152×648 |
|---|---|---|
| Izquierda · Instrucciones | 400 px | 230 px |
| Centro · Tirada y asignación | fracción (el resto) | fracción (≈566 px) |
| Derecha · Información y derivados | 440 px | 300 px |
| Separación entre columnas | 24 px | 12 px |
| Dado | 76 px, número a `FONT_SIZE_HEADLINE` (40) | 52 px, ≈28 px |
| Tarjeta de atributo | alto mín. 118 px, con descripción | alto mín. 64 px, **sin descripción** |

**Izquierda:** tres secciones (1 Tira, con las dos filas de dados ilustradas y su correspondencia; 2 Asigna, tres pasos; 3 Repite, aviso de que sustituye todo y botón «Repetir tirada · queda N»). A 1152×648 el texto se compacta.

**Centro (de arriba abajo):** «Tirada X de 2» + leyenda de estados; fila 3D6 (FUE·DES·CAR) con borde de acento `COLOR_ACCENT`; fila 2D6+6 (CON·INT·SAB) con `COLOR_INFO`; cuadrícula 3×2 de tarjetas (FUE DES CAR / CON INT SAB); barra inferior con «Valores asignados X/6», lista de pendientes, «Repetir tirada» y «Continuar».

**Derecha:** información del atributo en foco (icono, nombre, descripción, «Interviene en» como etiquetas, «Acelera la mejora de» como etiquetas o «Sin efecto mecánico por ahora»); debajo, «Atributos derivados» («base, sin equipo») con valor o «Pendiente · <atributos que faltan>». Sin foco se mantiene el último; al abrir, Fuerza.

**Componentes locales:** `CCDie`, `CCAttributeCard` y `CCPipGlyph` (pictograma de dado de las instrucciones). Los iconos de atributo son las siglas (FUE, DES…) como arte provisional. Los estilos de grupo (borde de color) se aplican sustituyendo el stylebox de `UIPanel` con `UITokens.make_stylebox()` tras su `_ready()` (`UIPanel` no tiene esa variante). La View no declara `class_name` (ya existe una clase global `CharacterCreationScreen`).

**Estados del dado:** disponible (borde del grupo), seleccionado (relleno `COLOR_PRIMARY`, borde de texto, mayor grosor), asignado (hueco punteado con «→ atributo»; el valor deja de estar disponible entre los dados).
**Estados de la tarjeta:** sin asignar; asignada (borde del grupo, valor `FONT_SIZE_TITLE`, «Pulsa para liberar»); objetivo válido (con un dado seleccionado de su grupo: fondo `COLOR_SLOT_SELECTED`, texto «Pulsa para poner el N»); atenuada (sin asignar y del grupo contrario al dado seleccionado, opacidad `UITokens.DISABLED_ALPHA`).

**Interacción:** pulsar dado → seleccionar (otra vez, deseleccionar); pulsar tarjeta del grupo correcto con dado seleccionado → asignar; pulsar tarjeta asignada → liberar; foco/hover en tarjeta → actualiza la columna derecha; Tab recorre dados y tarjetas, Enter/Espacio equivale a clic. «Repetir tirada» (columna izquierda y, a 1680×1050, también la barra inferior; a 1152×648 solo el de la izquierda) abre un modal («se sustituirán los seis resultados y se liberarán las asignaciones; no podrás volver a repetir») y solo está disponible con `can_reroll()`. «Continuar» deshabilitado hasta 6/6 (variante `SECONDARY` al deshabilitar: `UIButton` `PRIMARY` deshabilitado es ilegible). Esc cierra solo el modal (sin modal no hace nada). El cambio de idioma con la pantalla abierta retraduce la etapa 1 y el resumen. Los errores temporales (`CC_ERROR_*`) salen en la línea de pista de la etapa 1 y en `StageFeedbackLabel` en la etapa 2.

**Componentes:** `UIPanel` para los paneles, `UIButton` para botones; dado y tarjeta de atributo son componentes **locales** de la pantalla (reciben datos por setters; no acceden a autoloads). Si alguno resulta genérico, se promueve al Design System en el cierre.

## 8. Etapas 2 y 3

**Nombre (composición A, elegida sobre maquetas en la 26c):** panel con marco decorativo de `UIPanel`, título «Dale un nombre a tu destino», frase de introducción, campo centrado, ayuda, error, frase «Tu historia está a punto de comenzar», «Volver a la asignación» (`request_back_to_assigning()`) y «Continuar». Validación: vacío, máx. 20 y formato (`is_valid_character_name()`: solo letras latinas, un espacio entre palabras). **Resumen (composición C):** tres columnas 1 · 1,1 · 1 — características · identidad (nombre con marco y derivados **agrupados** en Supervivencia y Combate, base sin equipo, con scroll por seguridad) · habilidades iniciales, equipo inicial y oro; todo de `get_summary_data()`. «Volver» (a nombre) y «Confirmar» (comportamiento de `request_confirm_character()`, sin cambios). El nombre de las skills sale de `tr(skill_name_keys[id])` y el de los objetos de `tr(gear_name_keys[id])` (`Items.get_item().name_key`; las cinco piezas de `telmori.json` tienen clave en `items.csv`). Fuera de alcance, acordado: iconos y tooltips de habilidades y objetos.

## 9. Reglas del proyecto que aplican

MVVM (la View no toca core; el ViewModel es hijo de la View y habla por `changed(reason)`); sin acceso a miembros privados de otros sistemas; data-driven; `%` para nodos; nada depende del nombre del nodo raíz; texto con `tr()` y clave `CC_…`; tokens de `UITokens`; campo nuevo en data class = declaración + `from_dict()` + registry; `new()` a secas dentro de un `class_name`; tras añadir un `class_name` o un CSV, abrir el editor una vez antes de ejecutar pruebas; `GameState`/`VALID_STATE_TRANSITIONS` no cambian; la View no declara `class_name` (una clase global con ese nombre ya existe).

## 10. Fases y reparto en chats

Cada fase se hace en **un chat propio, en orden**; este chat queda de coordinación. Cada chat empieza por Fase 0 (comprobar el código real) y cierra con un informe.

| Fase | Contenido | Ficheros principales | Depende de |
|---|---|---|---|
| **26a** | Core mínimo (§4), ViewModel (§3, §5), datos (`data/ui/character_creation.json`), pruebas (actualizar `test_character_creation_viewmodel.gd`: kit de 8 skills, tirada automática; nuevas: derivados y `get_attribute_info`) | `attribute_resolver.gd`, `adventure_starter.gd`, `character_creation_viewmodel.gd`, `test/…` | — |
| **26b** | Pantalla de tirada y asignación L1 (escena nueva, dado y tarjeta locales, interacción, información y derivados, modal de repetir, claves CSV de la etapa 1, 1152×648 y 1680×1050) | `character_creation_screen.tscn/.gd`, componentes, `character_creation.csv` | 26a |
| **26c** | Etapas 2 y 3 sobre la misma escena y datos reales del resumen | los mismos, `character_creation.csv` | 26a, 26b |
| **26d** | Integración y validación en partida, informe de cierre y documentación (`athelia_historial_spikes.md`, `athelia_ui_architecture.md`, `athelia_referencia_sistemas.md`, `athelia_lecciones_tecnicas.md`, `estado_actual.md`) | `docs/…` | 26a-c |

**Estado:** 26a, 26b y 26c cerradas (informes en `docs/`); 26d cerrada: Fase 0, prueba de `skill_name_keys`, spec, documentación y validación en partida OK (resultados en `docs/creacion_personaje_informe.md`). Una segunda creación sin cerrar el juego no la permite el flujo actual.

Como 26b y 26c editan los mismos ficheros, **cada chat parte de los ficheros ya modificados por el anterior** (Fernando los adjunta o el chat los lee del repositorio).

## 11. Validación (mínimo por fase)

- **26a:** el runner de pruebas en verde (`.\test\run_ia_tests.ps1`: «0 fallos» y «errores de script: 0») y `test_character_creation_viewmodel.gd` y la prueba nueva de `AttributeResolver` en verde; Output sin errores nuevos.
- **26b:** partida real: tirada automática; 2 pasos de asignación; liberar y reasignar; dado de un grupo no asignable al otro (tarjetas atenuadas); modal de repetir (solo una vez, libera asignaciones); derivados «Pendiente» → valor al completar; Fuerza, Constitución, INT y CAR en foco sin efectos inventados (**INT sí tiene efecto**: sus tres skills —percepción, rastrear, buscar— y ningún derivado; solo CAR queda en «Sin efecto mecánico por ahora»); 1152×648 y 1680×1050; español e inglés. Depurador → Errores sin avisos nuevos.
- **26c:** nombre vacío/largo/válido; volver a asignación conserva todo; resumen con las 8 skills, el equipo real (5 piezas) y 50 de oro; confirmar entra en la aventura igual que hoy.
- **26d:** flujo completo (una segunda creación sin cerrar el juego no la permite el flujo actual; fuera de alcance), repetir tirada, liberar y reasignar, volver desde nombre, 1152×648 y 1680×1050 en español e inglés, partida guardada y cargada con el personaje creado (atributos, derivados, 8 skills, 5 piezas, 50 de oro), entrada en la aventura y `.\test\run_ia_tests.ps1` en verde (16 pruebas; `ia26a`). Validaciones previas sin regresiones; Depurador → Errores sin avisos nuevos.

## 12. Criterios de aceptación

- Sin documentación externa el jugador entiende las dos tiradas y la correspondencia fila → características.
- Asignar, liberar y reasignar funciona; no se puede cruzar de grupo; la segunda tirada sustituye a la primera y no hay tercera.
- Los derivados coinciden con `AttributeResolver`, se actualizan al asignar o liberar y muestran «Pendiente» sin inventar valores.
- La información de cada atributo sale de datos; añadir un derivado en el JSON lo muestra sin tocar código; no hay efectos inexistentes.
- El resumen refleja el kit, el equipo y el oro reales.
- Creación y arranque de aventura idénticos a hoy; sin literales de color, sin texto sin `tr()`.

## 13. Fuera de alcance / pendientes conocidos

Unificar «Stamina/Estamina» y «Vida/Salud» en el resto de pantallas (la creación ya usa Vida/Estamina y Health/Stamina); modificadores de equipo en los derivados mostrados (decisión D3: no); arte definitivo de iconos de atributo y iconos y tooltips de habilidades y objetos del resumen. Character Creation **ya está migrada** al Design System (ya no figura en «Fuera del hito» de `estado_actual.md`).

## 14. Coordinación

Tras cada fase, el chat de fase entrega un **informe corto** (qué cambió, ficheros, pruebas, validación hecha y pendiente, desviaciones de esta spec) y guarda `docs/creacion_personaje_26<x>_informe.md`. En este chat se revisa y se decide el siguiente paso. Si una fase obliga a cambiar el contrato de §4 o §5, se avisa aquí **antes** de implementar.

## 16. Cambios del Spike 30 (creación por profesiones)

Informe: `docs/spike_30.md`; diseño: `docs/creacion_personaje_diseno_barbaro.md`.

- **Flujo:** `ROLLING → ASSIGNING → NAMING → CHOOSING → SUMMARY → TRANSITIONING`. En `CHOOSING` el jugador recorre origen, tres etapas de infancia, profesión y armas, y técnicas. Cabecera de cuatro etapas: 1 Atributos · 2 Nombre · 3 Historia · 4 Resumen. La etapa de elecciones es `CCChoiceStage` (maqueta A de tres columnas) con `CCOptionCard`.
- **ViewModel (nuevo):** intenciones `request_continue_to_choices`, `request_back_to_choosing`, `request_select_origin/experience/profession/weapon_choice`, `request_toggle_technique`, `request_preview_option`, `request_select_step`, `request_next_step/previous_step`; consultas `get_choice_view()` (con `revisiting`), `get_skill_sheet()`, `get_step_ids()` y `get_selection_errors()`. Volver atrás conserva lo válido e invalida solo lo dependiente.
- **`get_attribute_info()`:** devuelve `initial_ids` e `initial_name_keys` (Spike 28) en lugar de `skill_ids`; el texto es «Mejora el valor inicial de».
- **`get_summary_data()`:** la selección se valida y se construye con `CharacterBuilder`; el equipo y el oro salen de la profesión (`CreationOutfitter`), no de `telmori.json`; `STARTING_GOLD` ya no se usa. Habilidades y técnicas son las que calcula `CreationCalculator`.
- **Confirmar:** `request_confirm_character()` llama a `CharacterBuilder` (valida antes de crear), que registra la entidad con valores, técnicas y equipo, y guarda `culture_id`, `origin_id` y `profession_id`; después `AdventureStarter.apply()` solo une a Mira. `player_new.tres` ya no trae valores ni técnicas.
- **Datos:** `data/cultures/barbarian.json`; textos `CC_*` ampliados en `character_creation.csv`.
- **Pendiente:** equilibrio de la aventura por profesiones; las pantallas de elecciones son una primera versión y se integrarán con ventanas narrativas.

## 15. Cambios respecto a la spec cerrada (resumen, 26d)

| § | Spec inicial | Código real (vigente) |
|---|---|---|
| 5 | `get_attribute_info()` devuelve `derived_ids` y `skill_ids` | además `skill_name_keys`: las claves de nombre de skill no siguen una regla única respecto al id (26b) |
| 5 | `get_summary_data()` con ids | además `skill_name_keys`, `gear_name_keys` y `derived_groups`; nuevo `get_derived_groups()` (26c) |
| 5 | Sin validación de formato del nombre | `is_valid_character_name()` + razón `error_invalid_name` (26c) |
| 6 | `character_creation.json` con `derived_order` y `hidden_derived` | + `derived_groups`; claves `CC_DERIVED_GROUP_<ID>` y `CC_DECIMAL_SEPARATOR`; retiradas `CC_ROLL_TITLE`, `CC_BTN_ROLL`, `CC_SUMMARY_SKILLS`, `CC_SUMMARY_EQUIPMENT` |
| 7 | Dos componentes locales | tres (`CCPipGlyph`); sin `class_name` en la View; iconos de atributo = siglas |
| 7, D9 | Se atenúan las tarjetas del otro grupo | solo las **sin asignar**; las asignadas siguen liberables |
| 7 | «Repetir tirada» en izquierda y barra | a 1152×648 solo en la izquierda |
| 8 | Resumen genérico | nombre A y resumen C (tres columnas, derivados agrupados, scroll de seguridad) |
| 11 | Criterio de la 26b: INT y CAR en foco como casos sin efectos inventados | **INT tiene tres skills** (percepción, rastrear, buscar; sin derivados); solo CAR queda en «Sin efecto mecánico por ahora» |
| 4 | `apply()` sin cambios | devuelve `false` también con un JSON de aventura `{}` |

