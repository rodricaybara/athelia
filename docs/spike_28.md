# Spike 28 — Habilidades de arma (informe de cierre)

Primero de la creación de personaje bárbara (los siguientes son el 29, técnicas nuevas, y el 30, creación por profesiones). Estado: **cerrado el 2026-12-14, con las cinco fases validadas en partida**.

## Punto de partida (2026-12-13)

Godot 4.8 en Linux sin interfaz, sobre el commit del cierre del Spike 27.

- Tests afectados sin fallos: IA-0a a IA-5a, IA-25e, IA-26a (142), integridad 21, rejilla 62, creación 142, guardado 20/20 (`save_system_test` no se cierra solo).
- `test/ProgressionTestScene.tscn`: T17b y T18 ya fallaban (requisitos de Ataque pesado) y siguen igual.

| Escenario (N=300) | Victorias | Rondas medias |
|---|---|---|
| chain_forest_lair | 238 | 22,9 |
| chain_forest_lair_nopot | 67 | 18,6 |
| forest_ambush | 297 | 10,8 |
| lair_alerted | 294 | 11,5 |
| lair_stealth | 300 | 13,6 |
| wolves_3 | 300 | 5,2 |
| weak_warriors_3 | 300 | 5,9 |

## Decisiones aprobadas

- **Fórmula de daño (C):** (daño del personaje + daño del arma) × técnica × grado − armadura.
  - Cuerpo a cuerpo: 1 + 0,8 FUE + 0,2 DES (`melee_damage`). Proyectil y arrojadiza: 1 + 0,3 FUE + 0,7 DES (`ranged_damage`).
  - Daño del arma = media del dado − media del puño, redondeando hacia arriba (espada de hierro 4, de acero 5, lanza encantada 4, arco corto 3, jabalina 3, gran hacha 7).
  - Los enemigos no usan arma y siguen con `base_damage`. Lanzar piedra no suma el arma equipada.
- **Barrido:** multiplicador 0,9 → 0,5.
- **Datos de prueba:** Mira y `player_new` se pueden cambiar. Mira queda con ataque básico y defensa (28d); `player_new` 1 mano 80, 2 manos 60, Proyectil 80.
- Para la 28c: medido sobre copia, una constante 5 subía la cadena a 283/300; por eso la constante 1.

## 28a — Progresión

**Cambios**
- Sin regla de los 3 fallos: fuera `PITY_THRESHOLD`, `_handle_failure`, `pity_triggered`, `consecutive_failures`, `trigger_pity`, `register_failure` y la señal `EventBus.skill_pity_triggered` (no tenía oyentes).
- `SkillTreeViewModel.free_training_enabled = OS.has_feature("editor")`: sin ella no hay botón Entrenar y pedirlo no hace nada. El motivo de bloqueo (maestro, requisitos) se sigue mostrando. Libros, entrenador y narrativa no cambian.
- `test/progression_test_scene.gd` T7 comprueba ahora la regla nueva. Prueba nueva: `test/test_spike28_armas.tscn`.

**Probado**
- `test_spike28_armas`: 10 OK. Batería de la tabla anterior: sin fallos. Banco: mismas cifras en los 7 escenarios.

**No probado**
- Build exportada real (la prueba fuerza el interruptor a falso).
- Partida jugada con la ventana de habilidades.

## 28b — Datos y tirada

**Cambios**
- `data/skills/weapons/`: `skill.weapon.one_handed` (DES), `two_handed` (FUE), `projectile` (DES). Base 10, no `COMBAT`, 2 ticks por combate. Textos es/en e icono.
- `skill_areas.json`: «Armas y magia» pasa a `materialize: true` con las tres (27 → 30 generales). Por eso ya salen en la ventana de habilidades.
- `SkillDefinition.unarmed_weapon_skill_id`: si no está vacío, la tirada usa la habilidad del arma equipada y ese valor es la de «sin arma». Solo lo declara `attack_light.tres`.
- `ItemDefinition.weapon_skill_id`: espadas y lanza encantada 1 mano; arco corto Proyectil. Nuevos `great_axe` (2 manos) y `javelin` (`skill.general.throw`), todavía sin daño ni regla de escudo.
- `CombatSystem.get_roll_skill_id()`: fuente única para la tirada, las probabilidades (HUD e IA) y el aviso de progresión. Sin valor en la habilidad del arma, se usa el propio (enemigos).
- La progresión marca la habilidad tirada: el jugador y Mira mejoran el arma, no `skill.attack.light`.
- `player_new` 80 / 60 / 80; Mira 1 mano 75.
- `combat_sim_runner.gd` materializa al héroe como la creación. Sin eso las armas no progresaban y las cadenas salían con un combate de diferencia.

**Probado**
- `test_spike28_armas`: 46 OK. Batería de afectados sin fallos (rejilla 62 e integridad 21 tras actualizarlas; 30 generales).
- Banco: mismas cifras que el punto de partida en los 7 escenarios.

**No probado**
- (Validada en partida por Fernando: 46 OK, sin errores, el Ataque ligero tira 1 mano. El combate acabó en derrota, sin tiradas de mejora.)

**A tener en cuenta**
- Las partidas anteriores cargan las armas al 10 % (no se migran): hay que empezar partida nueva.
- En la ventana, «Ataque Ligero» sigue mostrando un valor propio que el jugador ya no tira ni mejora (oculto en la 28e).

## 28c — Objetos y daño

**Cambios**
- `ItemDefinition`: `weapon_damage`, `damage_attribute` (`melee_damage` / `ranged_damage`) y `two_handed`. Las armas pierden sus modificadores de daño.
- `derived_attributes.json`: `melee_damage` = 1 + 0,8 FUE + 0,2 DES; `ranged_damage` = 1 + 0,7 DES + 0,3 FUE.
- `CombatSystem._effect_damage()`: (derivado + arma) × técnica × grado. Quien no tiene slot de arma sigue con `base_damage`. `"uses_weapon": false` en Lanzar piedra y Bola de fuego. La amenaza aparente usa el mismo cálculo.
- Barrido ×0,5.
- `EquipmentManager`: dos manos y escudo se excluyen. El objeto desplazado sigue en la mochila.
- Inventario y Party: el detalle del arma muestra «Daño del arma» y «Manos: Dos (sin escudo)», y compara el daño.
- Creación: `base_damage` pasa a oculto.
- `wolf_test.tres` sin slots de equipo, como los demás enemigos.

**Daño que cambia**
- Espada de hierro: igual que antes.
- Espada de acero: antes `base_damage` + 10, ahora `base_damage` + 1.
- Sin arma: 4 menos que antes.
- Arco corto: ahora el ataque básico usa DES y suma el arma.
- Lanzar piedra: +1 antes del multiplicador.

**Probado**
- `test_spike28_armas`: 87 OK.
- Banco: mismas cifras que el punto de partida en los 7 escenarios (el grupo lleva espada de hierro, que no cambia).
- Batería completa frente al código original: mismos resultados. `test_item_integration` y `test_character_creation_viewmodel` actualizados; `ProgressionTestScene` (T17b/T18), `test_ItemSystem` y el Test 6 de `test_item_integration` ya fallaban.

**No probado**
- Partida jugada. Gran hacha y jabalina no se consiguen en el juego (sin icono).
- El detalle de la comparación no avisa de que un arma a dos manos quitará el escudo antes de equiparla (solo «Manos: Dos»).
- Una partida antigua guardada con arco y escudo los carga los dos (no se migran).

## 28d — Dominio y técnicas

**Cambios**
- `SkillDefinition.weapon_skill_id` (arma de la que depende la técnica) y `requires_weapon`. Pesado, Golpe de poder, Barrido y Aturdidor piden 2 manos a 30; Sangrante y Temerario, 1 mano a 30; Lanzar piedra, Arrojar a 30 y sirve con cualquier arma. El requisito anterior del Pesado (Ataque ligero 50) desaparece.
- `SkillMaterializer.register_kit()` (creación y party): las técnicas del kit solo entran si el arma llega a 30. Si no, sin instancia, sin valor y fuera del loadout. Sustituye a `register_entity_skills()` + `materialize()`.
- Aprender por libro o narrativa da el valor del arma − 10. La narrativa (`unlock_skill`) ya puede enseñar una técnica sin instancia previa. Nuevo `Skills.get_missing_prerequisites()`.
- `Combat.get_weapon_block_reason()`: lo usan la ejecución (rechaza antes de cobrar), las candidatas de IA, `PlayerCombatController`, el HUD («Necesita arma: …») y el Loadout («Falta …»). Sin arma cuenta como 1 mano. Los enemigos no se ven afectados.
- Un acierto con técnica avisa también a la habilidad de arma (Lanzar piedra, a Arrojar).
- `exploration_test.gd`: fuera el bloqueo manual del Ataque pesado.
- Mira queda sin Ataque pesado. `player_new`: Pesado 50.

**Probado**
- `test_spike28_armas`: 134 OK. Actualizadas `ia0c_test` (el atacante lleva gran hacha), `ia3a_test`, `ia3c_test` y la rejilla (Mira sin Pesado).
- Batería completa: mismos resultados que el código original (`ProgressionTestScene` T17b/T18, `test_ItemSystem` 7 y Test 6 de `test_item_integration` ya fallaban).

**Banco (N=300)**: baja porque el héroe lleva espada de hierro y ya no puede usar el Ataque pesado (2 manos); solo usa el ligero.

| Escenario | Antes | 28d |
|---|---|---|
| chain_forest_lair | 238 / 22,9 | 223 / 23,8 |
| chain_forest_lair_nopot | 67 / 18,6 | 42 / 18,3 |
| forest_ambush | 297 / 10,8 | 296 / 11,3 |
| lair_alerted | 294 / 11,5 | 296 / 11,9 |
| lair_stealth | 300 / 13,6 | 300 / 13,9 |
| wolves_3 | 300 / 5,2 | 300 / 5,5 |
| weak_warriors_3 | 300 / 5,9 | 300 / 6,2 |

(victorias / rondas medias)

**No probado**
- (Validada en partida por Fernando: 134 OK; con gran hacha el Pesado avisa también a 2 manos y con espada las técnicas de 2 manos se apagan.)

**A tener en cuenta**
- La ventana de habilidades no muestra las técnicas sin aprender (no tienen instancia).
- «Ataque a distancia» sigue en el catálogo y en `player_base`, sin requisitos.

## 28e — Ventana y ajustes

**Cambios**
- Las tres habilidades de arma ya estaban en «Armas y magia» desde la 28b.
- Forzar cerraduras y Curtir pasan al área Manipulación (30 → 32 generales).
- Creación: «Acelera la mejora de» pasa a «Mejora el valor inicial de». La lista sale del campo nuevo `attribute` de `skill_areas.json` (por área, y por habilidad en las armas): DES → Agilidad, Manipulación, Sigilo, 1 mano, Proyectil; FUE → 2 manos; INT → Conocimiento; SAB → Percepción; CAR → Comunicación; CON → nada.
- `get_attribute_info()` devuelve `initial_ids` e `initial_name_keys` (antes `skill_ids` y `skill_name_keys`).
- La descripción de Esquivar avisa de que no actúa en combate.
- Ataque ligero ya no sale en la ventana de habilidades: su porcentaje propio no se usa (se oculta toda habilidad con `unarmed_weapon_skill_id`). Confirmado por Fernando en partida (2026-12-14).
- Sin migración de partidas.

**Probado**
- `test_spike28_armas`: 146 OK, con guardar y cargar (valores de arma, técnica del kit, técnica aprendida después y arma equipada).
- Actualizadas `test_character_creation_viewmodel`, `test_skill_catalog_integrity` (32 generales) y `test_skill_grid_viewmodel` (29 en las áreas; «Otras habilidades» se prueba con una habilidad creada en la prueba).
- Batería completa: solo los fallos anteriores (`ProgressionTestScene` 2, `test_ItemSystem` 7, `test_item_integration` 1). `save_system_test` 20/20.
- Banco (N=300): mismas cifras que la 28d en los 7 escenarios.

**No probado**
- (Validada en partida por Fernando: 146 OK y los cinco puntos de la validación correctos.)
- El efecto de la característica sobre el valor inicial no existe todavía (Spike 30): el texto de la creación lo anuncia antes.

**A tener en cuenta**
- Todos los aliados tienen ya Forzar cerraduras (35 de base) y Curtir (15) sin haberlas aprendido.
- El libro de curtido pasa de enseñar la habilidad a mejorarla.
- La venta de pieles del sheriff tira Curtir aunque no se haya leído el libro.
- Los cofres que piden Forzar cerraduras (`chest_01`, escenas de prueba) los puede intentar cualquiera.

