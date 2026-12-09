# Athelia — Rediseño de la ventana de habilidades (spec vigente)

Estado: Fase 0 (27a) cerrada el 2026-12-09; spec corregida con sus hallazgos y decisiones. Parte de la propuesta trabajada con ChatGPT. Se implementa como Spike 27 en fases, una por chat; el chat de coordinación revisa cada informe. Informe de la Fase 0: `habilidades_27a_informe.md`.

## 1. Objetivo
Una ventana de habilidades visual y compacta: iconos con el porcentaje debajo, las seis áreas generales visibles a la vez (sin pestañas), detalle de la habilidad seleccionada a un lado. Prioridad: consultar de un vistazo el dominio del personaje. La ventana **solo lee y muestra**; no cambia reglas de creación ni de progresión.

## 2. Principios
1. Todas las habilidades generales aparecen desde el principio; no hay árboles, requisitos ni desbloqueos entre ellas.
2. Cada habilidad pertenece a una única área; las áreas son solo agrupación visual.
3. **El valor mostrado es el valor de la tirada**: `Characters.get_skill_value()` (= `CharacterState.skill_values`), el mismo que leen combate, narrativa y objetos del mundo. No existe un bono de atributos en la tirada: `attribute_weights` solo acelera la **mejora** (umbral de la tirada de mejora); la ventana lo describe así («Acelera la mejora de»), igual que la creación de personaje (decisión 1 de la 27a).
4. No se muestra desglose Base/Profesión ni barras de progreso.
5. **El catálogo debe poder crecer sin tocar código** (ver §5).

## 3. Catálogo inicial (27 habilidades generales)
`base_success_rate` de cada `.tres` pasa a ser oficialmente el **valor inicial de materialización** (además de interruptor de progresión, `> 0`, y valor por defecto al aprender por libro). Se alinean con esta tabla los `.tres` existentes (search 25, track 5, stealth 10); no cambia los valores actuales de jugador ni Mira.

- **Agilidad (7):** Arrojar 25, Esquivar 5, Montar 5, Nadar 15, Remar 5, Saltar 25, Trepar 40.
- **Comunicación (4):** Cantar 5, Habla fluida 5, Oratoria 5, Hablar idioma propio 30.
- **Conocimiento (7):** Animal 5, Mundo 5, Humano 5, Vegetal 5, Fabricación 10, Primeros auxilios 10, Valorar objetos 5. (Nombres completos tipo «Conocimiento animal», pues el nombre solo se ve en tooltip y detalle.)
- **Manipulación (3):** Inventar 5, Ocultar 5, Trucos de manos 5.
- **Percepción (4):** Buscar 25, Escuchar 25, Otear 25, Rastrear 5.
- **Sigilo (2):** Deslizarse en silencio 10, Esconderse 10.

### Ids (decisiones 4, 5 y 6 de la 27a)
- Se **reutilizan** (los ids se guardan en partidas y escenas; no se renombran): `skill.exploration.search` = Buscar; `skill.exploration.track` = Rastrear; `skill.exploration.stealth` = Deslizarse en silencio; `skill.exploration.perception` = Otear o Escuchar (27b mira qué hace el cofre `chest_01` y propone cuál; cambia su `name_key`/`description_key`).
- Las **23 nuevas** usan `skill.general.<nombre>`.
- Esquivar es una general nueva con id propio. `skill.combat.dodge` sigue siendo una técnica de combate (su % no se tira); no se toca.
- **Habilidades de aventura (no se materializan):** `lockpick`, `brute_force`, `tanning`. **Se retiran:** `skill.exploration.sprint` y `dash` (comprobar `scenes/player/player.gd:41` y toda referencia antes de borrar).
- Subcategoría de las 27: `NONE` hasta la 27c (la pantalla actual oculta `NONE`, así que no se ve nada nuevo mientras tanto).
- Valores del jugador en `player_new.tres` (Buscar 80, Rastrear 50, Sigilo 60, Percepción 25): se conservan; son los que afinan «Los Telmori». La materialización solo rellena lo que falta.

## 4. Armas y magia
Categoría distinta de las seis áreas (no implementada aún). La pantalla reserva una sección «Armas y magia»: franja inferior a todo el ancho (preferida mientras sean pocas) o selector General / Armas y magia (si crece). Mientras tanto aloja las habilidades de combate actuales. Distinguir dominio (%, icono + porcentaje) de técnicas (coste, cooldown, efectos; viven en Loadout y pueden listarse en el detalle). Sus habilidades **no** se materializan (se aprenden).

## 5. Organización en datos y extensibilidad
**Añadir una habilidad general no debe requerir código.** Receta objetivo: (1) un `.tres` en `data/skills/` (escaneo recursivo, ya funciona sin tocar código), (2) sus claves `NAME` y `DESC` en `skills.csv`, (3) una línea en el JSON de áreas con área, orden e icono.

- Áreas, orden e iconos en un JSON de UI (`data/ui/…`, patrón de `inventory_categories.json` / `character_creation.json`). Motivo: `category` y `subcategory` son `@export_enum` cerrados. (`SkillDefinition` es un `Resource` cargado con `load()`: no tiene `from_dict()` ni registry.) Cada área lleva un indicador `materialize` (general = sí; armas y magia = no): **la lista de habilidades «generales» es solo la del JSON de áreas**.
- Una área nueva se añade como bloque en el JSON. Una habilidad que ningún bloque cite va a un último grupo y nunca se oculta. Sin icono: placeholder con siglas.
- Aparece en la ventana toda habilidad general (siempre, por materialización) y toda habilidad que el personaje tenga (instancia o valor), p. ej. las de aventura una vez aprendidas.
- La interfaz admite un número variable de iconos por bloque; nada depende de que haya exactamente 27.
- **Prueba de integridad de datos** (`test/test_skill_catalog_integrity.gd`, estilo `test_shop_data.gd`, escanea ficheros y no `Skills.list_skills()`): nº de `.tres` = nº de habilidades cargadas; ids duplicados; `name_key`/`description_key` presentes y existentes en CSV; generales con `base_success_rate ≥ 1`, área y pesos de atributo válidos; JSON de áreas (citadas existen, ninguna dos veces, generales sin área → aviso); coherencia de kits y `starting_skill_values`; referencias cruzadas (`skill_id` de escenas, `required_skill` de objetos, `learning_data`, `starting_loadout`). Los datos heredados (`player_base.tres`, `dash`) salen como informativos.
- Habilidades específicas de una aventura: subcarpeta propia y CSV propio.
- Documentar en `athelia_referencia_sistemas.md` «cómo añadir una habilidad» y corregir `referencia_skill_definition.md` (`base_success_rate` no era valor inicial).

### Decisión D1: materializar al crear y al cargar
Cada personaje al que le falte una habilidad general recibe su valor base y su instancia. `skill_values` sigue siendo la única fuente de verdad.
- Nunca sobrescribe un valor existente; idempotente.
- **API nueva aprobada:** `SkillSystem.ensure_skill_instance(entity_id, skill_id) -> bool` (crea la instancia desbloqueada, sin emitir `skill_unlocked`) y un **materializador único** (valor primero, instancia después; ambos independientes).
- **Enganches:** (a) creación del jugador: `character_creation_viewmodel.gd` tras `register_entity_skills("player", …)` (~:529), fuera del `if/elif`; (b) carga de partida: `save_system.gd` después de restaurar `skill_values` (~:357), porque `load_save_state` reemplaza `skill_values`; (c) compañeros: `PartyManager._register_in_systems` (~:220), común a `join_party` y a la carga. No en el registro en frío de `Skills`, ni en `register_entity` genérico (los enemigos no se materializan).
- Mira recibe las 27 al valor base salvo lo que ya tiene. Sus mejoras se pierden al cargar (no se guardan `skill_values` de compañeros): se corrige en la mini-fase 27b-2.
- Evento de cambio de valor: aplazado; basta `skill_improved`.

## 6. Interfaz
- Layout 3×2 de bloques (fila 1: Agilidad, Comunicación, Conocimiento; fila 2: Manipulación, Percepción, Sigilo) con detalle a la derecha. A 1152×648 caben ~3-4 iconos de 48 px por fila de bloque; validar con maqueta de 2-3 layouts.
- Componente local `SkillIconCell` (icono + %), datos tipados del ViewModel; sin `UISlot`. Icono provisional con siglas. `SkillDefinition` no tiene campo de icono: el icono va en el JSON de áreas.
- Tooltip con nombre completo y % al hover y al foco; navegación con teclado; selección visible. Orden fijo dentro del bloque.
- Detalle: icono, nombre, % destacado, descripción, probabilidades Éxito/Especial/Crítico (`get_grade_probabilities()`), «acelera la mejora de» (`attribute_weights`), motivo de «no entrenable» y botón Entrenar.
- Destello/punto breve al subir una habilidad, escuchando `EventBus.skill_improved` (lleva entidad, id, valor antes y después).
- Se conservan: contratos externos (`open(entity_id)`, señal `closed`, Esc; los usan `SceneOrchestrator` y `PlayerMenuScreen`), selector de personaje, Entrenar, resultado de entrenamiento y detalle de técnicas de combate. Comparar y filtros: aplazados. Las barras de progreso se quitan.
- **Entrenar** sigue gratuito e ilimitado (pendiente de coste o límite, aplazado). En la 27d corregir `_is_challenge_valid`, que compara siempre con el valor del jugador (`PLAYER_ID`) también al entrenar a un compañero.
- 0 %: visible y seleccionable; sin suelo en la tirada (éxito imposible), se acepta. Una habilidad al 0 % solo mejora por Entrenar, libro o entrenador.

## 7. Creación de personaje (fuera de esta tarea)
Modelo previsto (spike posterior): valor inicial = base + bonus de profesión (sistema de experiencia por profesiones de RuneQuest). Se aplica una sola vez al crear; el resultado se escribe en `skill_values` y **no queda rastro**; después sube solo por el sistema de progresión actual. Cuando exista, la materialización solo rellena lo que falte. La ventana no depende de esto. El resumen de creación podrá reutilizar `SkillIconCell`.

## 8. Riesgos vigentes (informe 27a)
- Los valores del jugador en `player_new.tres` afinan «Los Telmori» (R1); `chest_01`, Curtido y los cofres dependen de qué habilidades **no** existen (R2): por eso `lockpick`, `brute_force` y `tanning` no se materializan.
- Ids persistidos (R3): no renombrar.
- Progresión de las generales: solo Entrenar, libro o entrenador (R8); progresión narrativa y objetos del mundo mudos.
- Banco de pruebas no determinista en la mejora (R13): la comprobación principal es el volcado de `skill_values` antes/después.
- `Buscar −85` en `telmori_day2_approach` da éxito imposible: pendiente de confirmar que es intencionado; no se toca.
- Datos heredados `player_base.tres` y `dash` quedan fuera de la 27b.

## 9. Criterios de aceptación
- Seis áreas visibles a la vez; 27 habilidades, cada una en una sola área, con icono y % actual debajo.
- Nombre en tooltip y en el detalle; 0 % visible y seleccionable.
- % igual al usado por la tirada; se actualiza al cambiar el dominio.
- Sin barras ni desglose Base/Profesión.
- Validado a 1152×648 y 1680×1050, con teclado, cambio de idioma en caliente y Esc para cerrar.
- Sin tokens sueltos (`Color(...)`), todo texto con `tr()`, MVVM respetado.
- Reglas de creación y progresión intactas.
- No se pierde ninguna función actual sin decisión expresa.
- **Extensibilidad:** una habilidad general nueva de prueba aparece en la ventana solo con su `.tres`, sus claves y su línea en el JSON; una sin área aparece en el último grupo; la prueba de integridad detecta las omisiones.
- **Materialización:** personaje nuevo, partida antigua cargada y compañeros tienen las 27 con valor; los valores existentes quedan idénticos (volcado antes/después: solo hay añadidos); guardar y cargar no duplica ni pierde nada; sin avisos nuevos en Depurador → Errores.

## 10. Fases (Spike 27)
- **27a (cerrada):** Fase 0, solo lectura.
- **27b:** datos y core sin UI: catálogo, ids, valores base, JSON de áreas, `ensure_skill_instance` y materializador con sus enganches, prueba de integridad, claves de `brute_force`, retirada de `sprint` y `dash`, documentación.
- **27b-2:** guardar y cargar los `skill_values` de los compañeros (cambia el formato de guardado; avisar antes de implementar).
- **27c:** ViewModel y rejilla: maqueta de 2-3 layouts, `SkillIconCell`, seis áreas visibles, tooltip, teclado, sitio para armas y magia, regla de qué habilidades se muestran.
- **27d:** detalle, selector de personaje, Entrenar (con la corrección de `_is_challenge_valid`), destello, localización, validación en partida y documentación de cierre.
Spike posterior: profesiones y cultura en la creación.

Tras cada fase se entrega `docs/habilidades_27x_informe.md`; el chat de coordinación revisa y decide. Si una fase obliga a cambiar un contrato no aprobado aquí, se avisa antes de implementar.
