# Athelia — Rediseño de la ventana de habilidades (spec vigente)

Estado: **Spike 27 cerrado** (27a, 27b, 27b-2, 27c y 27d; 2026-12-09 a 2026-12-11). Parte de la propuesta trabajada con ChatGPT y se implementó en fases, una por chat. Informes: `habilidades_27a_informe.md`, `docs/habilidades_27b_informe.md`, `docs/habilidades_27b2_informe.md`, `docs/habilidades_27c_informe.md`, `docs/habilidades_27d_informe.md` (API final de la pantalla en su §4).

## 1. Objetivo
Una ventana de habilidades visual y compacta: iconos con el porcentaje debajo, las seis áreas generales visibles a la vez (sin pestañas), detalle de la habilidad seleccionada. Prioridad: consultar de un vistazo el dominio del personaje. La ventana **solo lee y muestra**; no cambia reglas de creación ni de progresión (Entrenar conserva su regla: gratuito e ilimitado).

## 2. Principios
1. Todas las habilidades generales aparecen desde el principio; no hay árboles, requisitos ni desbloqueos entre ellas.
2. Cada habilidad pertenece a una única área; las áreas son solo agrupación visual.
3. **El valor mostrado es el valor de la tirada**: `Characters.get_skill_value()` (= `CharacterState.skill_values`), el mismo que leen combate, narrativa y objetos del mundo. No existe un bono de atributos en la tirada. `attribute_weights` solo interviene en el umbral de la tirada de mejora; **según el código, los atributos suben ese umbral (mejora más lenta)**: la 27a lo describió al revés. La ventana los muestra como «Atributos relacionados», sin interpretar; su significado se revisa en el spike de profesiones.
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
- Esquivar (`skill.general.dodge`) es distinta de la técnica `skill.combat.dodge` («Esquiva», cuyo % no se tira). Ambos nombres se mantienen.
- **Habilidades de aventura (no se materializan):** `lockpick`, `tanning` (su paso a Manipulación se aplaza al spike de profesiones). **Retiradas en 27b:** `sprint`, `dash` y `brute_force` (esta última autorizada por Fernando; deja `chest_01` sin salida tras fallar las ganzúas, pendiente de diseño).
- Valores de `player_new.tres` (Buscar 80, Rastrear 50, Sigilo 60, Percepción 25) sin tocar; la materialización solo rellena lo que falta.

## 4. Armas y magia (implementado en 27c)
Bloque distinto de las seis áreas, en columna a la derecha. En `skill_areas.json` es el bloque `weapons_magic` con `materialize: false`, sin lista fija y con un `known_filter` (en datos: `{ "mode": "COMBAT", "hide_subcategories": ["NONE"] }`): muestra las habilidades de combate que la entidad tiene, sin acciones básicas ni habilidades de enemigo/compañero. Bloqueada (`requires_unlock`) = atenuada con «—». Técnica (sin progresión, p. ej. Esquiva) = marcada «Técnica de combate». Sus habilidades **no** se materializan (se aprenden). El coste, el cooldown y los efectos de las técnicas viven en Loadout.

## 5. Organización en datos y extensibilidad (implementado en 27b; verificada en vivo en 27d)
**Añadir una habilidad general no requiere código.** Receta (documentada en `athelia_referencia_sistemas.md`): (1) un `.tres` en `data/skills/`, (2) sus claves `NAME` y `DESC` en `skills.csv`, (3) una línea en `data/ui/skill_areas.json`.

- `data/ui/skill_areas.json` (schema_version 1): áreas con id, `name_key` (`SKILL_AREA_*_NAME` en `skills.csv`), orden, `materialize`, lista ordenada de `skill_id` e icono opcional; el bloque de armas añade `known_filter`. **La lista de habilidades «generales» es solo la del JSON de áreas.** Motivo del JSON: `category` y `subcategory` son `@export_enum` cerrados; `SkillDefinition` no tiene `from_dict()` ni registry.
- Una habilidad que ningún bloque cite, que la entidad tenga y que no sea de combate ni NONE va al último grupo («Otras habilidades») y nunca se oculta. Sin icono: siglas provisionales (repetidas hasta que haya arte). `SkillDefinition` no tiene campo de icono.
- Aparece en la ventana toda habilidad general (siempre, 0 % incluido) y toda habilidad que el personaje tenga.
- **Regla vigente (intencionada):** una general con `base_success_rate = 0` no tiene progresión: existe al 0 %, no es entrenable y se aprende por libro o entrenador. La prueba de integridad exige hoy `base_success_rate` 1–100; habrá que permitir 0 al añadir una así (p. ej. «Tocar instrumento»).
- **Pruebas:** `test/test_skill_catalog_integrity.gd` (21 correctas), `test/test_skill_grid_viewmodel.gd` (62 correctas), `tools/prueba_extensibilidad_27d.ps1` (restaura el repo byte a byte). Volcado: `test/tools/skill_values_dump.gd` (admite `--bump=skill_id:delta`).

### D1: materialización (implementada)
`SkillSystem.ensure_skill_instance(entity_id, skill_id) -> bool` y `SkillMaterializer.materialize(entity_id)` (valor primero, instancia después; idempotente; nunca sobrescribe). Enganches: creación del jugador, `SaveSystem.load_save_state` tras restaurar `skill_values`, `PartyManager._register_in_systems`. Mira recibe las generales a valor base. `SkillMaterializer.load_areas()` es el lector público de áreas (la UI lo reutiliza).

### Guardado de compañeros (27b-2, implementado)
Cada miembro de `party_members` guarda la clave **opcional** `skill_values`; `SAVE_VERSION` sigue en 7. `CharacterSystem.restore_skill_values(entity_id, values) -> int` fusiona (los guardados ganan) e ignora ids fuera del catálogo; `PartyManager.load_save_state` restaura y luego materializa. Un compañero que sale del grupo y vuelve pierde sus mejoras (no hay reserva).

## 6. Interfaz (implementada)
- Layout **C**: 3×2 áreas generales (fila 1: Agilidad, Comunicación, Conocimiento; fila 2: Manipulación, Percepción, Sigilo) y columna derecha con «Armas y magia», «Otras habilidades» (solo si hay) y, como pie, la tarjeta de detalle `SkillDetailCard`.
- **Detalle (27d):** icono, nombre, %, descripción, probabilidades Éxito/Especial/Crítico (de `SkillRoller`, sin recalcular) con el rango de tiradas D100 de cada grado, «Atributos relacionados», motivo de «no entrenable» y botón Entrenar. Técnicas: etiqueta y descripción, sin Entrenar. La selección sigue al foco del teclado.
- **Entrenar:** gratuito e ilimitado; actúa sobre la habilidad mostrada y la entidad seleccionada. `SkillProgressionService._is_challenge_valid` recibe ahora el `entity_id` entrenado (antes comparaba siempre con el jugador; cambio de core mínimo, banco idéntico).
- **Destello** en la celda al subir una habilidad de la entidad mostrada (no al abrir, cambiar de entidad ni de idioma).
- Retirados: conmutador, modo `LIST`, Comparar, filtros, pestañas, barras de progreso, `SkillCard` y 28 claves huérfanas de `translations.csv` más 21 de `skill_tree.csv`.
- Contratos externos intactos: `open(entity_id)`, señal `closed`, Esc. Tooltip, flechas, foco inicial diferido, scroll de seguridad por bloque, cambio de idioma en caliente.

## 7. Creación de personaje (fuera de esta tarea)
Modelo previsto (spike de profesiones): valor inicial = base + bonus de profesión. Se aplica una sola vez al crear; el resultado se escribe en `skill_values` y **no queda rastro**; después sube solo por el sistema de progresión actual. La materialización solo rellena lo que falte. El resumen de creación podrá reutilizar `SkillIconCell`.

## 8. Pendientes vigentes (tras cerrar el Spike 27)
- **Spike de profesiones:** reglas de creación y de mejora en partida; qué significan realmente los pesos de atributo (la discrepancia de «acelera»; revisar también el texto de la ventana de creación si lo dice); Curtir y Forzar como generales de Manipulación; permitir `base_success_rate = 0` en la prueba de integridad; Entrenar sigue sin coste ni límite.
- **Borde del especial:** el core cuenta especial hasta `habilidad / 5` inclusive (con 28 %: tiradas 2-5); Fernando contaba 2-4. Cambiar `SkillRoller.get_special_threshold` es un spike aparte (afecta a combate, narrativa y tests de IA); la ventana lo recogería sola.
- Siglas repetidas hasta que haya arte final (icono en el campo `icon` del JSON). Si «Otras habilidades» crece, revisar el reparto de alturas de la columna derecha.
- Subcategoría EXPLORATION de las 4 generales reutilizadas: sin impacto en la ventana.
- `Buscar −85` en `telmori_day2_approach` da éxito imposible: confirmar que es intencionado.
- `chest_01` sin salida tras `lock_broken` (claves `INTERACTION_BREAK_OPEN_*` sin uso).
- Escena heredada `scenes/test/test.tscn`: aviso «Skill not found: dash» (no se toca). Datos heredados: `player_base`, `wolf_test.tres`, `loot_bag_01.tres`.
- El banco de combate no materializa al jugador; las generales no se tiran en combate. Progresión narrativa y objetos del mundo mudos.
- Compañeros: sin reserva; estado de companion sin guardar (`definition_id`, atributos base, `character_name`, `loadout`, `equipped_modifiers`); el jugador restaura y guarda sus valores por un camino propio (dos veces), sin unificar.
- Ids persistidos: no renombrar.

## 9. Criterios de aceptación (todos cumplidos en 27d; tabla en su informe §5.4)
Seis áreas a la vez con icono y % del roll; nombre en tooltip y detalle; 0 % visible y seleccionable; sin barras ni desglose; 1152×648 y 1680×1050, teclado, idioma en caliente y Esc; sin `Color(...)`, `tr()`, MVVM; reglas de creación y progresión intactas salvo la corrección de `_is_challenge_valid`; extensibilidad probada en vivo; Entrenar correcto para jugador y compañero; materialización y guardado de compañeros (27b, 27b-2) sin cambios.

## 10. Fases (Spike 27)
27a (Fase 0), 27b (datos y core), 27b-2 (guardado de compañeros), 27c (rejilla y detalle mínimo), 27d (detalle completo, Entrenar, destello, limpieza y documentación de cierre): todas cerradas. Siguiente spike relacionado: profesiones y cultura en la creación.
