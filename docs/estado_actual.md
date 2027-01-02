# Athelia — Estado actual (hito de interfaces, Spikes 25 a 30, M-1, M-2, M-2C y M-2D, cerrados, A3b incluido)

*Actualizado: 2026-12-31, tras cerrar I-3 Fase 1 (reproducciones de las continuaciones y los cierres de turno, sin cambios de código ni de datos; Fase 2 pendiente de decisión). Desde M-2D.4 (A3b), enemigos y compañeros se mueven y el alcance se exige a los tres roles. La referencia de regresión son las líneas base `m2d4_prod_advance_*`. No hay siguiente fase de movimiento decidida; A4 no está previsto. El rebalanceo de la aventura por profesiones (Spike 30, §30d) queda para otro spike. IA-6 sigue pospuesta.*
Contrato de pantalla, tokens, resolución y antipatrones: ver `athelia_ui_architecture.md`. Historia y diagnósticos de los spikes cerrados: `athelia_historial_spikes.md` y `docs/spike_N.md`. Resumen del hito: `docs/cierre_hito_rediseno_interfaces.md`.

## Spikes del hito

| # | Spike | Estado | Depende de |
|---|---|---|---|
| 14 | Reinicio de sesión y teardown | cerrado | — |
| 15 | Cimientos del Design System | cerrado | — |
| 16 | Tienda (A y B) | cerrado | 15 |
| 16c | Devolución del préstamo `quest_loan` al sheriff | cerrado (resuelto en el 19b) | 16 |
| 17 | Inventario A (MVVM) | cerrado | 15 |
| 18 | Inventario B (rediseño con `UISlot`) | cerrado | 17 |
| 19a | Party | cerrado | 18 |
| 19b | Party: mochila a mochila, detalle, estado del compañero, regla de préstamo | cerrado | 19a |
| 20 | Loadout | cerrado | 18 |
| 21 | Árbol de habilidades (21a pantalla, 21b comparación) | cerrado | 15 |
| 21c | Árbol visual con relaciones (selector Lista/Árbol) | propuesto, fuera del hito; numeración por decidir | 21 |
| 22 | Menú del jugador | cerrado | 18, 20, 21 |
| 23 | Pantalla de inicio | cerrado | 15 |
| 24 | Game Over: rediseño visual y cierre del hito | cerrado | 14, 15, 23 |

**El hito está terminado:** las ocho pantallas usan el Design System y cumplen el contrato de `athelia_ui_architecture.md`. Lo que sigue son spikes independientes, sin orden fijado.

## Spike 25 — Rediseño de la ventana de combate

Informe: `docs/spike_25_informe.md`; plan y decisiones: `docs/spike_25_plan.md`.

| Fase | Contenido | Estado |
|---|---|---|
| 25a Acciones | Teclas según loadout, entrada única en el controlador, `defend`/`flee` como `.tres` sin coste | **cerrada** (14 pruebas, serie 79,3 % y 12,2 rondas, partida) |
| 25b Vista separada | `Combat` emite hechos (`combat_feedback`), contrato de la vista de arena, `request_target(id)` | **cerrada** (serie `c5_chain_25b` idéntica a 25a) |
| 25c Ventana nueva | Tablero 18×10, fichas, estados, botones con icono y tecla, paneles flotantes, registro plegable | **cerrada** (serie `c5_chain_25c` idéntica, 238/300; pantalla completa y ~1152×648) |
| 25d Fin de combate | Resumen con «Continuar» en victoria, huida y derrota; `SceneOrchestrator.continue_after_combat()`; bloqueo de entrada con el resumen abierto | **cerrada** (2026-12-08) |
| 25e Botín | Lista en el resumen con «Recoger» y «Recoger todo»; tirada en core; sin bolsas de mundo | **cerrada** (2026-12-08), 15 pruebas en verde (`ia25e_test` 27 OK) |

## Spike 26 — Rediseño de Character Creation

Informes: `docs/creacion_personaje_26a_informe.md`, `26b`, `26c` y de cierre `docs/creacion_personaje_informe.md`; spec vigente: `docs/creacion_personaje_spec.md`. Sin cambios de reglas, fórmulas ni flujo.

| Fase | Contenido | Estado |
|---|---|---|
| 26a Core y ViewModel | `AttributeResolver` sin entidad, `AdventureStarter.read_adventure()`, API de lectura del ViewModel, `data/ui/character_creation.json` | **cerrada** (`ia26a` en verde) |
| 26b Etapa 1 | Layout L1 de tres columnas, `CCDie`/`CCAttributeCard`/`CCPipGlyph`, tirada automática, atenuado, modal de repetir, derivados base | **cerrada** (validada a 1152×648 ES y 1680×1050 EN) |
| 26c Etapas 2 y 3 | Nombre A (formato letras latinas) y resumen C con datos reales; `skill_name_keys`, `gear_name_keys`, `derived_groups` | **cerrada** (validada a 1152×648; runner en verde) |
| 26d Integración | Fase 0 del conjunto, prueba de `skill_name_keys` en `get_attribute_info`, spec y documentación al día | **cerrada** (validación en partida OK, ia26a 141; resultados en `docs/creacion_personaje_informe.md`) |

## Spike 27 — Ventana de habilidades

Spec vigente: `docs/habilidades_ventana_spec.md`. Informes: `docs/habilidades_27a_informe.md`, `docs/habilidades_27b_informe.md`,`docs/habilidades_27b2_informe.md` y `docs/habilidades_27d_informe.md`.

| Fase | Contenido | Estado |
|---|---|---|
| 27a Fase 0 y spec | Código real, decisiones y spec de la ventana | **cerrada** |
| 27b Datos y core (sin UI) | 27 habilidades generales (23 `.tres` nuevos + 4 reutilizados), `data/ui/skill_areas.json`, `SkillMaterializer` y `SkillSystem.ensure_skill_instance()`, enganches en creación, carga y party, prueba de integridad, retirada de `sprint`, `dash` y `brute_force` | **cerrada** (2026-12-09): integridad 20 OK; volcados antes/después idénticos salvo añadidos; banco de combate (250 combates) idéntico. Sin ejecutar: prueba de extensibilidad (verificación estática en el informe) |
| 27b-2 Companions | Guardar los `skill_values` de los companions (clave opcional skill_valuespor companion en el guardado yCharacters.restore_skill_values(); SAVE_VERSION sigue en 7) | **cerrada** (2026-12-10): `save_system_test` 20/20 (`docs/habilidades_27b2_informe.md`) |
| 27c Rejilla | Rejilla de las seis áreas con iconos y %, «Armas y magia» y «Otras habilidades» (`known_filter` en `skill_areas.json`), detalle mínimo, teclado, cambio de idioma en caliente; `SkillIconCell`, `SkillGridView`, `GridCell`/`GridBlock` en el ViewModel; sin cambios en el core | **cerrada** (2026-12-10): `test_skill_grid_viewmodel` 32 OK, integridad 21 OK y validada en partida. Sin conmutador: solo rejilla, sin botón Entrenar ni Comparar hasta la 27d |
| 27d Detalle completo | `SkillDetailCard` como pie de la columna derecha (probabilidades de `SkillRoller`, atributos relacionados, motivo, Entrenar), Entrenar gratuito e ilimitado también al 0 %, destello en `skill_improved`, `_is_challenge_valid` con el `entity_id` entrenado (core, 4 líneas), retirada de LIST/Comparar/filtros/`SkillCard`, prueba de extensibilidad en vivo, documentación de cierre | **cerrada** (2026-12-11): tests, banco, extensibilidad, integridad y partida validados (`docs/habilidades_27d_informe.md` §5) | Detalle completo de la habilidad, botón Entrenar (y `_is_challenge_valid`), flash en `skill_improved`, coste/límite de entrenamiento; decidir qué se hace con el modo `LIST`/Comparar del ViewModel | pendiente |

## Spike 28 — Habilidades de arma

Informe: `docs/spike_28.md`; diseño: `docs/creacion_personaje_diseno_barbaro.md`; tablas: `docs/profesiones_tablas_armas.md`. Prueba: `test/test_spike28_armas.tscn` (146 OK).

| Fase | Contenido | Estado |
|---|---|---|
| 28a Progresión | Fuera la regla de los 3 fallos; Entrenar gratis solo en el editor | **cerrada** |
| 28b Datos y tirada | 1 mano, 2 manos y Proyectil; el ataque ligero tira la del arma | **cerrada** |
| 28c Objetos y daño | Daño de arma, fórmula nueva, dos manos sin escudo, gran hacha y jabalina | **cerrada** |
| 28d Dominio y técnicas | Técnicas con arma a 30 y arma adecuada; el acierto mejora también el arma | **cerrada** |
| 28e Ventana y ajustes | Curtir y Forzar en Manipulación, texto de la creación, aviso en Esquivar, Ataque ligero oculto | **cerrada** (2026-12-14) |

**Banco `combat_sim_runner` tras la 28d** (N=300, victorias / rondas; sustituye como referencia a las cifras de IA-5c): `chain_forest_lair` 223 / 23,8 · `chain_forest_lair_nopot` 42 / 18,3 · `forest_ambush` 296 / 11,3 · `lair_alerted` 296 / 11,9 · `lair_stealth` 300 / 13,9 · `wolves_3` 300 / 5,5 · `weak_warriors_3` 300 / 6,2. La bajada en las cadenas se debe a que el héroe lleva espada y ya no usa el Ataque pesado.

## Spike 29 — Técnicas nuevas

Informe: `docs/spike_29.md`. Prueba: `test/test_spike29_tecnicas.tscn` (112 OK).

| Fase | Contenido | Estado |
|---|---|---|
| 29a | Finta, Tiro certero, Tiro incapacitante; fuera «Ataque a distancia»; sin arma no hay técnicas | **cerrada** |
| 29b | Estocada precisa (porcentaje reducido, ignora armadura) | **cerrada** |
| 29c | Tiro rápido (dos disparos) | **cerrada** (2026-12-14) |

**Banco tras el 29** (N=300), con la política nueva del jugador automático: `chain_forest_lair` 131 · `_nopot` 9 · `forest_ambush` 283 · `lair_alerted` 267 · `lair_stealth` 287 · `wolves_3` y `weak_warriors_3` 300. Para comparar solo cambios de código, política `["skill.attack.heavy", "skill.attack.light"]`: cifras de la 28d (cadena 223).

## Spike 30 — Creación por profesiones

Informe: `docs/spike_30.md`; diseño: `docs/creacion_personaje_diseno_barbaro.md`. Pruebas: `test_spike30_creacion` (97 OK), `test_spike30c_pantallas` (102 OK), creación (137 OK).

| Fase | Contenido | Estado |
|---|---|---|
| 30a | Datos de la cultura bárbara y calculadora de habilidades | **cerrada y validada** |
| 30b | Objetos, riqueza, alta desde una selección, cuarto ataque (tecla 4), guardado del origen | **cerrada y validada** |
| 30c | Pantallas de elecciones, «Volver atrás», fuera la selección provisional | **cerrada y validada** (2026-12-15) |
| 30d | Banco por profesión (N=300) | **cerrada** (2026-12-15); rebalanceo de la aventura fuera del spike |

**Banco 30d** (cadena `chain_forest_lair`, victorias de 300, serie sin técnicas de la 29 / con todas): Guerrero 1M 132 / 73 · Guerrero 2M 127 / 115 · Noble 179 / 88 · Cazador 5 / 12 · Pastor 1 / 3 · Granjero 21 / 15 · Pescador 1 / 3 · Artista 1 / 0 · Fabricante 1 / 0 · Artista con DES 6 3 / 2. Referencia del héroe de pruebas anterior: 223 / 131. Armadura 3 (variante del banco): Artista 1 → 49 y Cazador 5 → 90.

## M-1A — Modelo espacial del tablero de combate

Informe: `docs/movimiento_m1a_informe.md`; spec: `docs/movimiento_m1a_spec.md`. Pruebas: `iam1a_test` (79 OK) e `iam1a_combat_test` (57 OK). Sin cambios de reglas, IA ni resultados.

| Tarea | Contenido | Estado |
|---|---|---|
| T1 | `data/combat/board_layout.json` (18×10, zonas) | **cerrada** |
| T2 | `CombatBoardState` y su prueba pura | **cerrada** (79 OK) |
| T3 | `combat_preparing`, integración en `Combat`, getters | **cerrada** |
| T4 | `CombatTokenData.cell`, ViewModel y `CombatBoardView.configure` | **cerrada**, validada en partida (dos resoluciones, sin errores) |
| T5 | Refuerzos, `companion_joined` y pendientes | **cerrada**; compañero en combate visto en partida (F3), refuerzo solo por prueba |
| T6 | Casilla liberada al huir, conservada al caer | **cerrada** (por prueba; no visto en partida) |
| T7 | Regresión | **cerrada**: 18 pruebas en verde en la máquina de Fernando; banco `chain_forest_lair` idéntico a N = 60 (la serie de N = 300 no se ejecutó) y los cinco escenarios sueltos del banco idénticos antes y después (n = 50, semilla 1000, 250 combates por versión) |
| T8 | Documentación de cierre | **cerrada** |

## M-1B — Movimiento del protagonista en combate

Informe: `docs/movimiento_m1b_informe.md`. Pruebas: `iam1b_test` (55 OK), `iam1b_combat_test` (75 OK) e `iam1b_arena_test` (72 OK). Sin cambios de reglas, IA ni resultados del simulador.

| Fase | Contenido | Estado |
|---|---|---|
| B1 Núcleo | `CombatBoardState.reachable/path_to/move`, presupuesto y `Combat.request_move`, `combatant_moved`, `movement_points` | **cerrada y validada en partida** |
| B2 Arena | Modo movimiento (M, ratón, teclado), casillas, animación, bloqueo de entrada, indicador «Movimiento [M] n/m» | **cerrada y validada en partida** (1152×648 y pantalla completa) |
| B3 Cierre | Banco, informe y documentación | **cerrada**: cinco escenarios (n = 50) y `chain_forest_lair` (N = 60, 25 de 60) idénticos a la base; N = 300 sin ejecutar |

## M-1C — Alcance de armas y habilidades

Informe: `docs/movimiento_m1c_informe.md`; spec: `docs/movimiento_m1c_spec.md`. Pruebas: `iam1c_test` (49 OK), `iam1c_combat_test` (85 OK), `iam1c_arena_test` (38 OK) y `test_range_integrity` (10). Sin cambios de reglas, IA ni resultados del simulador.

| Fase | Contenido | Estado |
|---|---|---|
| B1 Datos y núcleo | `weapon_range`, `range_cells`, `range_rules.json`, consultas y aplicación en `Combat` apagada | **cerrada**: pruebas en verde en la máquina de Fernando y combate normal sin errores |
| B2 Arena | Área de alcance, enemigos fuera de alcance, tecla V y previsualización en los botones | **cerrada**: 24 pruebas en verde en la máquina de Fernando y vista en partida |
| B3 Cierre | Banco, informe y documentación | **cerrada** (2026-12-16): cinco escenarios (n = 50) y `chain_forest_lair` (N = 60) con los mismos combates que la base (solo cambia `config_hash`); N = 300 sin ejecutar |

**Interruptor de M-2** (spec de M-1C, §6): encendido para el protagonista desde M-2C A2 y para los enemigos desde M-2D.3 (hoy `enforced_for: ["player","enemy","companion"]`). Desde M-2D.4 también para los compañeros; `NO_ATTACKER_CELL` sigue fuera de `STALE_REASONS`.

## M-2A — Núcleo del movimiento de IA, sin activar

Informe: `docs/movimiento_m2a_informe.md`; spec: `docs/movimiento_m2_spec.md`. Pruebas: `iam2a_test` (60 OK), `iam2a_combat_test` (107 OK), `iam2a_arena_test` (33 OK) y `test_movement_rules` (5).

| Parte | Estado |
|---|---|
| Implementación y pruebas | hechas; 27 de 27 en verde en la nube |
| Banco con interruptores vacíos | mismos eventos que M-1C: cinco escenarios (n = 50) y `chain_forest_lair` (N = 60); N = 300 sin ejecutar |
| Validación de Fernando (runner y combate normal) | hecha el 2026-12-17, sin avisos en el Depurador |

Un enemigo con la moral rota no se mueve (decidido en M-2B). Un actor aturdido no se mueve (decidido y aplicado en M-2B/M-2R).

## M-2B — Interfaz del alcance, condiciones del movimiento de IA y simulador, sin activar

Informe: `docs/movimiento_m2b_informe.md` (incluye la lista de comprobación manual); spec: `docs/movimiento_m2b_spec.md`. Pruebas: `iam2b_test` (43 OK), `iam2b_combat_test` (55 OK) e `iam2b_arena_test` (63 OK).

| Parte | Estado |
|---|---|
| Implementación y pruebas | hechas; 30 de 30 en verde en la nube |
| Banco con interruptores vacíos y política `none` | mismos eventos que M-2A: cinco escenarios (n = 50) y `chain_forest_lair` (N = 60); N = 300 sin ejecutar |
| Series cortas con `advance` y `hold` (`wolves_3` y `weak_warriors_3`, n = 20) | sin combates cortados ni errores de script |
| Validación de Fernando (runner, interfaz e interruptores en local) | hecha el 2026-12-17, sin errores |

**Antes de activar en M-2C:** el bloqueo por caídos queda resuelto en M-2R (abajo).

## M-2R — Caídos y aturdimiento (Parte 2), sin activar

Informe: `docs/movimiento_m2r_informe.md`; spec: `docs/movimiento_m2r_parte2_spec.md` (v3). Pruebas: `iam2r_stagger` (23 OK), `iam2r_fall` (107 OK) e `iam2r_arena` (39 OK).

| Parte | Estado |
|---|---|
| Implementación y pruebas | hechas; 36 de 36 en verde en la nube (33 escenas `ia*` y 3 de integridad) |
| Banco `none` con interruptores vacíos | idéntico evento a evento a M-2B: 250 combates (28.397 eventos) y `chain_forest_lair` N = 60 (17.374) |
| Bancos `advance` y `hold` con interruptores encendidos (n = 12) | 0 cortados (la base cortaba 14 con `advance` y 2 con `hold`) |
| Validación de Fernando (tests, ratón sobre cadáveres, ataque desde un cadáver, Defender aturdido) | hecha el 2026-12-18 |

Reglas nuevas: el caído libera su casilla (se cruza, se pisa y se levanta en la suya o la más cercana libre); Defender, Huir y un turno saltado gastan el aturdimiento una sola vez; la IA aturdida no se mueve; no se usan consumibles sobre un caído en combate. La intermitencia de `iam2a_arena` (6 de 12 en la base) no era del test: la causa y su corrección están en la sección siguiente. Sin probar a mano: Huir aturdido (cubierto en `iam2r_stagger`). Fichas vivas sobre cadáveres, vistas en M-2C A1b.

## M-2R — Protección de continuaciones de turno, sin activar

Informes: `docs/movimiento_m2r_arena_diagnostico.md` (diagnóstico), `docs/movimiento_m2r_continuaciones_fase0.md` (Fase 0 de la corrección) y `docs/movimiento_m2r_continuaciones_informe.md` (cambios y pruebas; el parche está en `docs/movimiento_m2r_continuaciones_parche.md`). Prueba: `iam2r_continuations` (32 OK).

| Parte | Estado |
|---|---|
| Diagnóstico de `iam2a_arena` | hecho (2026-12-18): defecto del producto, no del test. Una espera de turno (`enemy_turn_delay`) de un combate anterior sobrevivía a `end_combat` y actuaba sobre el siguiente (segundo `enemy_turn_started`, presupuesto de movimiento reasignado) |
| Corrección (opción B de la Fase 0) | hecha: contador `_turn_step_id` en `GameLoopSystem`, capturado por las cuatro esperas temporizadas y por el `process_frame` del turno del jugador; 51 líneas añadidas, 0 quitadas |
| Verificación en la nube | `iam2r_continuations` 32 OK con el parche y 22 OK (10 fallos esperados) sin él; `iam2a_arena` con retardos aleatorios 20 de 20 (9 fallos de 20 sin parche) y con `--fixed-fps 500` 3 de 3 (3 fallos de 3 sin parche) |
| Validación de Fernando (Windows) | hecha el 2026-12-18: batería de 34 pruebas en verde, `iam2a_arena` 20 de 20 y 5 de 5 con `--fixed-fps 500` |

En juego normal no hay descartes; solo aparecen en pruebas que cortan un combate con esperas pendientes. No se ha tocado ninguna regla, la IA, el RNG ni los interruptores (`enforced_for` y `ai_movement_for` siguen vacíos). **Antes de M-2C no queda nada de este bloque pendiente**; los hallazgos al margen están en «Motor».

## M-2C.1b — Series de medición N=300, sin cambios de código del juego

Informe: `docs/movimiento_m2c1b_informe.md`. Prueba: `iam2c1b_compare` (48 OK). Solo se tocó `test/` y `test/tools/`; interruptores solo por argumentos del simulador.

| Parte | Estado |
|---|---|
| Herramienta de comparación emparejada (`combat_compare`, CLI y `run_m2c1b.ps1`) | hecha; unidad de emparejado `escenario#índice` con la semilla base de la cadena |
| Matriz de 39 series (E0 y E1a, E1b, E2 y E3 × `none`, `advance`, `hold` × `all`, `chain`, `nopot`) | cerrada (2026-12-22): 0 cortados, 0 `player_stuck`, 0 bloqueantes |
| 24 series de armas y `kite` (4 héroes × 3 políticas × `wolves_3`/`forest_ambush`, reglas E3) | cerrada: 0 cortados, 0 stuck |
| 52 comparaciones frente a E0 y entre políticas | hechas (`compare.json/md`) |
| Fase A | reproducibilidad (Fase A anterior y mismo commit), muestreo activado/desactivado e importación doble: sin cambios ni errores; sin medir el orden de `conditions` ni `none` con n=10 |

Referencia: E0 de esta tanda (`chain_forest_lair` 131/300, `_nopot` 9/300, cinco escenarios 1437/1500). Arreglo de `combat_report.gd` (acción nula del aturdimiento de la emboscada). `-Fase Comprimir` ejecutada (2026-12-22): los `combat_*.jsonl` de las series resumidas están comprimidos; para volver a comparar hay que descomprimirlos. Sin nada pendiente en Windows. 
## M-2C — Activación del movimiento y del alcance

Spec: `docs/movimiento_m2c_spec.md`; medidas y decisiones: `docs/movimiento_m2c_medidas.md`; cierre de A1: `docs/movimiento_m2c_a1_informe.md`; cierre de A2: `docs/movimiento_m2c_a2_informe.md`.

| Parte | Estado |
|---|---|
| M-2C.0 auditoría y M-2C.1a herramientas | cerradas (`docs/movimiento_m2c0_informe.md`, `docs/movimiento_m2c1a_informe.md`) |
| M-2C.2 decisión y M-2C.2a extracción | cerradas (2026-12-22); A3 pospuesto |
| A1a `ai_movement_for: [enemy]` | **cerrada y validada en partida** (2026-12-22) |
| A1b `ai_movement_for: [enemy, companion]` | **cerrada y validada en partida** (2026-12-23); 38 escenas en verde en Windows |
| A2 `enforced_for: [player]` | **cerrada y validada en partida** (2026-12-23); 39 escenas en verde en Windows |
| A3 alcance para todos | cerrado: A3a (enemigos) en M-2D.3 y A3b (compañera) en M-2D.4 |
| A4 alcance de armas | no previsto |
| M-2C.4 cierre | **cerrada** (2026-12-25): líneas base de producción (`docs/movimiento_m2c_lineas_base.md`), informe `docs/movimiento_m2c_informe.md` |

Líneas base de M-2C.4 (E2, `enforced_for: ["player"]`; `advance`, semilla 1000, N = 300, commit `91fa30c`): 1429/1500 combates en los cinco escenarios, 141/300 cadenas en `chain_forest_lair` y 12/300 en `_nopot`. **Referencia histórica:** ya no es la de producción, pero no se borra ni se sobrescribe; hace falta para comparar y comprobar la reversibilidad.

## M-2D — Alcance exigido a enemigos y compañera

| Parte | Estado |
|---|---|
| M-2D.0 diagnóstico | **cerrada** (2026-12-27), solo medición (`docs/movimiento_m2d0_informe.md`) |
| M-2D.1 traza pasiva | **cerrada** (2026-12-27), solo medición (`docs/movimiento_m2d1_informe.md`) |
| M-2D.2 desempate (`tie_reachable_for`) | **cerrada** (2026-12-27): implementado y **apagado**, experimental (`docs/movimiento_m2d2_series_informe.md`) |
| M-2D.3 (A3a) `enforced_for: [player, enemy]` | **cerrada y validada en partida** (2026-12-28, commits `9d810fd` y `f9f9e1b`; `docs/movimiento_m2d3_informe.md`) |
| M-2D.4 (A3b) `enforced_for: [player, enemy, companion]` | **cerrada** (2026-12-29, commits `f354a05` y `b67ec73`; validación en partida parcial; `docs/movimiento_m2d4_informe.md`) |

**Referencia de producción:** commit `b67ec73`, líneas base `m2d4_prod_advance_{all,chain,nopot}` (`advance`, semilla 1000, N = 300, Linux): 1454/1500 combates en los cinco escenarios, 159/300 cadenas y 40/300 sin pociones. PE (`m2d3_prod_advance_*`: 1465, 168, 54) se conserva para la reversibilidad.

**Validado en partida (2026-12-29, cuatro combates):** `lair_alerted`, compañera con arco, órdenes `attack_weakest`, `attack_dangerous` y `defensive`, Huir y Lanzar piedra (`docs/movimiento_m2d4_informe.md` §6). **Validación manual (2027-01-02):** `protect` y Lanzar piedra en área comprobados, Depurador → Errores vacío; `conserve` y Recuperar no se activan con el kit actual de Mira (§9).

## Integridad del núcleo

| Fase | Estado |
|---|---|
| I-1: el objetivo debe ser un adversario (salvo `SELF`) | **cerrada y validada en partida** (2026-12-29, commits `4283295` y `d09a263`; `docs/integridad_i1_informe.md`; `docs/integridad_i1_fase0_informe.md`; `docs/integridad_i1_fase1_spec.md`). La referencia sigue siendo `m2d4_prod_advance_*` (1454/1500, 159/300, 40/300), confirmada por la identidad de I-1 |
| I-2: un actor sin PV, caído o huido no ejecuta acciones | **cerrada y validada** (2026-12-30: batería en Windows y un combate, commits `8888989` (spec de Fase 1) y `5ff1d24` (cambio y prueba); `docs/integridad_i2_informe.md`; `docs/integridad_i2_fase0_informe.md`; `docs/integridad_i2_fase1_spec.md`). Sin series de combates |
| I-3: continuaciones de turno de la IA y comprobación de turno | **Fases 0 y 1 cerradas** (2026-12-31). Fase 0, solo lectura (commit `38c038f`; `docs/integridad_i3_spec.md`, `docs/integridad_i3_fase0_informe.md`). Fase 1, solo pruebas (commit `afee8e9`: `test/ia_i3_test.*` e informe; `docs/integridad_i3_fase1_spec.md`, `docs/integridad_i3_fase1_informe.md`): H1–H4 confirmadas ejecutando, ninguna con vía de producción conocida; H5 cierta solo en parte. Nada corregido. **Fase 2 pendiente de decisión** |

**Opciones de la Fase 2 de I-3 (registradas, sin decidir):**

- (a) No corregir y conservar las pruebas de caracterización.
- (b) Solo la opción A (la IA compara el paso de turno), para H1 y H2.
- (c) Comprobar antes el fotograma de H1: que no haya vía real está **deducido** en el informe (el turno del jugador espera un frame).
- Sobre la tabla G (§6 del informe, todo deducido): el cierre idempotente por paso cubre F-H3a pero **no F-H4** (la repetición sale del descuento del índice en `_on_character_died`, no de un segundo cierre), y en la variante conectada la opción A solo descarta la continuación antigua si el paso se guarda en la propia corrutina.

**Pendiente (registrado, sin arreglar):**

- Defender y Huir: sus módulos solo se reinician al acabar un combate. Deducido, sin reproducir: una huida pedida fuera de combate se resolvería en el siguiente (hoy solo emite `PlayerCombatController`).
- Un actor con 0 PV puestos a mano, sin caída, todavía puede moverse.
- Una futura habilidad de apoyo a aliados necesitará su propio `target_type`.
- Auditoría de Codex: C-01 y C-03 ya conocidos y decididos; C-02 y D-03 sin tratar; C-04 y C-05 confirmados ejecutando (I-3 Fase 1), sin vía de producción conocida y sin corregir (`docs/integridad_i3_fase1_informe.md`); D-01 y D-02 sin estado anotado.
- Lanzar piedra con la regla de I-1: impacto en área visto en partida el 2027-01-02 (`docs/movimiento_m2d4_informe.md` §9).
- Los pendientes de M-2D.4 siguen donde estaban (arriba y en «Pendientes sin spike asignado»).
- D-03 (`range_rules.json` ilegible → alcance permisivo): fase corta aparte, posible I-4.
- F-H3b y F-H3c **no reproducidas** (ruta directa `companion_action_completed`, sin emisor fuera de las pruebas); se reabren si aparece un emisor.
- `combat_action_completed` se emite antes de que conste el cooldown de la habilidad usada.
- Solo en el clon de Linux, al cargar: `Failed loading resource: res://localization/narrative_scenes.en/es.translation`. En la ejecución de Fernando en Windows no aparece; no consta como defecto del proyecto.
- `test_item_integration`: falla el **Test 6** (equipar un ítem que no está en el inventario no da error; en Linux el ítem tampoco quedó equipado). La escena no termina sola (**deducido**: no llama a `get_tree().quit()`) y su resumen imprime conclusiones de texto fijo («FASE 2 VALIDADA») aunque el Test 6 falle. Preexistente (ya consta en `docs/spike_28.md`, `spike_29.md` y `spike_30.md`) y sin relación con I-3. Por ver aparte: si es un hueco real de `EquipmentManager` o una prueba obsoleta.

## IA de combate

Spec vigente: `docs/ia_combate_spec_v1_7_1.md`. Las specs e informes de IA-0 a IA-5 (`docs/ia_combate_ia<N><x>_spec.md` / `_informe.md`, `ia_combate_ia0_plan.md`, `docs/ia_combate_fase0.md`) están solo en el repo y resumidos en `athelia_historial_spikes.md`. Versión de la IA: `0.6.0` (`docs/ai_changelog.md`).

| Fase | Contenido | Estado |
|---|---|---|
| Fase 0 | Código real y 7 decisiones de diseño | cerrada (2026-11-11) |
| IA-0 (a–d) | Robustez de acciones, combate por turnos, estimaciones y candidatas, datos | **cerrada** (2026-11-14 a 16), informes `docs/ia_combate_ia0<x>_informe.md` |
| IA-1 (a–c) | Contratos, telemetría, `TargetPicker` y gestión de fallos | **cerrada** (2026-11-19 a 25) |
| IA-2 (a–b) | Evaluador `CombatAI`; los enemigos eligen skill y objetivo | **cerrada** (2026-11-26 y 27) |
| IA-3a | Motor de órdenes: `CombatOrders`, `AIDecisionRunner`, Mira con el evaluador y perfil `companion`, señales y telemetría | **cerrada** (2026-11-28), `ia3a_test` 54 OK, resto de pruebas de IA en verde y dos partidas (seis enemigos con Mira, con y sin telemetría): `docs/ia_combate_ia3a_informe.md` |
| IA-3b | Selector de orden en combate (botón y atajo T) | **cerrada** (2026-11-29), `ia3b_test` e `ia3a_test` 54 OK y combates reales: `docs/ia_combate_ia3b_informe.md` |
| IA-3c | Orden por defecto en `Party` y su pantalla, guardado v7 y retirada de `CompanionStrategy` | **cerrada** (2026-11-29), `ia3c_test` 51 OK y validada en partida: `docs/ia_combate_ia3c_informe.md` |
| IA-4a | Moral individual y huida (motor); fuera la moral de grupo | **cerrada** (2026-11-30), `ia4a_test` 69 OK, resto de pruebas de IA en verde y validada en partida: `docs/ia_combate_ia4a_informe.md` |
| IA-4b | Arena y registro de combate ante la huida | **cerrada** (2026-12-01), `ia4b_test` 33 OK, resto de pruebas de IA en verde y validada en partida: `docs/ia_combate_ia4b_informe.md` |
| IA-4c | Contrato de resultados (`CombatResult`, `combat_result_ready`) | **cerrada** (2026-12-01), `ia4c_test` 57 OK, resto de pruebas de IA en verde y cinco partidas: `docs/ia_combate_ia4c_informe.md` |
| IA-5a | `kill_possible` con información observable y banco de pruebas (jugador automático, ejecutor, informe, línea base de armadura 0-12) | **cerrada** (2026-12-02), `ia5a_test` 61 OK, resto de pruebas de IA en verde y dos partidas: `docs/ia_combate_ia5a_informe.md` |
| IA-5b | Equilibrio del escenario (armadura de los objetos, poción, cadenas en el banco) | **cerrada** (2026-12-02), alcance reducido; 82,3 % de victorias en la cadena con una poción por personaje: `docs/ia_combate_ia5b_informe.md` |
| IA-5c | Ajuste de la IA (moral de bandidos y soldados, `companion.defend`, series de órdenes de Mira) | **cerrada** (2026-12-03), alcance reducido; victorias de la cadena 79,0 %, `AI_VERSION` 0.6.0 |

**Pruebas:** `.\test\run_ia_tests.ps1` ejecuta 46 escenas con I-3 (`ia_i3`, 61 comprobaciones: V 42, O 19); eran 45 con I-2 (`ia_i2`, 242 comprobaciones), 44 con I-1 (`ia_i1`, 90 comprobaciones; sin el cambio eran 88 porque el caso 12 se corta antes, ver `docs/integridad_i1_informe.md` §2; `ia0c` pasa de 67 a 68); eran 43 con M-2D.4; las 39 de M-2C eran (las 14 de IA, `ia25e_test`, `ia26a_test`, `iam1a_test`, `iam1a_combat_test`, `iam1b_test`, `iam1b_combat_test`, `iam1b_arena_test`, `iam1c_test`, `iam1c_combat_test`, `iam1c_arena_test`, `iam2a_test`, `iam2a_combat_test`, `iam2a_arena_test`, `iam2b_test`, `iam2b_combat_test`, `iam2b_arena_test`, `iam2r_stagger_test`, `iam2r_fall_test`, `iam2r_arena_test`, `iam2r_continuations_test`, `iam2c1a_sim`, `iam2c1a_tools`, `iam2c1b_compare`, `iam2c2a_extract` e `iam2c_a2`), a las que M-2D añade `iam2d1_trace`, `iam2d2`, `iam2d3` e `iam2d4` (43 en total); se da por buena con «0 fallos» y «errores de script: 0» en todas. Recuentos: ia0c 68, ia0d 88, ia1a 159, ia1b 41, ia1c 71, ia25e 27, ia2a 63, ia2b 32, ia3a 54, ia3b 54, ia3c 51, ia4a 69, ia4b 33, ia4c 57, ia5a 61, iam1a 79, iam1a_combat 58, iam1b 55, iam1b_combat 75, iam1b_arena 72, iam1c 49, iam1c_combat 85, iam1c_arena 40, iam2a 60, iam2a_combat 107, iam2a_arena 33, iam2b 43, iam2b_combat 55, iam2b_arena 63, iam2r_stagger 23, iam2r_fall 107, iam2r_arena 39, iam2r_continuations 32, iam2c1a_sim 47, iam2c1a_tools 61, iam2c1b_compare 48, iam2c2a_extract 32, iam2c_a2 40, iam2d1_trace 40, iam2d2 42, iam2d3 22, iam2d4 65, ia26a 137 (141 hasta el Spike 30: la creación ya no usa el kit fijo de `player_new`). Tras añadir un `class_name` o un CSV, abrir el editor una vez antes de ejecutarlas.

## Alcance de lo pendiente

**IA-5c (cerrada con alcance reducido, 2026-12-03).** Ajuste con series de una variable sobre la cadena `chain_forest_lair` (N = 300, misma semilla). Cambios de datos: `broken` del bandido 5 y del soldado 40, y `companion.defend` con `duration` 2 (`AI_VERSION` 0.6.0). Victorias de la cadena 79,0 % (rango 75–90 %). Órdenes de Mira medidas: `attack_dangerous` es la mejor (los soldados hacen un 44 % menos de daño), `conserve` ahorra estamina sin perder victorias, `defensive` es aceptable con la defensa de 2 turnos y `protect` no protege (bonifica al último atacante del protagonista, que rota; subirla a 20 baja las victorias al 70 %). Fuera de rango y sin hacer: cambio de objetivo (≈ 49 % frente a ≤ 35 %), `kill_possible` del pesado (≈ 96 % frente a ≤ 50 %), primera huida (79 % frente a ≤ 60 %: la moral solo suma por aliados muertos que no caducan), huida de soldados (39,9 %) y de bandidos (62,8 %) algo por encima de su rango, `coward` sin asignar, golpe de poder, `lair_stealth` encadenado y `protect_ally`. Los pendientes marcados «IA-5» están más abajo y pasan a IA-6 (pospuesta).

**21c — Árbol visual (propuesto, fuera del hito).** Nodos y líneas de prerrequisitos con un selector «Lista/Árbol» en la cabecera, sobre el `SkillTreeViewModel` del 21 (ya entrega niveles, requisitos y estado). Decidir en la Fase 0 la disposición (por nivel/subcategoría) y qué hace el scroll/zoom.

**24 — Game Over (cerrado, 2026-11-11).** `TitleBackdrop` opaco con título en tono `DANGER`, mensaje de dos líneas y `UIButton` `LG` con foco inicial; `GameOverViewModel` intacto. Limpieza de cierre del hito (trazas, etiqueta de depuración, `.bak`/`.tmp`, comentarios) y arreglo del `TRANSITIONING` atascado del menú principal. Ver `docs/spike_24_game_over.md`.

## Pendientes sin spike asignado

**Movimiento táctico (tras M-1C)**
- Todos se mueven (M-2C A1) y el alcance se exige a los tres roles (M-2D.4). Sin línea de visión.
- **Registrados al cerrar M-2D, sin arreglar:**
  - Guerreros de `forest_ambush` con muchos turnos L (sin casilla de ataque alcanzable) y `no_path`.
  - Bandidos de `lair_alerted` que defienden o recuperan pudiendo atacar.
  - Lobos que usan `recover` con la estamina llena: sin candidatas gastan turno y cooldown (`+0.0 stamina`); con `recover` en cooldown pasan turno.
  - No hay mensaje cuando un enemigo o la compañera no puede atacar por alcance.
  - Comentario desfasado en `combat_system.gd` (≈ 105-106: dice que `enforced_for` está vacío en producción).
  - El registro de armadura con reducción repite la cifra previa.
  - `combat_extract_tables.gd` atado a `m2c1b_*`; los scripts de agregación de M-2D.1 no están en el repo.
  - El protagonista aturdido puede moverse.
  - Mira con arco tira al 10 %: su definición no da valor a `skill.weapon.projectile` y la materialización le pone el base (10) (`proyectil_p1_fase0_informe.md`). Por ahora se deja como está, también Piku; decisión de diseño abierta. Las partidas guardadas conservan su 10 (al cargar gana lo guardado). Las series de M-2D.4 no representan a Mira con arco: el simulador solo equipa armas al protagonista (`_equip_weapon` y `--weapon`) y Mira lleva la espada de la aventura (75 %, alcance 1); medirla con arco exigiría una opción del runner, tarea aparte sin autorizar.
  - La pantalla de grupo permite equipar el arco a Mira sin avisar de su 10 % (deducido en el informe de P-1; no comprobado en la interfaz).
  - El cooldown de la última acción del combate (enemiga o de Mira) se registra en segundos (`cooldown 0.0 s`), sin consecuencias observadas.
  - El coste de Huir se fija al intentarlo, aunque queden menos enemigos al resolverse.
  - La orden `defensive` puede pasar muchos turnos sin que Mira defienda (sorteo entre opciones cercanas).
  - Posiciones por ronda sin registrar (tarea aparte, solo en el simulador; sin autorizar).
  - `no_targets` ambiguo: falta saber si significa solo «no hay objetivos válidos» o también «hay objetivos pero no recursos» (observado en una partida de A2: Piku solo pudo usar Recuperar con enemigos en pie; causa sin verificar).
  - Barrido: la descripción dice «hasta 2 enemigos adyacentes», pero el código no comprueba adyacencia, solo el alcance del atacante (`max_targets: 2`).
- Regla del planificador a tener presente: un enemigo adyacente a un objetivo no se mueve, aunque haya otro rival.
- `iam2r_continuations` («wait_presentation vuelve al soltar la retención»), intermitencia conocida sin corregir: libera una retención con un temporizador de 0,1 s y exige al menos 80 ms de reloj real. Un fallo registrado (70 ms), en la batería completa de Windows de M-2C.2a; repetida sola, pasó. Causa probable sin verificar: el temporizador avanza por fotogramas y la medida usa el reloj real. Si aparece, se repite sola y se anota; otro fallo o un patrón distinto se investiga.
- Protagonista aturdido que usa Defender o Huir: resuelto en M-2R (gastan el aturdimiento; validado en partida con Defender).
- `skill.attack.throw_rock` tiene `target_type` `AREA` y alcance 3: con el alcance exigido, el objetivo seleccionado debe estar a alcance y los impactos se limitan al alcance del atacante (cubierto por `iam2c_a2_test`); visto en partida en M-2D.3.
- Emboscada: el protagonista pierde el Defender de la primera ronda por estar aturdido. Coherente con las reglas; es una cuestión de experiencia de juego, no un fallo.
- Aceptado hasta ahora: pasividad de `hold` y `none` con el alcance exigido y selección automática de un objetivo lejano.
- Sin datos sobre la orden `protect` de Mira con movimiento.
- En 1152×648 la barra de acciones solapa un poco la ficha del personaje (aceptado por Fernando). No hay botón «Mover»: con ratón se abre el modo desde la línea «Movimiento» de la ficha (M-2B).
- Cadena del banco a N = 300 sin ejecutar tras M-1B (N = 60 y los cinco escenarios idénticos).
- Un companion que se une a mitad de combate (atajo F3 con `companion_piku`) se colgaba en su turno: corregido el 2026-12-15 (`CombatProductionScene` escucha `companion_joined` y crea su `CompanionAI`); validado en partida hasta el fin del combate. Sin prueba automática del caso.
- Una entidad pendiente (tablero lleno) sigue en `turn_order` sin casilla; para el protagonista `request_move` devuelve `NO_CELL`, y falta definir qué hace el resto (ya se mueven).
- Sin ver en partida: huida de un enemigo con la casilla liberada, refuerzo real en pantalla (solo probado emitiendo la señal y, en el simulador, sin arena) y tablero lleno. Cadena del banco a N = 300 sin ejecutar tras M-1A (las series de N = 60 y la comparación de los cinco escenarios a n = 50 salieron idénticas).
- El atajo F3 (`DEBUG_JOIN_COMPANION_ID` en `combat_production_scene.gd`) y `companion_piku.tres` son de pruebas: retirarlos cuando dejen de usarse para validar M-2C.
- El comentario de `scenes/combat/combat_test.gd` (legado) conecta `Combat.combat_started`, que `CombatSystem` no declara; no afecta a M-1A.

**Armas y creación bárbara (tras el Spike 28)**
- Rebalanceo de la aventura para las profesiones, fuera del Spike 30 (solo Guerrero y Noble superan la cadena inicial; palancas: armadura inicial, enemigos, salidas sin combate, Finta; cifras en `docs/spike_30.md` §30d). Sin iconos para los 12 objetos nuevos. Las pantallas de elecciones son una primera versión: irán con ventanas narrativas. Sin probar en partida: Tab/flechas y el ratón en la pantalla completa. Siguiente paso propuesto (a decidir: porcentaje de victorias objetivo de un personaje medio y cuántas profesiones deben ser jugables): rebalancear Finta, suavizar emboscada y guarida avisada (datos de las escenas) y añadir una salida sin combate; no dar armadura 3 a todos. El 223/300 anterior era del héroe de pruebas (80 % en todas las armas) y no es comparable con personajes creados; `reference_hero` lo conserva en el banco.
- Unificar Esquivar (general) y Esquiva (combate); hoy la descripción de Esquivar avisa de que no actúa en combate. Cambios de armadura sin hacer.
- Gran hacha y jabalina no se consiguen en el juego ni tienen icono.
- La comparación de objetos no avisa de que un arma a dos manos quitará el escudo (solo «Manos: Dos»).
- Rebalancear Finta (con ella el jugador automático baja de 223 a 131 en la cadena) y revisar el 75 % de Estocada precisa. Ningún enemigo tiene armadura: ignorarla no hace nada aún. Sin probar: cargar una partida que tuviera «Ataque a distancia».
- `skill.attack.light` conserva un valor propio que el jugador no tira ni ve.
- Sin migración: las partidas anteriores cargan las armas al 10 %. Sin medir con los héroes nuevos: `wolves_3`, `lair_alerted` y `chain_forest_lair_nopot`; `combat_arena_test_scene` usa `player_new` y sale sin valores.
- Con Forzar cerraduras (35) y Curtir (15) en todos los aliados: el libro de curtido mejora en vez de enseñar, la venta de pieles tira Curtir sin libro y los cofres que la piden los intenta cualquiera.

**Motor**
- Continuaciones de turno (C-04 y C-05; M-2R, sin urgencia; detalle en `docs/movimiento_m2r_continuaciones_informe.md` §5 y `docs/integridad_i3_fase1_informe.md`): (1) un cierre de turno duplicado sube `current_turn_index` o `_companion_turn_index` dos veces antes de la espera y salta a un actor (la guarda evita el segundo avance del flujo, no el salto); (2) si muere durante la espera el actor que va a continuación, `_on_character_died` retrocede el índice de más y repite al que acababa de jugar (se asume muerte antes del `+= 1`); (3) las esperas de `decision_delay` de `EnemyAI` y `CompanionAI` comprueban `is_in_combat()` pero no la identidad del combate ni del turno. **Confirmados ejecutando** (I-3 Fase 1), **sin vía de producción conocida**, sin corregir.
- IA de combate (IA-0a): `DISARMED` del jugador sin probar (hoy consume el turno); `Combat.get_last_attacker()` solo comprobado vacío al terminar; `Skills.can_use` no comprueba `is_unlocked`; el jugador no tiene registrada `skill.attack.stunning_blow` aunque la tecla 3 apunta a ella (da `SKILL_NOT_FOUND`); el HUD (`combat_hud.gd`) emite `combat_action_requested` sin pasar por el controlador (solo cuenta la recuperación de `GameLoop`).
- IA de combate (IA-0b): `EventBus.skill_used` no tiene emisor en `SkillSystem` (emite una señal local del mismo nombre) y el HUD ya no depende de ella; queda por confirmar con la búsqueda 1 de la spec si lo emite otro sitio (si no, la señal está huérfana) y los oyentes de `cooldown_started`/`cooldown_finished`. Ya comprobado: el combate pasa por `Skills.request_use` (`combat_system.gd:_on_execute_combat_action`) y los buffs de sorpresa sobreviven a `combat_started`.
- IA de combate (IA-0c): la evasión y `DefenseModule` solo funcionan para `PLAYER_ID` (el `dodge` de Mira solo da `guaranteed_hit` y no es candidata; spike propio); `threat_thresholds`, la fracción de `costly`, `effect_value` y `self_risk_factor` de `ai_scales.json` son provisionales y `estimate_threat` usa `base_damage` como proxy del arma (IA-5); `test/ia0c_test.gd` deja desactivada la prueba de integración con `GameLoop` (`RUN_GAMELOOP_TEST = false`) y da 67 comprobaciones (la cifra de 64 era un error de la documentación, comprobado en el Spike 30); desde IA-0d comprueba el barrido como el de un atacante no aliado; el barrido de aliado contra `GameLoop` lo cubre `ia0d_test` (bloque F).
- IA de combate (IA-0d): costes y valores de `heavy_attack` y `companion.recover`, y el valor 60 del ataque pesado de Mira, son provisionales (IA-6; `companion.defend` pasó a `duration` 2 en 5c); la rama `AREA` pura no tiene prueba propia en `ia0d_test` (`throw_rock` es `AREA`; `sweep` es `MULTI_ENEMY`); `warrior_base` y `warrior_weak` tienen la misma vida (60) y solo difieren en la estamina.
- IA de combate (IA-1a): `Combat.get_combatant_ids()` duplica la lógica de bandos de `_get_opponents()` (unificarlas); valores de los perfiles y `threat_hint` provisionales (IA-5), `coward` sin asignar; `estimate_threat()` ignora el bando del observador; la línea de log `estado de IA` repite el id del perfil (cosmético).
- IA de combate (IA-1b): el primer combate de cada ejecución paga ~0,3 s de git (solo depuración; opcional precalentar `get_git_info()` desde el menú); sin `build_info.json` para exportaciones (git no disponible fuera del editor); `profile_id` y `used_fallback` del jugador van a `null` (sin IA del protagonista); `combat_rng_seed` es `null` (el RNG de combate es el global y `SkillRoller` no expone la semilla).
- IA de combate (IA-1c): en el log, el OK de un reintento recuperado tiene `event_seq` menor que el STALE que lo causó (la IA reacciona dentro de la misma emisión); se correlaciona por `decision_seq`/`request_id`; arreglo opcional: crear el registrador antes que las IA en `combat_production_scene.gd`; el test no cubre la integración con `GameLoop` (la cubren las partidas reales).
- IA de combate (IA-4a): tras ajustar `broken` en 5c los soldados huyen el 32–40 % y los bandidos el 63 % de la guarida, y la primera huida llega al 79–100 % del combate porque la moral solo suma por aliados muertos que no caducan (hace falta `leader_died` u otros sucesos) (IA-6); `is_leader` va por definición (un líder único necesita su propio `.tres`) y ninguno lo tiene.
- IA de combate (para IA-5): el guerrero sano nunca defiende y el bandido sano elige entre las cinco candidatas; `beast` (5) queda por debajo de `bandit` (10) en flexibilidad; jugador y Mira tienen la misma amenaza y el preferido se sortea cada turno; basta el mejor grado posible para `kill_possible` (+5) y el daño de Mira (19–26) satura la referencia 10, así que ligero y pesado puntúan igual en daño; la magnitud de las órdenes (+6) supera la flexibilidad de Mira (5); un `recover` parcial compite y recibe `survival_bonus`; el bloque F de `ia2a_test` fija flexibilidad 15. De IA-3a: la orden `defensive` (+6) apenas cambia decisiones; Mira se estanca en 22,5 de estamina y deja de poder usar el ataque pesado; con tres niveles de `hp_state` y `threat` las órdenes empatan a menudo.
- IA de combate (IA-5c, para IA-6): `protect` solo bonifica el último atacante del protagonista, que rota cada ronda, y empeora los resultados al subirla; la orden útil sería `protect_ally` (skills sobre aliados, reservada) o un rediseño. `recover` queda como relleno de `defensive` cuando `defend` está en cooldown. El daño recibido por combate está sesgado por la supervivencia (comparar por ronda). `skip_first_tick` se escribe en `apply_buff` y `_expire_turn_buffs` no lo lee, y los comentarios de `combat_system.gd` (líneas ≈ 63 y 1530) dicen que `expires_on: "turn"` expira al inicio del turno del jugador cuando el código lo expira al inicio del turno de la propia entidad. Con N ≈ 300 el banco solo distingue diferencias de unos 7 puntos de victorias.
- IA de combate (IA-3b): `kill_possible` ya usa solo información observable (corregido en IA-5a, `AI_VERSION` 0.5.1). El aviso de «sin efecto» (naranja, pequeño) se lee poco sobre el mapa; el selector solo cubre un companion.
- UI de combate (tras el Spike 25): la ventana nueva sustituyó a la de las notas anteriores (fichas casi fuera de pantalla con 8 enemigos a 1152×648, Tab sin cambiar de objetivo tras un botón, Defender y Huir solo por teclado); se validó a pantalla completa y a ~1152×648, pero el caso de 8 enemigos no se registró: volver a mirarlo si se prueba. Pendiente de lo que el rediseño dejó: la lista de objetivos no se actualiza al llegar un refuerzo hasta que muere o huye alguien o se pulsa una ficha; `ui/combat/damage_number.tscn` (con script incrustado) parece no usarse; `combat_arena_divider_line.gd` ya no se usa; tras atacar, las pociones pueden mostrar «Usada» hasta el turno siguiente; el resumen no muestra «Ninguna mejora» cuando no hay habilidades mejoradas (la sección simplemente no sale); los enemigos con el mismo nombre se distinguen por el sufijo (L1, G2…); el registro no avisa cuando un combatiente de IA pierde la guardia; las líneas de la huida del último enemigo y del golpe letal pueden no llegar a verse porque la arena se cierra.
- Combate/Loadout (revisar contra el código tras la 25a, que dio `.tres` sin coste a `defend`/`flee` y puso las teclas según el loadout): el combate solo lee el loadout del jugador (`PLAYER_ID`); sin skill COMBAT con tag `escape`; preselección de Defender/Esquiva/Huida; `SLOT_KEYBIND_LABEL` vive en `CombatHudViewModel` (moverlo a un sitio compartido); la tarjeta de Huida del Loadout dice «Acción de combate».
- Botín (Spike 25e): `Inventory.add_item` no valida capacidad, así que «No cabe» solo salta si falla el alta; no existe límite de mochila (peso o huecos); solo hay una tabla (`enemy_base_drops`: 10 de oro y poción de vida al 40 % por abatido); los refuerzos no sueltan botín (no están en las definiciones del encuentro); sin arena o con `presentation_time_scale` 0 (simulador y pruebas) no se entrega botín; `EventBus.combat_loot_bag_spawned` sigue declarada sin emisor ni oyentes. La lista de objetos de mundo (bolsas) como idea quedó descartada para el combate.
- Localización: sin entrada en CSV las claves `..._weak_desc` de las variantes débiles Telmori ni `character_enemy_base_name`.
- Avisos del Depurador anteriores a la IA: `Skill value -5 clamped to 0` (`skill_roller.gd:109`) en una tirada narrativa (intencionado: `telmori_day2_approach` resta 85 a Buscar, penalización de la aventura original de RQA); `REDUNDANT_AWAIT` en `ia0d_test.gd:54`; `INTEGER_DIVISION` en `skill_roller.gd:142` y `148`; `CONFUSABLE_LOCAL_DECLARATION` en `save_system.gd:497`; `UNUSED_PARAMETER` en `modifier_applicator.gd:123`. Los enemigos muertos siguen registrados en `Skills` hasta acabar el combate y el log anuncia sus cooldowns.
- Progresión de habilidades (observado en una partida de validación de IA-2a, sin investigar): el log dice `effective_value: 60 + 5 (attrs) = 65` y a continuación `threshold 68` (y 84 frente a 88; en IA-3a, 82 frente a 86).
- Progresión (IA-4c, vigente tras el Spike 25): el golpe que termina el combate no cuenta, porque `notify_skill_outcome` llega después de `combat_ended`. Corregirlo cambia reglas y puede mover la línea base.
- Narrativa (IA-4c): `combat_result_ready` solo lo consumen la telemetría, el spawner de botín y el ViewModel de la arena (para el resumen); las escenas aún no reaccionan a quién murió o huyó.
- Equilibrio de combate (IA-5b, cerrado con alcance reducido): armadura inicial 3 (1/1/1) y poción de 50 PV; la cadena gana el 82,3 % con una poción por personaje y el 27,3 % sin pociones. Sin hacer (5b-2): `combat_regen_per_round`, conversión de cooldown, `threat_thresholds` y fracción de `costly`. Los combates duran 11–13 rondas; el golpe pesado del grupo sale 2-3 veces por combate (límite de estamina); Mira casi nunca defiende ni se recupera. Con IA-0b además: valor de `combat_regen_per_round` (10 por defecto) y conversión de cooldown (`int()`); el umbral de huida del jugador es `20 + 10 × enemigos` de estamina (80 contra 6, 50 contra 3), así que huir de un grupo grande es muy difícil o imposible (comprobar la estamina máxima real al ajustar).
- Una skill aprendida con requisitos no cumplidos se puede asignar y sale atenuada en el HUD; la lista del Loadout no muestra disponibilidad.
- `fireball` (tags `magic`, `ranged`) no es asignable a ningún slot (ya sin coste de `focus`: la magia no está diseñada).
- Teclas F y G de consumibles sin acción en el InputMap (la etiqueta se muestra igualmente).
- `ItemCharacterIntegration` es código muerto (el autoload `Bridge` es `item_character_bridge.gd`).
- `PartyManager._register_in_systems()` conserva un acceso privado (`_entity_skills.get(...).keys()`): falta un listador público en `SkillSystem`. El informe de P-1 lo sitúa en `party_manager.gd:221` (lee `_entity_skills`).
- Estado de companion que no se guarda (27b-2, informativo): definition_idse escribe comocompanion_id(falla sijoin_party(id, def)usó otra definición); atributos base,character_name, loadoutyequipped_modifiers(TODO enCharacterState). Sin comprobar si hay UI que cambie el loadout o los atributos de Mira.
- `equip_item` ignora el slot de destino; motivos de `equip_failed`/`item_use_failed` en texto libre en inglés (hace falta código de motivo).
- Una poción se consume aunque no tenga efecto (puente de ítems).
- Los modificadores `attribute.<base>` no afectan a los derivados (`_resolve_linear_combination` lee `state.get_base_attribute()`); el menú del jugador muestra el bono declarado (Spike 22). Arreglarlo es un cambio de motor con spike propio.
- `ModifierApplicator` no emite `temporary_state_added/removed/expired` y nadie aplica estados temporales en producción (el menú del jugador sondea con un `Timer`).
- `Inventory.add_item` sobrescribe una pila no apilable ya existente y recorta al tope de pila devolviendo `true` (reproducido en el 19b; Party lo evita con pre-validación en el ViewModel; sin arreglar en el core).
- `PartyManager.MAX_PARTY_SIZE = 3` (la documentación decía 2): decidir. La interfaz no impone máximo; a 1152×648 con 2 compañeros el margen vertical es ≈2 px.
- `InventorySystem.load_save_state()` comprueba `item_added` pero desconecta y reconecta `item_use_success`.
- Cajetín de Party: sin línea «Categoría» a pantalla completa (las categorías se cargan en `InventoryViewModel`); con selección a 1152×648 la mochila del jugador muestra un scroll vertical mínimo.
- `Inventory.add_item` no valida capacidad y sobrescribe si `can_stack_with` falla; `buy_item` omite validación de espacio.
- Vender un objeto equipado sin resolver (`sell_item` solo comprueba `has_item`).
- `accepted_tags` sin aplicar en `ShopInstance.can_buy_from_player` (`TODO`); `INSUFFICIENT_STOCK` sin traducir en `ShopViewModel._error_message`.
- Un `NarrativeScene` con id inexistente abre un panel vacío sin salida desde cualquier origen (solo se protegió la ruta de victoria).
- Capacidad de mochila: cualquier mecanismo de ampliación (premium, monedas, magia) entra por `BagCapacity`.
- `amulet_strength` sin tag de slot.

**Habilidades generales (Spike 27b)**
- Decisiones abiertas del informe `docs/habilidades_27b_informe.md` (8 numeradas): tabla «Comparar» con las 27 habilidades NONE (resuelto en la 27c: Comparar las omite, pero ya no es accesible desde la pantalla), nombres «Esquivar» (general) y «Esquiva» (técnica de combate), `chest_01` sin salida tras `lock_broken` (se retiró `break_open` con `brute_force`; claves `INTERACTION_BREAK_OPEN_*` sin uso), `scenes/player/player.gd` y `player_ui.gd` con el dash inerte (solo la escena heredada `scenes/test/test.tscn`), banco de combate cuya réplica de creación del jugador no llama al materializador, y subcategoría NONE de las nuevas.
- Datos heredados sin uso que la prueba de integridad marca como informativos: `wolf_test.tres` (id `wolf_gray`, kit `bite`/`howl` inexistentes), `loot_bag_01.tres` (`required_skill = "skill.any"`) y `player_base.tres`.
- Prueba de extensibilidad (añadir una general solo con datos): `tools/prueba_extensibilidad_27d.ps1` (27d): una general nueva solo con `.tres` + clave de texto + línea en `skill_areas.json` aparece en su área; una sin área, en «Otras habilidades»; repo restaurado. Correcta (2026-12-11).; el materializador no contiene ids fijos.
- Mira y el protagonista de partidas antiguas reciben las generales al cargar (valores existentes intactos).

**Ventana de habilidades (Spikes 27c y 27d)**
- Informe `docs/habilidades_27d_informe.md`. La pantalla tiene rejilla + detalle completo + Entrenar; Comparar, filtros y la lista se retiraron (aplazados por la spec). Si se borraron las claves huérfanas con `tools/limpiar_claves_27d.ps1`, anotar aquí el resultado.
- **Profesiones:** diseñado en `docs/creacion_personaje_diseno_barbaro.md`; hechos los Spikes 28, 29 y 30. Queda de la nota original la regla de que una general con `base_success_rate = 0` exista al 0 % (la integridad hoy exige 1–100).
- Entrenar gratis solo existe en el editor desde el Spike 28; en una build exportada no hay botón (sin probar en build real).
- Prueba de extensibilidad en vivo: `tools/prueba_extensibilidad_27d.ps1` (no se debe pasar la prueba de integridad con sus datos temporales).: no hay botón Entrenar ni Comparar hasta la 27d; el modo `LIST` del `SkillTreeViewModel` queda latente (lo cubre `test_skill_grid_viewmodel`).
- Siglas repetidas (ES ×3, CA ×2, HI…) hasta que haya arte; el tooltip y la barra de detalle distinguen por nombre. Cuatro generales reutilizan habilidades de exploración (subcategoría `EXPLORATION`), sin tocar.
- «Armas y magia» es el bloque que más crecerá: decidir si más ancho o altura completa cuando «Otras» está vacío; con más habilidades cada bloque hace scroll vertical propio. A 1680×1050 las filas quedan con espacio vacío (decisión: dejarlo).
- `SKILL_DODGE_NAME` («Esquiva») y `SKILL_GENERAL_DODGE_NAME` («Esquivar») chocan en inglés («Dodge»).
(se vuelcan al cerrar la 27d con la API del informe).

**Character Creation (Spike 26)**
- Terminología en el resto de pantallas: unificar «Stamina»/«Estamina» y «Vida»/«Salud» (la creación usa Vida/Estamina en ES y Health/Stamina en EN, glosario D6; id interno `stamina`; «Resistencia» no se usa). Hay que buscar el término en todos los CSV antes de cambiarlo (`combat.csv`, `skills.csv`, `inventory.csv`, `player_menu.csv`, `party.csv`…).
- Iconos de atributo (hoy siglas) y de habilidades y objetos del resumen, con sus tooltips: necesitan campo de icono, claves de descripción y arte final.
- Los derivados se muestran «base, sin equipo» (D3); los modificadores de equipo no entran (ya estaba pendiente el de los modificadores `attribute.<base>`).
- `request_back_to_menu()` entra en `TRANSITIONING` sin comprobar que `GameLoop` acepta la transición (mismo patrón que corrigió el Spike 24 en el menú y en Game Over); `CHARACTER_CREATION → MENU` es válida, así que no se ha visto fallar.
- `character_creation_screen.tscn` conserva siete nodos con nombre único que el script no usa (`LeftBox`, `BottomPanel`, `InfoPanel`, `DerivedPanel`, `SummaryAttrPanel`, `SummaryIdentityPanel`, `SummaryKitPanel`): cosmético. `CCDie` usa `Color.TRANSPARENT` (constante del motor, no un literal de color). Una línea `print` de «Player creado» en el ViewModel es anterior al rediseño.
- Si hace falta admitir guion o apóstrofo en los nombres, basta cambiar `NAME_PATTERN` (letras latinas, un espacio entre palabras, máximo 20).

**Pantalla de inicio y opciones (Spike 23)**
- Audio: no existe ni audio ni buses `Music`/`SFX`. Diseñarlo, crear los buses, dar estilo a los sliders y poner `OptionsPanel.SHOW_VOLUME_SLIDERS = true` (hoy `false`). La persistencia de volúmenes ya está preparada en `GameSettings`.
- Menú de pausa / Opciones desde la partida: reutiliza `OptionsPanel`; exige orquestador y `GameLoop` (spike propio) y que cada pantalla retraduzca al cambiar de idioma.
- `fullscreen` se guarda aunque no se aplique (ventana incrustada del editor, que solo admite modo ventana): mejora opcional, guardar el modo realmente aplicado.
- Tiempo jugado del guardado: `playtime_seconds` suma también el tiempo de menú y no se reinicia en una partida nueva (core). Por eso «Cargar partida» no lo muestra.
- Limpieza de quickload: `consume_pending_quickload()` (`MainMenuViewModel`) y `_quickload()` (`ExplorationController`) siguen vivos, aunque F9 está desestimado.
- Versión en el pie (requiere `config/version` en `project.godot`); sustituir los «Por definir» de Créditos; asignar arte a `TitleBackdrop` (compartido con el Game Over) y comprobar la legibilidad con el velo.

**Contenido y datos**
- Marcador `telmori_village_departure` (salida final del pueblo): sale un aviso al cargar la exploración; decidir qué ocurre al salir.
- Retrato del posadero es un placeholder (muestra el del sheriff).
- Menú del jugador (Spike 22): los seis slots de equipo no se muestran (spike propio); Loadout sin atajo de teclado (exige una acción nueva en el InputMap); los atributos base mostrados no aplican `mul` ni `override`.
- Falta `RESOURCE_FOCUS_NAME` (el coste de `focus` en el Loadout cae a `id.capitalize()`); solo existen las claves de salud, estamina y oro. Ya ninguna skill cargada cuesta `focus`; se retoma con el sistema de magia.
- `ITEM_HEALTH_POTION_DESC`: espacio inicial en ES; revisar que EN y ES digan 50 (el `value` ya es 50). En combate la poción solo cura al protagonista (la UI la llama con `"player"`).
- `telmori_lair_loot_obsidian.json.json` pendiente de renombrar (carga igual).
- Claves `INVENTORY_BAG_HEADER`/`INVENTORY_STATS_HEADER` sin uso; `INVENTORY_STAT_FOCUS` oculta.
- `PARTY_*`: el mensaje «Equipado en Jugador» usa nombre genérico.
- Spike 21: la `duration` de un buff en combate son turnos del dueño (confirmado en IA-0c) y el árbol la muestra con «s»: cambiar `SKILL_TREE_EFFECT_DURATION`; «Evasión 100» sin unidad; `SKILL_ATTACK_LIGHT_DESC` («atack», espacios); subcategoría de la esquiva `EXPLORATION` (la documentación dice `MELEE`); `NONE`/`ENEMY` tratados al revés de la documentación; entrenamiento `PRACTICE` ilimitado y gratuito (decisión de diseño).
- `UIButton` `PRIMARY` deshabilitado es ilegible (las pantallas lo evitan pasando a `SECONDARY`); arreglarlo en el componente afecta a todas las pantallas.

**Auditoría de contrato del cierre del hito (fuera de las ocho pantallas)**
- Literales de color: `dialogue_panel.tscn:30` (`Color(0,0,0,1)`), `loading_screen.tscn:25`, y constantes y `modulate` en `world_object_interaction_panel` (vestigial).
- `interactive_scene_view.gd:78` crea `UIButton.new()` en vez de instanciar `ui_button.tscn`.
- `narrative_scene_panel.gd:118` llama a `Dialogue.start_dialogue()` desde la View (su docstring dice lo contrario).
- `combat_hud.gd` y `combat_arena_panel.gd` acceden a `Characters`, `Inventory` y `EventBus` directamente (UI de combate, fuera del hito; comprobar si el rediseño del Spike 25 lo mantiene).

**Limpieza (barrido final)**
- Candidatos a borrar: `exploration_tutorial`, `exploration_test`, `exploration_test_bak` (+ su `StateDebugLabel`), `exploration_telmori_village` (+ líneas comentadas de `SCENE_EXPLORATION`), `player.gd`/`player.tscn` (bloqueado por `test/test_shop_ui.gd`), `combat_test.tscn`/`combat_hud.tscn` si se deja de usar.
- Ficheros `*_bak`: los cinco de combate (`combat_system_bak.gd`, `defense_module_bak.gd`, `enemy_ai_backup.gd`, `player_combat_controller_bak.gd`, `entity_animation_controller_bak.gd`) se borraron en IA-0d; queda `economy_system_bak.gd` (fuera de alcance, comprobar y borrar). `scenes/combat/combat_test.gd` conecta `Combat.combat_action_executed`, que no existe.
- `ui/dialogue/dialogue_panel_test.gd` (fichero de prueba en carpeta de producción).
- `Interactable` vestigial; su camino físico nunca se validó y ya no se va a validar.
- `SceneOrchestrator.open_loadout()` y `close_skill_tree()` sin llamadores (comentarios ya actualizados; estudiar su eliminación).
- Acción `toggle_inventory` del InputMap sin uso.
- Duplicado `damage_number.tscn` (`ui\` y `ui\combat\`); doble `create_shop_snapshot` y `print` de depuración en la tienda.
- Fuga de la instancia de `SCENE_COMBAT` en `SceneOrchestrator` (mitigada localmente en `combat_production_scene.gd`).
- `docs/athelia_estructura_proyecto_actualizado.md`: nombre antiguo del documento de estructura (el vigente es `athelia_estructura_carpetas.md`).
- Fuera del hito, para el final: HUD de exploración, `main_theme.tres` sin aplicar (fuentes y tema sin decidir), comentario erróneo en `interactive_scene_view.gd:15`. (`UICombatToken` de tamaño fijo: comprobar si la ventana nueva lo sigue usando.)
- Decisión cerrada: F9/quickload en sesión activa queda no operativo; no se vuelve a tratar.

## Sin validar en partida (no es trabajo de código)

- **M-2C A2:** compañero con arma a distancia (Lanzar piedra se vio en partida en M-2D.3); la ausencia del aviso «todavía no limita» solo está cubierta por `iam2c_a2_test`.
- **IA-0b:** Mira sin estamina pasando el turno sigue sin ejercitarse en partida. Un enemigo ya no puede quedarse sin acción: `basic_attack` no cuesta estamina. El camino de pasar turno se ejercitó en IA-2b con un fallo forzado.
- **IA-0c:** `defend` y `recover` de Mira por el camino real (en las partidas de IA-3a fueron candidatas y no salieron elegidas); los de enemigos quedaron validados en IA-2b. La reserva de IA-1c (defensa o recuperar tras un fallo) solo se ejercitó con simulación en `ia1c_test`.
- **IA-3b:** combate sin companion (sin selector) y texto de «protagonista caído» en pantalla (ambos cubiertos por `ia3b_test`).
- **IA-3a:** rechazo de un cambio de orden fuera de la selección del jugador en partida (cubierto por `ia3a_test`); que con la telemetría desactivada no se cree ningún fichero (solo se comprobó el Output).
- Spike 16 (parte B): puntos 4-7 del plan de validación, tooltips `NO_BUDGET`/`NO_SLOTS`, tienda vacía, camino `LOAN_ITEM`.
- Spike 17/18: mochila con más de 20 ítems con redimensionado en caliente.
- Saludo del sheriff de 3 líneas con 6 opciones a 648 de alto (recorte previsto de ~4 px, no observado).
- Idioma inglés de lo tocado en el Spike 15.
- Spike 19b: Party con 2 compañeros y un ítem seleccionado a 1152×648 (margen vertical ≈2 px); un tercer compañero.
- Spike 14 y 24: derrota en un combate lanzado desde narrativa (mismo código que producción) y con 0 o 2 compañeros (solo se probó con `companion_mira`); rescate y muerte permanente de un companion (sin camino jugable).
- Spike 10: camino de fallo del libro (`item_use_failed`) y guardado/carga con Curtido aprendido.
- Spike 21: detalle de Ataque Pesado, refresco ante una mejora externa con la pantalla abierta, contexto PlayerMenu → SkillTree, 1680×1050 de la versión final, lista larga (>15 habilidades).
- Spike 20: el contexto `open_loadout()` (sin llamadores) y los errores de asignación (`LOADOUT_ERROR_*`), que la interfaz no puede provocar porque la lista ya filtra; asignación con un compañero en la party (el Loadout es solo del jugador).
- Spike 22: scroll de la lista de buffs con más de seis, captura en inglés a 1680×1050 y buffs con modificadores reales sobre atributos (los de depuración llevan lista vacía).
- Spike 24: Game Over con arte real de fondo (hoy plano) y captura en inglés a 1680×1050.
- **IA-1b:** `profile_fallback` con `wolf_test` (no hay combate real que lo dispare; solo se cubre `log_error` en `ia1b_test`), y `combat_end.reinforcements` con refuerzos.
- **IA-1a:** refuerzos con estado de IA (se registran con `_register_ai_state()`, no ejercitado en partida); combate con `wolf_test` (sin aviso de perfil en el Depurador).
- **IA-1c:** refuerzos con decisión de IA (la decisión del refuerzo y su `action_result` en el log) y un combate que termine con el golpe de una IA justo en el cierre (el orden `character_died` → `combat_ended` → `completed` está resuelto con `finish.call_deferred`, validado en combates normales).
- **IA-2b:** un perfil `coward` decidiendo en partida.
- **IA-4a:** umbrales reales de moral, perfil `coward`, `leader_died`, `BROKEN` con `can_flee = false`, moral de un refuerzo y golpe grande causado por un tick.
- **IA-4b:** línea «empieza a flaquear» en pantalla (no se llegó a mirar); retícula al huir el objetivo actual; combate siguiente o refuerzo sin huecos; líneas de recuperar (aliento y salud, solo cubiertas por `ia4b_test`).
- **IA-5a/5b:** `lair_stealth` encadenado, caso de una sola poción y golpe de poder del jugador automático (las series de órdenes de Mira y la poción en turno se hicieron en 5c); método público en `SceneOrchestrator` para quitar el acoplamiento del runner; partidas guardadas con piezas equipadas bajan a armadura 3.
- **IA-4c:** muerte por tick y protagonista caído por tick (ningún contenido aplica `bleeding`; solo `ia4c_test`), refuerzos en el resultado y huida con Mira incapacitada.
- **Spike 25:** resumen con muchas líneas de mejoras de habilidad o de botín (scroll del panel); botín con una tabla distinta de `enemy_base_drops`; un objeto que `Inventory.add_item` rechace (estado «No cabe», solo cubierto por `ia25e_test`); segundo combate seguido tras recoger botín.
