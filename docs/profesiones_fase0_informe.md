# Profesiones — Fase 0: auditoría

Auditoría de `docs/creacion_personaje_diseno_barbaro.md` (versión del 2026-12-13) contra el código de `athelia` (Godot 4.8). No se ha modificado código ni datos. No se ha ejecutado nada en Godot: todo sale de leer el código, salvo la tabla de probabilidades de §3.1, que es una simulación aparte.

## 1. Resumen

El diseño es viable sin rehacer sistemas. Antes de implementar hay cinco cosas que resolver:

1. **El ataque básico tira hoy su propio porcentaje** (`skill.attack.light`). «Cualquier arma se usa con el ataque básico» exige que tire la habilidad del arma equipada. Es la pieza nueva principal.
2. **Con porcentajes bajos casi no se mejora en combate**: tres fallos seguidos con una habilidad anulan su mejora de ese combate.
3. **Entrenar es gratis e ilimitado**: deja sin efecto los valores de creación y el umbral de dominio.
4. **Las partidas guardadas y Mira** recibirían las armas al 10 % si no se les dan valores.
5. **Faltan datos en el diseño**: los multiplicadores de cada habilidad general por profesión. Solo están las sumas y las armas, así que la creación no se puede implementar todavía.

## 2. Se reutiliza / se adapta / es nuevo

| Área | Estado | Ficheros y funciones | Qué cambia |
|---|---|---|---|
| Valores 0–100 por entidad | Reutiliza | `CharacterState.skill_values`, `set_skill_value()` | La creación escribe el resultado. El mínimo 1 lo aplica la calculadora (el `clamp` actual admite 0) |
| Valores base de generales | Reutiliza | `SkillMaterializer.materialize()`, `data/ui/skill_areas.json` | Solo rellena lo que falta |
| Requisito de dominio (30) | Reutiliza | `SkillDefinition.prerequisite_requirements`, `SkillSystem.learn_skill()` / `unlock_skill()` | `{habilidad_de_arma: 30}` en cada técnica |
| Tirada y grados | Reutiliza | `SkillRoller.roll_skill()`, `get_grade_probabilities()` | Sin cambios |
| Mejora por uso | Adapta | `SkillProgressionService.notify_skill_outcome()`, `_handle_failure()` | Segundo aviso para el arma cuando acierta una técnica; revisar la regla de los 3 fallos |
| Porcentaje de un ataque | Adapta | `CombatSystem._get_roll_params()` | El básico (y el de Arrojar) toma el valor del arma equipada; si la entidad no lo tiene, el suyo |
| Daño de un ataque | Adapta | `CombatSystem._effect_damage()` (`base_damage_attribute`) | Depende del arma equipada |
| Habilidades de arma (3) | Nuevo | `data/skills/weapons/*.tres`, `skills.csv`, `skill_areas.json` | Base 10, `mode` no `COMBAT` (así no entran en el Loadout) |
| Vínculo arma → habilidad | Nuevo | `ItemDefinition` (p. ej. `@export var weapon_skill_id`), `.tres` de armas | Hoy solo hay tags `weapon`, `melee`, `ranged`, `spear` |
| Equipar arma | Reutiliza | `EquipmentManager.equip_item()`, `_determine_slot()`, `get_equipped_item()` | El slot `weapon` ya existe. Falta la regla de 2 manos y escudo |
| Loadout | Adapta | `LoadoutViewModel._collect_skill_candidates()`, `_validate_skill_for_slot()` | Ofrecer solo técnicas del arma equipada |
| HUD de combate | Adapta | `CombatHubViewModel._refresh_slots()`, `_explain()` | Motivo «arma no equipada» |
| Ventana de habilidades | Adapta | `SkillTreeViewModel._build_grid_blocks()`, `skill_areas.json`, `data/ui/combat_icons.json` | Ver §3.5 |
| Creación: tirada, asignación, nombre | Reutiliza | `character_creation_viewmodel.gd` (estados `ROLLING`, `ASSIGNING`, `NAMING`), `cc_attribute_card.gd` | |
| Creación: origen, infancia, profesión, técnicas | Nuevo | Datos JSON, calculadora pura, pantallas nuevas | |
| Creación: resumen y alta | Adapta | `get_summary_data()`, `_create_player_entity()`, `request_confirm_character()` | Valores calculados, equipo y riqueza por profesión, loadout según las técnicas elegidas |
| Info de atributos | Adapta | `get_attribute_info()`, `character_creation_screen.gd:_render_info()`, `CC_INFO_ACCELERATES` | Texto y lista (ver §4) |
| Equipo inicial | Adapta | `AdventureStarter.apply()`, `data/adventures/telmori.json` | Quitar el equipo básico del jugador; conservar el de Mira |
| Guardado | Adapta | `SaveManager._restore_state()`, `PartyManager.load_save_state()` | Migración de valores de arma (D5) |
| Enemigos | Sin cambios | `skill.enemy.*` | |

## 3. Comprobaciones en el código

### 3.1 Porcentajes y progresión

- Solo mejoran el jugador y los compañeros. En combate: una tirada por habilidad marcada al terminar (ninguna si hay derrota), +1 o +2. Fuera de combate: `execute_learning_session()` (libro, entrenador, práctica, narrativa).
- La tirada de mejora es `d100 > umbral`, y el umbral **suma** la mitad de la media ponderada de `attribute_weights` (`_get_effective_value()`). Más característica significa mejorar **más despacio**.
- Los atributos no entran en la probabilidad de acertar.
- Una base 10 es válida (`base_success_rate = 0` es lo que significa «sin progresión»).
- Con `PITY_THRESHOLD = 3`, tres fallos seguidos anulan las marcas de esa habilidad en ese combate. Probabilidad de llegar a tirar mejora:

| Acierto | 2 usos | 4 usos | 6 usos | 10 usos |
|---|---|---|---|---|
| 10 % | 19 % | 20 % | 5 % | <1 % |
| 20 % | 36 % | 39 % | 18 % | 4 % |
| 30 % | 51 % | 56 % | 35 % | 14 % |
| 40 % | 64 % | 70 % | 52 % | 30 % |
| 80 % | 96 % | 99 % | 97 % | 95 % |

Un arma al 30 da técnicas al 20: con 6 usos en un combate, menos de 1 de cada 5 veces habría siquiera tirada de mejora. Cuanto más se usa, peor.

- La esquiva de combate no progresa: se resuelve sin avisar a progresión.

### 3.2 Combate

- Cada ataque tira `get_skill_value(entidad, habilidad)` de la propia técnica, más `precision_up`. No hay ninguna relación con un arma.
- `skill.general.throw` **no puede atacar**: no es `COMBAT`, no tiene efectos ni objetivo. Sí puede servir como **fuente del porcentaje** del ataque con un arma arrojadiza.
- El arma mejora con un acierto de técnica añadiendo un segundo `notify_skill_outcome()` **solo en éxito** (un fallo no debe contar para la regla de los 3 fallos del arma). Necesita valor e instancia de la habilidad de arma.
- Dominio: `learn_skill()` ya comprueba los requisitos al aprender. La técnica no aprendida no debe tener instancia ni valor, porque `Skills.can_use()` no mira `is_unlocked`.

### 3.3 Efectos de las técnicas

El combate admite `DAMAGE` (con multiplicadores, objetivo único, múltiple o área) y `BUFF` (`bleeding`, `vulnerable`, `staggered`, `weakened`, `precision_up`, `critical_bonus`, `damage_bonus`, `damage_reduction`, entre otros). No hay perforación de armadura, ni golpes múltiples, ni modificador de tirada por habilidad.

| Técnica | Trabajo | Cómo |
|---|---|---|
| Tiro certero | Solo datos | Más coste y más `value` |
| Tiro incapacitante | Solo datos | Daño bajo + `weakened` (o `staggered`) |
| Finta | Solo datos | Daño bajo + `vulnerable` con duración en turnos (`vulnerable` no se consume con un uso) |
| Estocada precisa | Código | Campo de ignorar armadura en `_mitigate_damage()`, también en `estimate_damage()` / `_expected_on_target()`; modificador de porcentaje en `_get_roll_params()` |
| Tiro rápido | Código | `_on_skill_used()` hace una sola tirada, y con dos efectos `DAMAGE` el último sobrescribe. Hace falta resolver N tiradas, con su registro, IA y avisos a progresión |

Si el modificador de porcentaje se aplica en combate, el detalle de la ventana de habilidades (que calcula desde el valor) debe explicarlo.

«Ataque a distancia» (`skill.attack.ranged`) se puede retirar: solo aparece en el kit de `player_base.tres`, que la prueba de integridad trata como heredado. Quitar también su entrada en `combat_icons.json` y sus textos.

### 3.4 Armas y Loadout

- Armas actuales: `iron_sword`, `steel_sword`, `shortbow`, `enchanted_spear` (préstamo de la aventura, sin modificadores). No hay armas de 2 manos, arrojadizas, daga ni honda.
- Propuesta: `weapon_skill_id` en el objeto (`one_handed`, `two_handed`, `ranged` o `skill.general.throw`). Sin arma = 1 mano (puño).
- Slots del Loadout: `attack_1..3`, sin relación con armas. Hay un único slot `weapon` y en combate no se cambia de arma.
- El daño hoy es incoherente: el ataque básico usa `base_damage`; `iron_sword` suma a `melee_damage`, que solo usa Barrido; `steel_sword` suma a `base_damage`; `shortbow` suma a `ranged_damage`. **La espada de hierro no mejora el ataque básico.**
- `silver_arrow` es un consumible; no hay sistema de munición.

### 3.5 Ventana de habilidades

- El cambio mínimo para las armas: citar las tres en el bloque `weapons_magic` y poner `materialize: true`; `known_filter` sigue añadiendo las técnicas conocidas. La prueba de integridad exige hoy exactamente 27 generales y pasaría a 30.
- Las técnicas con `has_progression()` ya se muestran con porcentaje, probabilidades y Entrenar.
- Las no aprendidas no aparecen. Mostrarlas como «requiere 30» sería trabajo aparte.
- Agrupar las técnicas bajo su arma pide un campo en `SkillDefinition` y cambios en `skill_grid_view.gd`.
- Faltan iconos para las técnicas nuevas y las tres armas.

### 3.6 Equipo inicial y economía

- `CharacterCreationViewModel`: `STARTING_GOLD = 50`, `STARTING_ITEMS = {}`.
- `telmori.json` entrega a jugador y Mira casco, armadura de cuero, botas, escudo y espada de hierro. `AdventureStarter.apply()` añade y equipa; no es idempotente.
- La aventura añade después 20 flechas de plata y la lanza encantada (historia: se quedan).
- Moneda `gold`. Precios: espada 200, arco corto 180, armadura de cuero 150, casco 120, escudo 100, botas 80, libro 40. La riqueza del diseño (30–500) encaja en esa escala.
- Armadura: resta plana, mínimo 1 de daño; cuero 1, casco 1, escudo 1. Las botas dan +2 DES (no afecta a derivados).
- Casi todo el equipo por profesión es nuevo: cuchillo, hacha de mano, hacha pequeña, hoz, martillo, cayado, arpón, honda o jabalina, instrumento, herramientas, cepos, cuero duro, cuirbouilli.

### 3.7 Creación de personaje

- Atributos: FUE, DES y CAR con 3D6; CON, INT y SAB con 2D6+6; una repetición. Encaja con la fórmula sin cambios. El mínimo de 30 del arma de iniciación cubre DES 3.
- `player_new` trae valores fijos (ligero 80, pesado 60, golpe de poder 50, buscar 80…). La fórmula los sustituye.
- Las 21 experiencias usan habilidades que ya existen (Otear es `skill.exploration.perception`).
- Curtir y Forzar cerraduras no pertenecen a ningún área: la fórmula no sabe qué característica usar.
- «Acelera la mejora de» es **falso** (§3.1). Con la fórmula nueva, la característica da +1 por punto al valor inicial: el texto correcto sería «Mejora el valor inicial de».

### 3.8 Compatibilidad

- **Partidas guardadas:** la materialización al cargar pondría las armas al 10; un personaje con ligero 80 atacaría al 10. Las habilidades retiradas no rompen la carga: el Loadout mostraría el slot vacío.
- **Mira:** mismo problema. Sus `.tres` deben declarar las habilidades de arma (se aplican antes que la base).
- **Enemigos:** sin cambios, por el valor propio como alternativa cuando no hay habilidad de arma.
- **Tests afectados:** `test_skill_catalog_integrity` (27 generales), `test_skill_grid_viewmodel` (contenido de «Armas y magia»), `test_character_creation_viewmodel` (oro 50, lista de habilidades de Fuerza), `save_system_test`, `ia0d_test` e `ia5a_test` (usan ligero, pesado, barrido).
- **Banco de combate:** `combat_sim_runner.gd` replica la creación con `player_new` + `AdventureStarter`. Al cambiar cualquiera de los dos, sus cifras dejan de ser comparables con las de IA-5.

## 4. Contradicciones

| # | Entre | Contradicción |
|---|---|---|
| C1 | Texto en pantalla / código | «Acelera la mejora de», pero los atributos frenan. El comentario de `_get_effective_value()` también dice que aceleran. `estado_actual.md` y las lecciones ya lo anotan |
| C2 | Diseño / código | «El arma se usa con el ataque básico»: el básico tira su propio valor |
| C3 | Diseño / datos | Ataque pesado exige hoy Ligero ≥ 50 y es `requires_unlock`; en el diseño depende de 2 manos ≥ 30 |
| C4 | Datos / código | `player_new` tiene Ataque pesado en el Loadout con valor 60, pero se registra **bloqueado**; funciona porque `can_use()` no mira `is_unlocked` |
| C5 | Diseño / combate | La infancia sube «Esquivar» (general); en combate se usa `skill.combat.dodge`, que no depende de él |
| C6 | Diseño / datos | Áreas por característica única frente a `attribute_weights` mixtos (p. ej. Buscar pondera INT 0,7 y el diseño le asigna SAB) |
| C7 | Diseño / diseño | §5 dice que los multiplicadores son datos fieles al manual, pero solo da sumas |
| C8 | Documentación / datos | `athelia_referencia_sistemas.md` pone `stunning_blow` en la tecla 3; `player_new` pone `power_strike` |
| C9 | Documentación / proyecto | Se indica Godot 4.7.2; `project.godot` es 4.8 |
| C10 | Datos / combate | La espada de hierro no afecta al daño del ataque básico |

## 5. Plan de spikes

### Spike 28 — Habilidades de arma
- **28a. Datos y tirada:** tres habilidades, textos, área; `_get_roll_params()` según arma con alternativa al valor propio; valores de Mira y de `player_new` (provisionales, iguales a los de hoy, para no mover el banco).
- **28b. Objetos:** `weapon_skill_id`, daño por arma, regla de 2 manos y escudo.
- **28c. Dominio:** requisitos de las técnicas existentes, filtro de Loadout y HUD, avisos de mejora al arma.
- **28d. Ventana** y migración de partidas.
- *Validar:* con espada, el básico tira 1 mano; con arco, Proyectil y daño a distancia; un enemigo tira como antes; en Output, un aviso de progresión para el arma.

### Spike 29 — Técnicas nuevas
- **29a.** Finta, Tiro certero, Tiro incapacitante (datos) y retirada de «Ataque a distancia».
- **29b.** Estocada precisa (perforación y porcentaje).
- **29c.** Tiro rápido (dos tiradas).
- *Validar:* pruebas sin interfaz por técnica, incluidas las estimaciones de la IA.

### Spike 30 — Creación por profesiones
- **30a.** Datos de orígenes, experiencias y profesiones; calculadora pura con pruebas (mínimo 1, iniciación 30, listas de técnicas).
- **30b.** Maqueta (2–3 layouts) y pantallas.
- **30c.** Objetos, riqueza y reparto con la aventura.
- **30d.** Texto de atributos, héroe de referencia del banco y medida del equilibrio con un personaje recién creado.

## 6. Decisiones que necesito

1. **Sentido de los atributos en la mejora.** ¿Deben acelerar? *Recomiendo* que sí (restar en vez de sumar al umbral), como paso propio antes del Spike 28, repitiendo el banco. La alternativa es dejarlo y solo corregir el texto.
2. **Regla de los 3 fallos.** *Recomiendo* quitarla o aplicarla solo a habilidades de 50 o más. Subir el valor inicial de las técnicas no basta.
3. **Entrenar gratis e ilimitado.** *Recomiendo* dejarlo solo como herramienta de desarrollo y quitarlo de la partida real cuando llegue el entrenador.
4. **Qué tira el ataque básico.** *Recomiendo* un solo «Ataque ligero» cuyo porcentaje y daño salen del arma equipada, sin valor propio en pantalla para el jugador.
5. **Partidas guardadas.** *Recomiendo* sembrar las tres armas con el valor de Ataque ligero al cargar. Si las partidas actuales son solo de prueba, descartarlas y no migrar.
6. **Técnicas y arma equipada.** *Recomiendo* que solo se puedan usar con un arma de su habilidad. Lanzar piedra, con cualquiera.
7. **2 manos y escudo.** *Recomiendo* que equipar un arma a 2 manos (o un arco) quite el escudo.
8. **Cambiar de arma en combate.** *Recomiendo* no permitirlo en la primera versión. Consecuencia: un cazador con arco no usa Golpe sangrante en ese combate.
9. **Daño por arma.** *Recomiendo* 1 mano y 2 manos sobre `base_damage`, Proyectil y Arrojar sobre `ranged_damage`, y el bono del arma siempre sobre el mismo derivado que usa el ataque. Ojo: `ranged_damage` no tiene la constante 5 de `base_damage`, así que un arco pegaría bastante menos que una espada; habría que ajustar la fórmula o el bono.
10. **Multiplicadores generales por profesión.** Necesito la tabla (profesión × habilidad). Bloquea 30a.
11. **Esquivar y Esquiva.** *Recomiendo* dejarlo así en esta versión y anotar que Esquivar no afecta al combate.
12. **Curtir y Forzar cerraduras.** *Recomiendo* pasarlas al área Manipulación (DES).
13. **Armadura nueva.** *Recomiendo* cuero duro = 1 y cuirbouilli = 2 en el cuerpo, y ajustar tras probar.
14. **Mira.** *Recomiendo* darle 1 mano igual a su Ataque ligero actual y no tocar sus técnicas.

## 7. No revisado

Pantalla de tienda, escenas `.tscn` de interfaz, la lógica interna de `combat_ai.gd` más allá de sus llamadas a las estimaciones, y el contenido completo de cada test. El equilibrio con los valores nuevos no se puede estimar sin ejecutar el banco.
