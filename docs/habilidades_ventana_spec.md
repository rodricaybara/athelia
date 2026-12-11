# Athelia — Rediseño de la ventana de habilidades (spec vigente)

Estado: 27a, 27b y 27b-2 cerradas (2026-12-09 y 2026-12-10); spec corregida con sus hallazgos y decisiones. Parte de la propuesta trabajada con ChatGPT. Se implementa como Spike 27 en fases, una por chat; el chat de coordinación revisa cada informe. Informes: `habilidades_27a_informe.md`, `docs/habilidades_27b_informe.md`, `docs/habilidades_27b2_informe.md`.

## 1. Objetivo
Una ventana de habilidades visual y compacta: iconos con el porcentaje debajo, las seis áreas generales visibles a la vez (sin pestañas), detalle de la habilidad seleccionada a un lado. Prioridad: consultar de un vistazo el dominio del personaje. La ventana **solo lee y muestra**; no cambia reglas de creación ni de progresión.

## 2. Principios
1. Todas las habilidades generales aparecen desde el principio; no hay árboles, requisitos ni desbloqueos entre ellas.
2. Cada habilidad pertenece a una única área; las áreas son solo agrupación visual.
3. **El valor mostrado es el valor de la tirada**: `Characters.get_skill_value()` (= `CharacterState.skill_values`), el mismo que leen combate, narrativa y objetos del mundo. No existe un bono de atributos en la tirada: `attribute_weights` solo acelera la **mejora** (umbral de la tirada de mejora); la ventana lo describe así («Acelera la mejora de»), igual que la creación de personaje.
4. No se muestra desglose Base/Profesión ni barras de progreso.
5. **El catálogo debe poder crecer sin tocar código** (ver §5).

## 3. Catálogo (27 habilidades generales) — implementado en 27b
`base_success_rate` de cada `.tres` es el **valor inicial de materialización** (además de interruptor de progresión, `> 0`, y valor por defecto al aprender por libro). Los `.tres` reutilizados están alineados con la tabla (search 25, track 5, stealth 10, perception 25); los valores actuales de jugador y Mira no cambian.

- **Agilidad (7):** Arrojar 25, Esquivar 5, Montar 5, Nadar 15, Remar 5, Saltar 25, Trepar 40.
- **Comunicación (4):** Cantar 5, Habla fluida 5, Oratoria 5, Hablar idioma propio 30.
- **Conocimiento (7):** Animal 5, Mundo 5, Humano 5, Vegetal 5, Fabricación 10, Primeros auxilios 10, Valorar objetos 5.
- **Manipulación (3):** Inventar 5, Ocultar 5, Trucos de manos 5.
- **Percepción (4):** Buscar 25, Escuchar 25, Otear 25, Rastrear 5.
- **Sigilo (2):** Deslizarse en silencio 10, Esconderse 10.

### Ids (implementado)
- 4 reutilizados (los ids se guardan en partidas y escenas): `skill.exploration.search` = Buscar; `track` = Rastrear; `stealth` = Deslizarse en silencio; `perception` = **Otear** (claves `SKILL_SPOT_*`).
- 23 nuevas: `skill.general.<nombre>` en `data/skills/general/<área>/`, subcategoría `NONE`.
- Esquivar (`skill.general.dodge`) es distinta de la técnica `skill.combat.dodge` («Esquiva», cuyo % no se tira).
- **Habilidades de aventura (no se materializan):** `lockpick`, `tanning`. **Retiradas en 27b:** `sprint`, `dash` y `brute_force` (esta última autorizada por Fernando en 27b; deja `chest_01` sin salida tras fallar las ganzúas, pendiente de diseño).
- Valores de `player_new.tres` (Buscar 80, Rastrear 50, Sigilo 60, Percepción 25) sin tocar; la materialización solo rellena lo que falta.

## 4. Armas y magia
Categoría distinta de las seis áreas (no implementada aún). Hoy existe como bloque en el JSON con `materialize: false` y sin habilidades; la 27c lo rellena con las habilidades de combate que hoy ve cada entidad. La pantalla reserva una sección «Armas y magia»: franja inferior a todo el ancho (preferida mientras sean pocas) o selector General / Armas y magia (si crece); la maqueta de la 27c compara ambas. Distinguir dominio (%, icono + porcentaje) de técnicas (coste, cooldown, efectos; viven en Loadout y pueden listarse en el detalle). Sus habilidades **no** se materializan (se aprenden).

## 5. Organización en datos y extensibilidad (implementado en 27b)
**Añadir una habilidad general no requiere código.** Receta (documentada en `athelia_referencia_sistemas.md`): (1) un `.tres` en `data/skills/`, (2) sus claves `NAME` y `DESC` en `skills.csv`, (3) una línea en `data/ui/skill_areas.json`.

- `data/ui/skill_areas.json` (schema_version 1): áreas con id, `name_key` (`SKILL_AREA_*_NAME` en `skills.csv`), orden, `materialize`, lista ordenada de `skill_id` e icono opcional. **La lista de habilidades «generales» es solo la del JSON de áreas.** Motivo del JSON: `category` y `subcategory` son `@export_enum` cerrados; `SkillDefinition` no tiene `from_dict()` ni registry.
- Una habilidad que ningún bloque cite va a un último grupo y nunca se oculta. Sin icono: placeholder con siglas. `SkillDefinition` no tiene campo de icono.
- Aparece en la ventana toda habilidad general (siempre) y toda habilidad que el personaje tenga (instancia o valor), p. ej. las de aventura una vez aprendidas.
- La interfaz admite un número variable de iconos por bloque.
- **Prueba de integridad:** `test/test_skill_catalog_integrity.gd` (20 correctas, 13 informativos). Datos heredados informativos: `player_base`, `wolf_test.tres`, `loot_bag_01.tres`.
- Volcado: `test/tools/skill_values_dump.gd` (+ `.tscn`; admite `--bump=skill_id:delta`).

### D1: materialización (implementada)
`SkillSystem.ensure_skill_instance(entity_id, skill_id) -> bool` y `SkillMaterializer.materialize(entity_id)` (valor primero, instancia después; idempotente; nunca sobrescribe). Enganches: creación del jugador, `SaveSystem.load_save_state` tras restaurar `skill_values`, `PartyManager._register_in_systems`. Mira recibe las generales a valor base.

### Guardado de compañeros (27b-2, implementado)
Cada miembro de `party_members` guarda la clave **opcional** `skill_values`; `SAVE_VERSION` sigue en 7. `CharacterSystem.restore_skill_values(entity_id, values) -> int` fusiona (los guardados ganan) e ignora ids fuera del catálogo; `PartyManager.load_save_state` restaura y luego materializa. Un compañero que sale del grupo y vuelve pierde sus mejoras (no hay reserva). Evento de cambio de valor: aplazado; basta `skill_improved`.

## 6. Interfaz
### 27c: rejilla y selección
- ViewModel con datos tipados (áreas en orden del JSON, habilidades con id, `name_key`, valor, icono, bloqueada). La rejilla es la vista predeterminada de `SkillTreeScreen`; la lista antigua (detalle completo, Entrenar, Comparar, filtros) queda accesible con un **conmutador provisional hasta la 27d** para no perder funciones (la 27c confirma que es viable).
- Layout 3×2 de bloques (fila 1: Agilidad, Comunicación, Conocimiento; fila 2: Manipulación, Percepción, Sigilo) con detalle a la derecha. A 1152×648 caben ~3-4 iconos de 48 px por fila de bloque; la maqueta compara variantes.
- Componente local `SkillIconCell` (icono + %), por setters, sin `UISlot`. Icono provisional con siglas; el icono va en el JSON de áreas.
- Tooltip con nombre completo y % al hover; con teclado, el panel de detalle muestra lo mismo. Navegación con flechas, foco inicial visible. Orden fijo dentro del bloque.
- Detalle **mínimo**: icono, nombre, % y descripción. Se mantiene la cabecera actual (selector de personaje, cierre) y los contratos externos (`open(entity_id)`, señal `closed`, Esc; los usan `SceneOrchestrator` y `PlayerMenuScreen`).
- Revisar en la 27c: nombres «Esquivar» (general) y «Esquiva» (técnica) y el destino de la tabla Comparar.

### 27d: detalle completo y cierre
- Detalle: probabilidades Éxito/Especial/Crítico (`get_grade_probabilities()`), «acelera la mejora de» (`attribute_weights`), motivo de «no entrenable» y botón Entrenar.
- Destello/punto breve al subir una habilidad, escuchando `EventBus.skill_improved`.
- **Entrenar** sigue gratuito e ilimitado (coste o límite aplazado). Corregir `_is_challenge_valid`, que compara siempre con el valor del jugador también al entrenar a un compañero.
- Retirar el conmutador y la lista antigua según lo decidido; Comparar y filtros: aplazados. Las barras de progreso se quitan.
- 0 %: visible y seleccionable; sin suelo en la tirada (éxito imposible), se acepta.

## 7. Creación de personaje (fuera de esta tarea)
Modelo previsto (spike posterior): valor inicial = base + bonus de profesión. Se aplica una sola vez al crear; el resultado se escribe en `skill_values` y **no queda rastro**; después sube solo por el sistema de progresión actual. Cuando exista, la materialización solo rellena lo que falte. El resumen de creación podrá reutilizar `SkillIconCell`.

## 8. Riesgos y pendientes vigentes
- Los valores del jugador afinan «Los Telmori»; Curtido y los cofres dependen de qué habilidades no existen (por eso `lockpick` y `tanning` no se materializan).
- Ids persistidos: no renombrar.
- Progresión de las generales: solo Entrenar, libro o entrenador; progresión narrativa y objetos del mundo mudos.
- `Buscar −85` en `telmori_day2_approach` da éxito imposible: pendiente de confirmar que es intencionado.
- `chest_01` sin salida tras `lock_broken` (claves `INTERACTION_BREAK_OPEN_*` sin uso).
- Escena heredada `scenes/test/test.tscn`: aviso «Skill not found: dash» (no se toca).
- El banco de combate no materializa al jugador (solo a Mira): el enganche del jugador se cubre con los volcados; las generales no se tiran en combate.
- Compañeros: sin reserva (un compañero que sale pierde sus mejoras; decidir antes de la 27d si entrarán y saldrán). Estado de companion aún sin guardar (`definition_id`, atributos base, `character_name`, `loadout`, `equipped_modifiers`; anotado en `estado_actual.md`). El jugador restaura sus valores con un bucle propio y los guarda dos veces (sin unificar).

## 9. Criterios de aceptación
- Seis áreas visibles a la vez; 27 habilidades, cada una en una sola área, con icono y % actual debajo.
- Nombre en tooltip y en el detalle; 0 % visible y seleccionable.
- % igual al usado por la tirada; se actualiza al cambiar el dominio.
- Sin barras ni desglose Base/Profesión.
- Validado a 1152×648 y 1680×1050, con teclado, cambio de idioma en caliente y Esc para cerrar.
- Sin tokens sueltos (`Color(...)`), todo texto con `tr()`, MVVM respetado.
- Reglas de creación y progresión intactas.
- No se pierde ninguna función actual sin decisión expresa.
- **Extensibilidad:** una habilidad general nueva de prueba aparece en la ventana solo con su `.tres`, sus claves y su línea en el JSON; una sin área aparece en el último grupo. (En la 27b solo se verificó de forma estática; se ejecuta en la validación de la 27d.)
- **Materialización (cumplido en 27b):** valores existentes idénticos, solo añadidos; guardar y cargar sin duplicar; sin avisos nuevos.
- **Compañeros (cumplido en 27b-2):** las mejoras de Mira persisten al guardar y cargar.

## 10. Fases (Spike 27)
- **27a (cerrada):** Fase 0, solo lectura.
- **27b (cerrada):** datos y core sin UI.
- **27b-2 (cerrada):** guardado de los `skill_values` de los compañeros.
- **27c:** ViewModel y rejilla, selección con detalle mínimo, bloque de armas y magia, maqueta de 3 layouts. Prompt: `docs/habilidades_27c_prompt.md`.
- **27d:** detalle completo, Entrenar (con la corrección de `_is_challenge_valid`), destello, retirada de la lista antigua, prueba de extensibilidad en la práctica, validación en partida y documentación de cierre.
Spike posterior: profesiones y cultura en la creación.

Tras cada fase se entrega `docs/habilidades_27x_informe.md`; el chat de coordinación revisa y decide. Si una fase obliga a cambiar un contrato no aprobado aquí, se avisa antes de implementar.
