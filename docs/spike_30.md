# Spike 30 — Creación de personaje por profesiones (bárbaros)

Tercero de la creación bárbara. Base: `dcb8f93`, Godot 4.8. Estado: **CERRADO (2026-12-15)**. 30a, 30b y 30c validadas por Fernando; 30d medida y dada por buena. Decisión de Fernando: el rebalanceo de la aventura queda **fuera del spike**; las cifras de §30d son la referencia para cuando se aborde (§30d, «Propuestas»).

## Punto de partida (antes de tocar código)

Pruebas en verde: ia0c 67 (la documentación dice 64), ia0d 88, ia1a 159, ia1b 41, ia1c 71, ia25e 27, ia26a 140, ia2a 63, ia2b 32, ia3a 54, ia3b 54, ia3c 51, ia4a 69, ia4b 33, ia4c 57, ia5a 61, spike28 146, spike29 112, integridad del catálogo 21, rejilla de habilidades 62, creación 140, guardado 20/20. Fallos ya conocidos: `ProgressionTestScene` T17b/T18, `test_ItemSystem`, `test_item_integration` Test 6.

Banco `combat_sim_runner` (N=300, victorias / rondas medias):

| Escenario | Pesado + ligero | Política de técnicas actual |
|---|---|---|
| chain_forest_lair | 223 / 23,8 | 131 / 25,9 |
| chain_forest_lair sin pociones | 42 / 18,3 | 9 / 18,6 |
| forest_ambush | 296 / 11,3 | 283 / 13,2 |
| lair_alerted | 296 / 11,9 | 267 / 14,3 |
| lair_stealth | 300 / 13,9 | 287 / 16,0 |
| wolves_3 | 300 / 5,5 | 300 / 6,1 |
| weak_warriors_3 | 300 / 6,2 | 300 / 7,2 |

## Decisiones aprobadas

**Objetos (30b).** Nuevos, todos de 1 mano (`skill.weapon.one_handed`): cuchillo (daño 3, precio 33), hacha de mano (3, 25), hacha pequeña (3, 25), cayado (3, 20), arpón (4, 20), martillo (3, 100). Armadura (cuerpo): cuero duro (2, 100), cuirbouilli (3, 225). Sin efecto: instrumento (30), herramientas (25), cepos (10), hoz (5). Los objetos actuales no cambian.

**Otras.**
1. Cuarto hueco de ataque (`attack_4`, tecla 4): el Ataque ligero ocupa uno y el Guerrero elige tres técnicas (30b).
2. Se equipa el arma de mayor porcentaje **entre las que permiten usar alguna técnica elegida** (30b).
3. Empate del Pescador (espada de hierro y arpón): gana el arpón (30b).
4. El personaje guarda `culture_id`, `origin_id` y `profession_id` como claves opcionales, sin subir `SAVE_VERSION` (30b).

## 30a — Datos y cálculo

**Nuevo**
- `data/cultures/barbarian.json`: 5 orígenes, 21 experiencias, 8 profesiones (multiplicadores, opciones de arma, técnicas), paso de profesión (6) y mínimo del arma de iniciación (30). Añadir una cultura es añadir otro JSON y sus textos.
- `core/characters/culture_definition.gd` (`CultureDefinition`): lectura y consulta.
- `core/characters/creation_calculator.gd` (`CreationCalculator`): cálculo puro; admite selecciones a medias, devuelve el desglose (para la vista previa de 30c) y valida una selección completa.
- `core/characters/creation_catalog.gd` (`CreationCatalog`): única pieza que consulta `Skills` (base, característica, requisitos).
- `test/test_spike30_creacion.tscn`.
- 40 claves `CC_*` en `localization/character_creation.csv`.

Ningún fichero de código existente cambia; el juego se comporta igual.

**Cómo se interpreta el diseño**
- El Guerrero puede elegir cualquier técnica de sus armas dominadas, incluida Lanzar piedra si Arrojar llega a 30.
- «Arma Arrojadiza» queda como opción de arma de la profesión (Proyectil o Arrojar), y Arrojar fijo (Pastor, Pescador…) no cuenta como arma para el equipo.
- El bono de característica se redondea al entero.

**Probado**
- Spike 30: 58 OK, 0 fallos (incluye Cazador con Arrojar = 61 y 255 combinaciones de profesión, armas, iniciación y características).
- Las 208 celdas de la tabla de multiplicadores coinciden con `docs/profesiones_multiplicadores.md`.
- Las pruebas del punto de partida siguen igual.

**No probado**
- Validación en el equipo de Fernando.
- El banco no se ha repetido: 30a no toca nada que use.

## 30b — Objetos, riqueza, alta y aventura

**Nuevo**
- `core/characters/creation_outfitter.gd` (`CreationOutfitter`): puro; qué objetos lleva, cuáles salen puestos y la riqueza.
- `core/characters/character_builder.gd` (`CharacterBuilder`): da de alta al personaje desde una selección (valida todo antes de crear).
- `data/creation_provisional.json`: selección provisional de las ocho profesiones; `active` elige cuál se crea. Retirada en 30c (pasa a `test/tools/data/creation_selections.json`, solo para pruebas).
- 12 objetos con textos es/en (sin icono). Los inertes en `data/items/misc/`.
- En `barbarian.json`: `weapon_items`, `wealth`, `equipment`, `profession_weapon` e `item` de la jabalina.
- `test/tools/reference_hero.gd` y su bloque en `combat_scenarios.json`: el héroe de pruebas anterior, para el banco y las pruebas.

**Cambiado**
- La creación usa `CharacterBuilder`; el resumen muestra habilidades, objetos y dinero de la selección.
- `player_new` ya no trae valores ni técnicas; `telmori.json` no da equipo al protagonista (Mira igual).
- `CharacterState` guarda `culture_id`, `origin_id`, `profession_id` (claves opcionales); `Characters.set_background()` / `get_background()`.
- Cuarto hueco `attack_4` (tecla 4): `LoadoutState`, `InputMap`, controlador, barra, HUD y textos.
- Pruebas 28, 29, rejilla, IA-5a y creación adaptadas. La de 29a «la aventura da un arco» pasa a comprobar que no da equipo al jugador; creación baja de 140 a 137 comprobaciones.

**Cómo se interpreta**
- Armas: cada habilidad de arma a 30 o más (venga de donde venga) o elegida en la profesión.
- Arma puesta: Lanzar piedra no exige arma, así que solo restringen las demás técnicas elegidas.
- Si los atributos no permiten una técnica preferida de la selección provisional, se toma otra disponible.
- El Ataque ligero guarda su base (40); al atacar se tira el arma, como antes.
- Las partidas guardadas antes siguen cargando con sus valores y equipo.

**Probado**
- Spike 30: 97 OK, 0 fallos: las ocho profesiones empiezan la aventura con características 3, 10 y 18, sin duplicados; guardar y cargar conserva valores, habilidades, loadout, objetos, equipo, riqueza y origen.
- IA 0c–5a, 28, 29, catálogo, rejilla, creación, persistencia (7/7) y guardado (20/20) en verde.
- Banco N=300 con las dos políticas, ya sin depender de `player_new` ni de la aventura: las 14 cifras idénticas a las del punto de partida (`chain_forest_lair` 223/300 y 131/300).

**No probado**
- Nada en pantalla: barra de combate con 9 huecos (1152×648), Loadout con 4 ataques, resumen de creación y partida real.
- La escena de desarrollo `combat_arena_test_scene` usa `player_new` y ahora sale sin valores.

## 30c — Pantallas de creación

Orden elegido por Fernando: Atributos → Nombre → Origen → Infancia (3 etapas) → Profesión y armas → Técnicas → Resumen. Maqueta A (tres columnas: pasos · opciones con sus `+N` · hoja de habilidades); como primera versión, hasta que lleguen las ventanas narrativas.

**Nuevo**
- `ui/character_creation/cc_choice_stage.gd` (`CCChoiceStage`): la etapa de elecciones. Pinta `get_choice_view()` y devuelve las intenciones por señales; no toca sistemas ni el ViewModel.
- `ui/character_creation/cc_option_card.gd` (`CCOptionCard`): tarjeta de opción con bonificaciones (`Rastrear +10`), foco, elegida y teclado (Enter/Espacio).
- `test/tools/creation_driver.gd`: completa las elecciones con las intenciones públicas, para las pruebas que solo necesitan un personaje completo.
- `test/test_spike30c_pantallas.tscn/.gd`.
- 24 filas en `localization/character_creation.csv` (es/en).

**Cambiado**
- `CharacterCreationViewModel`: estado `CHOOSING`; intenciones `request_select_origin/experience/profession/weapon_choice`, `request_toggle_technique`, `request_preview_option`, `request_select_step`, `request_next_step/previous_step`, `request_continue_to_choices` (antes `..._to_summary`) y `request_back_to_choosing` (antes `..._to_naming`); consultas `get_choice_view()`, `get_skill_sheet()`, `get_step_ids()`, `get_selection_errors()`. Sin selección provisional.
- Volver atrás conserva todo y un cambio solo invalida lo que depende de él: otro origen descarta el aprendizaje; otra profesión, las armas elegidas; y siempre se retiran las técnicas que dejan de ofrecerse o sobran.
- La cifra de cada opción es la diferencia real de la calculadora (con la subida a 30 del arma de la iniciación incluida); la hoja enseña, al enfocar una opción, el valor que tendría.
- Pantalla: cabecera con cuatro etapas (`1 Atributos · 2 Nombre · 3 Historia · 4 Resumen`); el resumen añade «Tu historia» y las mejores habilidades con su valor real.
- `data/creation_provisional.json` retirado del juego.

**Probado**
- Spike 30c: 75 OK, 0 fallos (flujo, saltos, volver atrás, dependencias, técnicas, cifras y vista previa contra la calculadora, resumen, texto «Mejora el valor inicial de» frente al catálogo, es/en, la pantalla a 1152×648 y 1680×1050 con Enter sobre una tarjeta).
- Capturas de la pantalla recorrida entera a los dos tamaños, revisadas (sin recortes ni solapes).
- Resto de pruebas igual que tras 30b: Spike 30 97 OK, creación 137, 28 (146), 29 (112), IA, catálogo, rejilla, persistencia y guardado.

**No probado**
- Partida real con el ratón; Tab/flechas en la pantalla completa (solo Enter sobre una tarjeta, probado por código).
- Los iconos de los 12 objetos siguen sin existir.

**Ajustes tras la primera prueba de Fernando (30c)**
- Origen: nombres narrativos («Entre bosques, rebaños y campos»…), una descripción y los tres aprendizajes que abre. Aviso fijo: el origen no suma puntos todavía (por eso la hoja de habilidades no cambia; sí cambia con las siguientes etapas). Se quitan los chips de habilidades del origen, que parecían una bonificación.
- Profesión: aviso «▸ Elige un arma en cada grupo: …» (naranja) que pasa a «Armas elegidas. Puedes continuar.» (verde); «Siguiente» sin armas da el error `error_weapons_pending`; la lista sube a la tarjeta de la profesión elegida para que se vean sus armas.
- Armas fijas: Pescador, Artista y Fabricante (y el 1 mano fijo de Cazador y Pastor) las enseñan en «Arma fija del oficio»: `Arpón (1 mano) +12`, `1 mano`, `Martillo (1 mano)`, `Cayado (1 mano)`. Son informativas, sin foco ni selección.
- Pruebas: Spike 30c pasa a 86 OK (origen descrito, grupos pendientes, error sin armas, armas fijas de las cuatro profesiones, el Pescador continúa sin elegir).

**Ajustes tras la segunda prueba de Fernando (30c)**
- El aviso «Esta profesión no tiene arma a elegir» salía en cualquier paso con una opción elegida; ahora solo en «Profesión y armas».
- «Volver atrás» (opción 3 elegida): se conserva lo que sigue siendo válido y, al entrar en un paso que ya tenía algo elegido, aparece «Esto lo elegiste antes. Puedes cambiarlo o pulsar «Siguiente»». El aviso se apaga al cambiar algo en ese paso. `get_choice_view()["revisiting"]`.
- La niñez es común a todos los orígenes (solo el aprendizaje depende del origen), por diseño.
- Spike 30c: 102 OK (comprobaciones del aviso, y de que tras cambiar de origen la pantalla enseña las opciones del nuevo).

## 30d — Banco de equilibrio por profesión

**Método.** Cada héroe se crea con `CharacterBuilder` (como la pantalla de creación) y luego la aventura; no hay héroe de referencia. Herramienta: `test/tools/bank_hero.gd` + `test/tools/data/creation_bank.json` + `--hero=<id> --series=<a|b>` en `combat_sim_runner`. Atributos medios: FUE y DES 11, CAR 10 (3D6 ≈ 10-11) y CON, INT y SAB 13 (2D6+6). Elecciones fijas, iguales para todos: origen Comunidad y guerra, niñez «Seguías huellas», aprendizaje «Peleabas con los mayores»; iniciación con hacha corta y escudo (1 mano), salvo Cazador (primera pieza, Proyectil) y Guerrero 2M (partió un escudo, 2 manos); armas: 1 mano y Proyectil en Guerrero y Noble, Proyectil en Cazador y Pastor, 1 mano en Granjero. Caso débil: Artista con DES 6 (FUE 10, CAR 11). Mira sin cambios. N=300 por celda, semillas 1000-1299, escenario `chain_forest_lair` (emboscada + guarida avisada, con una poción cada uno).
- **Serie A, sin técnicas de la 29:** el jugador solo usa Ataque pesado, Golpe de poder y Ataque ligero. Las técnicas anteriores a la 29 exigen arma a dos manos: con 1 mano esta serie es solo Ataque ligero; solo «Guerrero 2M» las usa.
- **Serie B, con todas las elegidas:** técnicas elegidas por profesión (Finta, Estocada, Tiro certero/rápido, Sangrado…) y el Ataque ligero detrás, en el orden de la tabla del fichero de datos.
- Referencia anterior (héroe de pruebas de la 28d): 223/300 con pesado + ligero y 131/300 con las técnicas puestas primero.

**Cadena `chain_forest_lair` (victorias de 300 / rondas medias)**

| Héroe | Serie A | Serie B | Emboscada ganada A / B | Guarida ganada (de las alcanzadas) A |
|---|---|---|---|---|
| Guerrero (1M + arco) | 132 / 28,8 | 73 / 28,2 | 278 / 238 | 132/278 |
| Guerrero (2M + arco) | 127 / 24,0 | 115 / 24,3 | 268 / 268 | 127/268 |
| Noble | 179 / 32,0 | 88 / 32,5 | 287 / 256 | 179/287 |
| Cazador | 5 / 16,4 | 12 / 16,9 | 112 / 129 | 5/112 |
| Pastor | 1 / 15,7 | 3 / 16,1 | 93 / 102 | 1/93 |
| Granjero | 21 / 20,6 | 15 / 20,1 | 182 / 159 | 21/182 |
| Pescador | 1 / 15,7 | 3 / 16,1 | 93 / 96 | 1/93 |
| Artista | 1 / 15,2 | 0 / 14,8 | 79 / 60 | 1/79 |
| Fabricante | 1 / 15,2 | 0 / 15,1 | 79 / 68 | 1/79 |
| Artista, DES 6 | 3 / 15,1 | 2 / 14,5 | 75 / 58 | 3/75 |

**Otros escenarios (serie A, N=300):** `weak_warriors_3`: 300/300 con Artista, Cazador, Granjero y Noble. `lair_stealth`: Noble 286, Granjero 195, Cazador 153, Artista 112 (referencia 300).

**Sensibilidad a la armadura (serie A; variante del banco, no un objeto):** `forest_ambush` Artista 79 → 212 con armadura 3 → 300 con 6; Cazador 112 → 251 → 300. En la cadena entera con armadura 3: Artista 1 → 49 y Cazador 5 → 90.

**Lectura.**
- Solo Guerrero y Noble pasan la cadena con cierta holgura, y aun así por debajo de la referencia (223): 44 % y 60 % en la serie A. Las demás profesiones, con armas al 33-43 % (Cazador con arco 55 %), mueren en la emboscada o en la guarida: 0-7 % de la cadena, 7 % el Granjero.
- La serie B baja al Guerrero 1M (132 → 73) y al Noble (179 → 88): sigue siendo la Finta del Spike 29 (rebalanceo ya pendiente). Con 2 manos las técnicas no pierden (127 → 115).
- Contra enemigos débiles (`weak_warriors_3`) todas ganan siempre: el problema son los lobos y guerreros normales, no el combate en sí.
- El banco fuerza el peor camino: emboscada (fallo de Buscar, que ellos superan con 33-45 %) y guarida avisada. Con sigilo la cifra sube (Artista 112/300 en `lair_stealth`).
- El caso débil (DES 6) casi no se distingue del Artista medio: con armas al 33-37 % ya no hay margen que perder.
- La armadura sola no basta: con 3 puntos la emboscada se resuelve (71-84 %) pero la cadena sigue en 16-30 %.

**Propuestas (no aplicadas; decide Fernando).** No se han tocado profesiones ni multiplicadores.
1. **Armadura inicial para todas las profesiones** (cuero duro o cuirbouilli, ya existen). Datos: `equipment` de `barbarian.json`. Efecto medido: emboscada 26 % → 71 % (Artista) y 37 % → 84 % (Cazador); cadena 0-2 % → 16-30 %.
2. **Menos o más débiles enemigos en la emboscada y la guarida avisada** (datos de las escenas narrativas): es lo que más mueve la cadena, y no afecta al Guerrero si la bajada es pequeña.
3. **Más salidas sin combate** que usen las fortalezas de cada profesión (Hablar, Valorar, Sigilo): el banco ya muestra que el camino de sigilo da 37-95 %.
4. **No ajustar:** aceptar que las profesiones sin armas son una apuesta por la historia y por Mira, con aviso en la creación.
5. Ajustar primero la Finta (rebalanceo pendiente del Spike 29), porque con ella el Guerrero y el Noble ya pierden la mitad de la cadena.

**Probado:** banco: 22 series de 300 cadenas (10 héroes × 2 series + 2 de armadura), 8 de `lair_stealth`/`weak_warriors_3` y 4 de `forest_ambush` con armadura. Spike 30c 102 OK, Spike 30 97 OK, creación 137 OK.
**No probado:** `wolves_3`, `lair_alerted` y `chain_forest_lair_nopot` con los héroes nuevos; otras elecciones de origen, niñez o iniciación (cambian algún punto del valor, no el panorama); el efecto de las propuestas en la cadena (solo se midió la armadura).

