# Spike 27b — Prompt de arranque (datos y core, sin UI)

Pegar en un chat nuevo del proyecto.

```text
Spike 27b — Datos y core de la ventana de habilidades (SIN UI).

Lee, por este orden: 00_indice.md, docs/habilidades_ventana_spec.md (spec vigente; manda
sobre cualquier otro documento) y habilidades_27a_informe.md (§0, §5, §8, §9 y §12b).
Flujo: Fase 0 corta sobre lo que vas a tocar (comprueba el código real, la
documentación ha fallado antes) → presenta el plan y ESPERA mi OK → implementa →
validación → informe docs/habilidades_27b_informe.md.

ALCANCE
1. Catálogo de 27 habilidades generales con la tabla de la spec §3:
   - Reutilizar ids: skill.exploration.search (Buscar), track (Rastrear), stealth
     (Deslizarse en silencio) y perception (Otear o Escuchar: lee chest_01 y propón
     cuál). Alinear su base_success_rate con la tabla (search 25, track 5, stealth 10).
     NO tocar sus valores en player_new.tres ni companion_mira.tres.
   - 23 nuevas con id skill.general.<nombre>: throw, dodge, ride, swim, row, jump,
     climb, sing, fluent_speech, oratory, native_language, animal_lore, world_lore,
     human_lore, plant_lore, crafting, first_aid, appraise, invent, conceal,
     sleight_of_hand, listen/spot (la que no reutiliza perception) y hide (Esconderse).
   - subcategory = NONE (la pantalla actual las oculta hasta la 27c), base_success_rate
     ≥ 1, claves SKILL_*_NAME y _DESC en es y en en en localization/skills.csv.
     Nombres tipo «Conocimiento animal». skill.combat.dodge NO se toca.
   - ANTES de crear los .tres, preséntame una tabla con category, stress_type y
     attribute_weights propuestos por habilidad (criterio RuneQuest/BRP por área, con
     los 6 atributos de Athelia) para que la revise.
2. JSON de áreas en data/ui/ (patrón de inventory_categories.json): schema_version,
   áreas con id, name_key, order, materialize (true en las seis generales; un bloque
   «armas y magia» con materialize false y sin habilidades), lista ordenada de skill_id
   e icono opcional. Claves de nombre de área en skills.csv (no crees un CSV nuevo).
3. API nueva aprobada: SkillSystem.ensure_skill_instance(entity_id, skill_id) -> bool
   (instancia desbloqueada, sin emitir skill_unlocked) y un materializador único
   (servicio o función estática) que lee del JSON las áreas con materialize true y, por
   cada habilidad: si falta el VALOR → set_skill_value(base_success_rate); si falta la
   INSTANCIA → ensure_skill_instance. Valor primero, instancia después. Idempotente.
   Nunca sobrescribe un valor existente.
4. Enganches (spec §5, D1): (a) creación del jugador, tras register_entity_skills y
   fuera del if/elif de _create_player_entity; (b) carga de partida en SaveSystem,
   DESPUÉS de restaurar skill_values; (c) PartyManager._register_in_systems. No en
   Skills._ready ni en register_entity genérico (los enemigos no se materializan).
5. Prueba de integridad test/test_skill_catalog_integrity.gd (spec §5 y 27a §8.4;
   escanea ficheros, no Skills.list_skills()). Los datos heredados (player_base.tres,
   dash) salen como informativos.
6. Limpieza: claves de skill.exploration.brute_force en skills.csv; retirar
   skill.exploration.sprint y skill.exploration.dash (lista TODAS las referencias,
   incluida scenes/player/player.gd:41, y espera mi OK antes de borrar nada).
   lockpick, brute_force y tanning NO se materializan (no entran en el JSON de áreas).
7. Documentación: «cómo añadir una habilidad» en athelia_referencia_sistemas.md y
   corrección en referencia_skill_definition.md (base_success_rate = valor inicial de
   materialización, además de interruptor de progresión y valor del libro).

FUERA DE ALCANCE: UI, cualquier cambio de reglas de creación o progresión, valores de
player_new.tres/companion_mira.tres, guardado de skill_values de compañeros (27b-2),
eventos nuevos, Entrenar.

VALIDACIÓN (la comprobación principal es que NO cambia nada existente)
- Volcado de skill_values del jugador y de Mira ANTES y DESPUÉS en: personaje nuevo,
  partida antigua cargada y carga de una partida guardada tras el cambio. Los valores
  existentes deben ser idénticos; solo puede haber habilidades añadidas.
- Guardar y cargar no duplica ni pierde nada; ejecutar el materializador dos veces no
  cambia nada.
- Depurador → Errores sin avisos nuevos (en particular «Skill not found for entity»
  tras un combate completo) y test de integridad en verde.
- Pasada del banco de combate con semilla (test/tools/combat_sim_runner.gd) antes y
  después, solo como comprobación de que el combate no se mueve.
- Prueba de extensibilidad: añadir una habilidad general de prueba (.tres + claves +
  línea en el JSON) la hace aparecer en el volcado sin tocar código; retírala después.

FORMATO: GDScript funcional; parches «buscar → sustituir» con ancla única (Windows/
PowerShell); ficheros nuevos antes que los parches que los usan. Si algo obliga a
cambiar un contrato no aprobado en la spec, avísame ANTES de implementar. Cada decisión
mía pendiente, numerada en el informe. Responde en español.
```
