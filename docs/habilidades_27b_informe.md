# Spike 27b — Informe: datos y core de la ventana de habilidades (sin UI)

Estado: **implementado y validado.** La prueba de extensibilidad se sustituyó por verificación estática (ver §5).

## 1. Qué se ha hecho

- **Catálogo:** 27 habilidades generales. 23 nuevas en `data/skills/general/<área>/` (`skill.general.<nombre>`) y 4 reutilizadas (`skill.exploration.search/track/stealth/perception`, con `base_success_rate` alineado a 25/5/10/25). Subcategoría NONE en las nuevas, base ≥ 1, pesos de atributo que suman 1.0.
- **Áreas:** `data/ui/skill_areas.json` (schema_version 1): seis áreas con `materialize: true` y el bloque «Armas y magia» con `materialize: false` y sin habilidades. Claves `SKILL_AREA_*_NAME` en `skills.csv`.
- **Core:** `SkillSystem.ensure_skill_instance(entity_id, skill_id) -> bool` y `SkillMaterializer.materialize(entity_id)` (valor primero, instancia después; idempotente; nunca sobrescribe un valor existente).
- **Enganches:** creación del jugador (fuera del if/elif de `_create_player_entity`), `SaveSystem.load_save_state` tras restaurar `skill_values`, y `PartyManager._register_in_systems`. No hay nada en `Skills._ready` ni en `register_entity`.
- **Limpieza:** retiradas `sprint`, `dash` y `brute_force` (autorizado por Fernando); borradas sus claves y sus referencias en `player_base.tres` y `chest_01.tres`.
- **Pruebas y herramientas:** `test/test_skill_catalog_integrity.gd` y `test/tools/skill_values_dump.gd` (+ `.tscn`). Se ajustó `test_character_creation_viewmodel.gd`.
- **Docs:** receta «cómo añadir una habilidad» en `athelia_referencia_sistemas.md`; `referencia_skill_definition.md` documenta los tres usos de `base_success_rate` (interruptor de progresión, valor al aprender de un libro, valor de materialización inicial).

## 2. Validación realizada

| Prueba | Resultado |
|---|---|
| Integridad del catálogo | 20 correctas, 0 fallos, 13 informativos |
| Personaje nuevo, antes→después | `RESULTADO: OK`; los valores existentes son idénticos y solo hay añadidos (+23 valores y +23 instancias al jugador; +23 a Mira) |
| Partida antigua cargada, antes→después | `RESULTADO: OK`; mismo resultado |
| Guardar y cargar sobre partida ya materializada | 31 valores restaurados y el materializador añade +0 valores y +0 instancias, sin duplicar ni perder nada. Equivale a ejecutarlo dos veces |
| Depurador → Errores tras un combate real | Sin avisos nuevos (sin «Skill not found for entity») |
| Banco de combate con semilla, antes→después (250 combates) | Desenlace y rondas idénticos en todos los escenarios (ver §5) |
| Desincronías valores/instancias | 2 antes y 2 después, las mismas (`companion.defend` y `companion.recover` de Mira, anteriores a la 27b) |

## 3. Desviaciones respecto a la spec

- **No se añadió el modo `twice`.** La carga de `after_slot` ya demuestra la idempotencia, porque el materializador no añade nada sobre un personaje completo.
- **Textos de `stealth` y `perception`.** Pasan a «Deslizarse en silencio» y «Otear». Las claves `SKILL_PERCEPTION_*` se sustituyen por `SKILL_SPOT_*`.

## 4. Decisiones pendientes (numeradas)

1. **Tabla «Comparar».** Muestra las 27 habilidades NONE hasta la 27c. Propuesta aceptada por Fernando; se revisa en la 27c.
2. **Nombres «Esquivar» (general) y «Esquiva» (técnica de combate).** Conviene revisarlos en la 27c.
3. **`chest_01`.** Tras fallar del todo las ganzúas (flag `lock_broken`) no queda salida. Antes tampoco existía, porque el jugador no tenía `brute_force`. Si se quiere una salida, hay que diseñarla con otra habilidad. Las claves `INTERACTION_BREAK_OPEN_*` de `world_objects.csv` quedan sin uso.
4. **`scenes/player/player.gd` y `player_ui.gd`.** El dash queda inerte, con un aviso «Skill not found: dash», solo en la escena heredada `scenes/test/test.tscn`. No se tocaron.
5. **Mira.** Recibe las generales a valor base. Sus mejoras se pierden al cargar, porque sus `skill_values` no se guardan (pendiente 27b-2).
6. **Datos heredados marcados como informativos en la prueba.** `player_base` (referencias antiguas), `wolf_test.tres` (id `wolf_gray`, kit `bite` y `howl` inexistentes) y `loot_bag_01.tres` (`required_skill = "skill.any"`, comodín). Ninguno se usa; decidir si se borran.
7. **Banco de combate.** Decidir si `_create_player()` del runner debe llamar también a `SkillMaterializer.materialize("player")` para imitar fielmente el juego. Cambiaría el banco y exigiría repetir las series.
8. **Subcategoría.** Las 23 nuevas usan NONE, y las 4 reutilizadas conservan EXPLORATION hasta que la 27c defina la subcategoría o el filtro por áreas.

## 5. Banco de combate y pendiente

- **Banco de combate con semilla: hecho.** Serie `before_27b` (repo sin cambios, con `git stash -u`) contra `after_27b`, con `--scenario=all --n=50 --seed-base=1000` (250 combates, 0 cortados). Los resúmenes por escenario son idénticos:

  | Escenario | Victorias | Derrotas | Rondas medias |
  |---|---|---|---|
  | `forest_ambush` | 48 | 2 | 10.6 |
  | `lair_alerted` | 49 | 1 | 11.7 |
  | `lair_stealth` | 50 | 0 | 13.2 |
  | `weak_warriors_3` | 50 | 0 | 5.8 |
  | `wolves_3` | 50 | 0 | 5.3 |

  Las comprobaciones puntuales por semilla coinciden en desenlace y rondas. Los tiempos son equivalentes (175.4 s después y 174.9 s antes). Observación sin relación con el desenlace: en `before_27b` varios combates registran 2-6 ficheros de telemetría en `log_files`, mientras que en `after_27b` casi siempre hay uno. Parece un efecto de temporización al listar el directorio y no se ha investigado.
  - **Limitación:** `_create_player()` del runner replica la creación del personaje y no llama al materializador para el jugador. Solo materializa a Mira, a través del enganche de `PartyManager`. El banco confirma que las generales de Mira no alteran el combate. El enganche del jugador queda cubierto por los volcados, no por el banco.
- **Prueba de extensibilidad: no ejecutada** (decisión de Fernando por tiempo). Verificación estática en su lugar:
  - `skill_materializer.gd` no contiene ningún id de habilidad fijo. Solo lee `res://data/ui/skill_areas.json` y materializa lo que el JSON cita con `materialize: true`.
  - `SkillSystem` carga las definiciones por escaneo recursivo de `data/skills/`, sin lista fija.
  - Las 23 generales nuevas se añadieron solo con datos (`.tres`, claves en `skills.csv` y línea en el JSON), sin código específico por habilidad. Eso es la misma prueba, aplicada ya a 23 casos.
  - `test_skill_catalog_integrity` detecta una habilidad mal declarada (falta de claves, id duplicado, citada en el JSON y sin `.tres`).
  - Si se quiere cerrar en la práctica, queda la receta del paso 4 de «cómo añadir una habilidad» en `athelia_referencia_sistemas.md`.
