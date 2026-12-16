# Athelia — M-1C: alcance de armas y habilidades (Fase 0, segunda revisión)

Fecha: 2026-12-16. Solo lectura, sobre el repositorio en el commit `d05fb38` («Spike M-1B», 16-dic), que incluye M-1A y M-1B. **Hecho** = comprobado en el código citado. **Propuesta** = pendiente de decisión. No es una especificación y no modifica ningún dato.

Alcance acordado: M-1C = alcance de armas y habilidades. El movimiento de enemigos y compañeros es M-2 y M-1C no lo implica.

**Decisión (2026-12-16): opción C.** M-1C calcula, prueba y muestra el alcance, pero no lo exige en el juego real (`enforced_for` vacío en `data/combat/range_rules.json`); la exigencia llega con M-2. Las secciones 2, 5 y 7 de este documento describen la opción A (exigir al protagonista) y quedan como contexto histórico; la especificación vigente es `docs/movimiento_m1c_spec.md` y el prompt, `docs/movimiento_m1c_prompt.md`.

## 1. Hallazgos comprobados

### 1.1 Qué existe hoy
| # | Hecho | Dónde |
|---|---|---|
| A1 | `SkillDefinition.range_type` (`MELEE/SHORT/MEDIUM/LONG`, por defecto `MELEE`) se declara, se copia y se vuelca en un diccionario. **Ningún otro fichero del repositorio lo lee** (búsqueda en todo el árbol). | `skill_definition.gd:50, 201`; `skill_system.gd:590` |
| A2 | Solo 6 `.tres` lo declaran: `aimed_shot`, `rapid_shot`, `crippling_shot` y `fireball` = `LONG`; `throw_rock` = `SHORT`; `precise_thrust` = `MELEE`. El resto (incluidos `attack_light`, `attack_sweep` y `enemy_basic_attack`) toma el valor por defecto: **no se distingue «MELEE explícito» de «sin declarar»**. | `data/skills/combat/**` |
| A3 | `ItemDefinition` no tiene alcance: solo `weapon_skill_id`, `weapon_damage`, `damage_attribute`, `two_handed`, `tags`. | `item_definition.gd:69-92` |
| A4 | La habilidad de arma no determina el alcance. Las 11 armas leídas: `iron_sword`, `steel_sword`, `harpoon`, `hammer`, `hand_axe`, `hatchet`, `knife`, `quarterstaff` y `enchanted_spear` comparten `skill.weapon.one_handed`; `great_axe` es `two_handed`; `shortbow` es `skill.weapon.projectile` (`ranged_damage`, a dos manos); `javelin` usa `skill.general.throw` (`ranged_damage`). La lanza solo se distingue por un tag. **Ninguna arma de las leídas tiene alcance.** | `data/items/weapons/weapon/*.tres`, `steel_sword.tres` |
| A5 | `attack_light` toma la habilidad del arma equipada (`unarmed_weapon_skill_id`): su alcance debe salir del arma. | `attack_light.tres`; `combat_system.gd` ~759-774 |
| A6 | `throw_rock` y `fireball` no usan arma: su alcance es de la habilidad. `fireball` no es asignable a ningún slot y la magia no está diseñada. | `combat_system.gd` ~856-873; `estado_actual.md` |
| A7 | La cultura bárbara reparte armas por profesión: `iron_sword`, `great_axe`, `shortbow` como armas base; `harpoon`, `quarterstaff`, `hammer`, `hand_axe` y `knife` como armas de profesión. | `data/cultures/barbarian.json` |
| A8 | `CombatBoardState.distance` (Chebyshev, estática) ya resuelve la distancia; coincide con diagonal = 1. | `combat_board_state.gd` |

### 1.2 Dónde se valida una acción
| # | Hecho | Dónde |
|---|---|---|
| B1 | **Un único punto de ejecución**: `_on_execute_combat_action`. Orden: aturdido → desarmado → sin objetivo → `INVALID_TARGET` → `WRONG_WEAPON`, todo antes de cobrar coste. `OUT_OF_RANGE` encaja tras `WRONG_WEAPON`. | `combat_system.gd:197-277` |
| B2 | `get_candidates()` genera habilidad × todos los oponentes legales y **no mira distancia**; es la fuente de la IA y del snapshot. | `combat_system.gd:1693-1731` |
| B3 | **La resolución de varios objetivos es un único sitio**: `_get_hit_targets`, que usan tanto el camino real como las estimaciones de la IA. `AREA` golpea a todo el pool (`_get_hit_pool`: los enemigos activos, o los oponentes legales si el atacante es enemigo); `MULTI_ENEMY` coloca primero al objetivo elegido y completa con el resto del pool **en el orden de la lista, no por distancia**, hasta `max_targets` (por defecto 2, leído del primer efecto de daño). | `combat_system.gd:665-700, 982-1022` |
| B4 | Ninguna habilidad cargada es `AREA`; `sweep` es `MULTI_ENEMY`. El jugador no «necesita» objetivo con estas habilidades, pero el controlador envía igualmente `current_target` y `Combat` rechaza una acción sin objetivo salvo `SELF`. | `player_combat_controller.gd:221-239`; `combat_system.gd` |
| B5 | Un fallo del jugador devuelve la selección sin gastar turno. Un fallo de un actor de IA lo gestiona `AIActionRequester`: los motivos «obsoletos» son `ON_COOLDOWN`, `INSUFFICIENT_RESOURCES`, `INVALID_TARGET`, `NO_TARGET`, `DISARMED` (reintento); **cualquier otro motivo, incluido `WRONG_WEAPON`, va directo a la reserva o `skipped`**. | `game_loop_system.gd:822-845`; `ai_action_requester.gd:22-23, 141-161` |
| B6 | La telemetría clasifica un motivo como `ERROR` solo si es `SKILL_NOT_FOUND`, `NO_DEFINITION` o `INTERNAL`; el resto lo registra como `STALE` con el código. Un `OUT_OF_RANGE` nuevo se registraría como `STALE` sin tocar nada. | `combat_telemetry_recorder.gd:24, 104-114` |

### 1.3 Interfaz
| # | Hecho | Dónde |
|---|---|---|
| C1 | El controlador ya hace **una comprobación previa silenciosa** por arma (`get_weapon_block_reason`): si falla, hace `print` y vuelve sin emitir ningún fallo. No hay mensaje al jugador. | `player_combat_controller.gd:211-213` |
| C2 | El HUD ya muestra por qué está apagado un botón: `reason_key` (`COMBAT_REASON_EMPTY`, `_NO_UNITS`, `_WEAPON`, `_COOLDOWN`…) con argumentos; la disponibilidad es **por habilidad, no por objetivo**. Hay sitio natural para un `COMBAT_REASON_RANGE` («ningún enemigo a su alcance»). | `combat_hub_viewmodel.gd:57-75, 259-322` |
| C3 | La lista de objetivos son todos los enemigos activos no huidos; Tab recorre todos. | `player_combat_controller.gd:162-191` |
| C4 | M-1B dejó una capa de casillas con resaltado, cursor y teclado reutilizable para mostrar el alcance. | informe M-1B |

### 1.4 Pruebas y banco
| # | Hecho | Dónde |
|---|---|---|
| D1 | `SimPlayer` llama a `controller.request_skill`; si la acción no se acepta reintenta hasta `max_retries_per_turn` (3), después usa la reserva (`skill.combat.defend`) y, pasados `max_retries + 3` intentos, emite `stuck`. Su `attack_order` son técnicas y ataques cuerpo a cuerpo. | `sim_player.gd:97-139`; `sim_player_policy.json` |
| D2 | **Una comprobación en el controlador (como la de arma) no emite fallo**, así que el jugador automático no ve el rechazo y acaba en `stuck`. Una comprobación solo en el núcleo emite `combat_action_failed` y sí reintenta. | C1, D1 |
| D3 | El simulador inicia el combate por `GameLoop.start_combat`, que coloca en el tablero: los combates del banco tienen casillas y el protagonista parte a 7-9 casillas de los enemigos. | `combat_sim_runner.gd:239`; M-1B H12 |
| D4 | Pruebas que atacan con el jugador: `ia0c`, `ia0d`, `ia1c`, `ia4b`, `test_spike28_armas`, `test_spike29_tecnicas`, `iam1b_combat_test`, `iam1b_arena_test`. Las que llaman a `Combat._on_execute_combat_action` sin turnos ni `start_combat` (`test_spike28_armas`, `test_spike29_tecnicas` ~l. 435, `ia0c`) no tienen casillas. Las que usan `start_combat` y atacan (`test_spike29_tecnicas` ~l. 581-605, `iam1b_combat_test`, `iam1b_arena_test`) **probablemente fallarían con alcance exigido a 7 casillas**. | `test/` |

### 1.5 No comprobado
- Contenido exacto de las pruebas D4 con `start_combat` (solo he medido cuántas veces atacan).
- Qué consumidores de la interfaz de combate muestran el motivo de un fallo del núcleo (el controlador solo hace `print`).
- Cómo se representa visualmente un objetivo «inalcanzable» en la ficha (no hay precedente).

## 2. Decisiones cerradas (de ChatGPT, pendientes solo de tu aceptación del punto 1)
1. Alcance exigido solo al protagonista en M-1C; enemigos y compañeros conservan el comportamiento actual hasta M-2. **Asimetría temporal y consciente.**
2. El alcance mecánico es un **número entero de casillas**, no una categoría.
3. Tres casos: ataque con arma (hereda el del arma), habilidad que sustituye el del arma, habilidad sin arma (declara el suyo).
4. Se distingue «sin alcance declarado» (hereda) de «cuerpo a cuerpo explícito».
5. Campo opcional de alcance propio en `SkillDefinition`; campo numérico de alcance en `ItemDefinition`.
6. Una habilidad solo afecta a los objetivos dentro de su alcance.
7. Sin línea de visión, sin cobertura, las fichas intermedias no bloquean.
8. Tab sigue recorriendo todos los enemigos; los que están fuera de alcance se muestran diferenciados; el núcleo rechaza el ataque con `OUT_OF_RANGE` y la interfaz lo explica. Sin porcentajes ni predicciones.
9. Protagonista sin casilla: ataque rechazado (`NO_ATTACKER_CELL`).
10. Jabalina: alcance propio del objeto. Piedra: alcance propio de la habilidad.
11. `SimPlayer` gana una política de aproximación como decisión explícita, con resultados de referencia nuevos.

## 3. Arquitectura propuesta

### Datos
- `ItemDefinition.weapon_range: int` (casillas), con su lectura en el registro. Sin él no se distingue lanza de espada (A4).
- `SkillDefinition.range_cells: int` opcional; valor «sin declarar» distinto de 1 (por ejemplo, 0 o −1). `range_type` queda obsoleto: nadie lo lee (A1). Retirarlo o dejarlo es una decisión de limpieza.
- Dato de activación: a qué actores se exige el alcance (hoy solo el protagonista); M-2 lo amplía cambiando datos.

### Núcleo (`Combat`)
- `get_attack_range(actor, skill_id) -> int`: alcance propio de la habilidad; si no lo declara y usa arma, el del arma equipada; si no hay ninguno, error de datos.
- `is_range_enforced(actor) -> bool`, `is_in_range(actor, skill_id, target) -> bool`, `get_targets_in_range(actor, skill_id) -> Array`.
- Validación en `_on_execute_combat_action`, tras `WRONG_WEAPON` y antes de cobrar: `NO_ATTACKER_CELL` y `OUT_OF_RANGE`. **La regla solo se aplica dentro de un combate de `GameLoop`**; las pruebas que llaman a `Combat` sin combate no cambian.
- **Un único filtro para varios objetivos:** `_get_hit_pool(attacker)` devuelve el pool filtrado por alcance cuando el atacante está sometido a él. Como lo usan el camino real y las estimaciones de la IA, no hace falta una segunda lógica (decisión 6). Con `MULTI_ENEMY` y el objetivo elegido fuera de alcance, el ataque se rechaza igual que uno `SINGLE` (D3 de la sección 6).
- `get_candidates` filtra por alcance solo para actores sometidos a él: para IA y compañeros no cambia nada y el snapshot sigue igual.
- Los fallos nuevos se registran como `STALE` en telemetría sin tocar nada (B6). Si alguna vez los recibe una IA (M-2), irían a la reserva en vez de reintentar (B5): añadirlos a `STALE_REASONS` será parte de M-2.

### Interfaz
- Resaltar en el tablero las casillas del alcance de la habilidad seleccionada (capa de M-1B); diferenciar en la ficha a los enemigos fuera de alcance.
- Botón apagado con `COMBAT_REASON_RANGE` cuando ningún enemigo está a su alcance (C2).
- **Aviso al intentar atacar fuera de alcance:** hoy el controlador solo hace `print` (C1) y no hay precedente de mensaje. Hace falta decidir dónde se muestra (línea del registro de combate o mensaje junto al objetivo).
- Si el control se resuelve solo en el controlador, `SimPlayer` queda en `stuck` (D2): el control definitivo debe estar en el núcleo y el controlador solo evitar la petición cuando proceda.

### Banco
- Política de aproximación en `SimPlayer`: antes del ataque, mover hacia el enemigo elegido hasta tener alcance. Lleva el movimiento al simulador y revoca la restricción de M-1B.
- Los resultados de referencia cambian por diseño. Se miden antes y después con la política nueva y se anotan como se hizo en el 28d y el 29; las cifras antiguas son historia, no criterio de igualdad.

## 4. Valores iniciales propuestos (no se introducen en los datos)

Casillas. Los tres primeros son los de ChatGPT; los de jabalina, piedra y bola de fuego son propuesta mía.

| Arma o habilidad | Alcance propuesto | Motivo |
|---|---|---|
| Una mano, dos manos | 1 | decidido |
| Lanza (`enchanted_spear`) | 2 | decidido |
| Arco corto | 8 | decidido por ChatGPT: alcanza al enemigo más lejano (9) tras avanzar 1 casilla |
| Jabalina | 4 | un arma arrojadiza tiene que quedar entre la lanza y el arco; 4 permite atacar en el primer turno al enemigo más cercano con 3-4 puntos de movimiento |
| Piedra (`throw_rock`) | 3 | peor que la jabalina por ser improvisada |
| Bola de fuego | sin definir | no es asignable a ningún slot y la magia no está diseñada; propongo no fijarlo ahora (si hiciera falta, 6) |

**Primer turno en el que se puede atacar** (movimiento antes del ataque en el mismo turno; enemigo más cercano a 7 casillas y más lejano a 9; sin obstáculos; turno = ⌈(distancia − alcance) / puntos⌉, mínimo 1):

| Alcance | Enemigo a 7: 2 / 3 / 4 puntos | Enemigo a 9: 2 / 3 / 4 puntos |
|---|---|---|
| 1 | 3 / 2 / 2 | 4 / 3 / 2 |
| 2 | 3 / 2 / 2 | 4 / 3 / 2 |
| 3 | 2 / 2 / 1 | 3 / 2 / 2 |
| 4 | 2 / 1 / 1 | 3 / 2 / 2 |
| 6 | 1 / 1 / 1 | 2 / 1 / 1 |
| 8 | 1 / 1 / 1 | 1 / 1 / 1 |

Lectura: con 3 puntos de movimiento, un personaje cuerpo a cuerpo ataca por primera vez en el **turno 2** frente al enemigo más cercano y en el **3** frente al más lejano; mientras tanto los enemigos pueden atacarle desde el primer turno (asimetría temporal, decisión 1). La lanza (2) apenas mejora a una mano (1) con la distancia inicial actual; su ventaja real llegará con M-2, cuando los enemigos se muevan.

## 5. Riesgos y dependencias

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Asimetría: el protagonista recibe ataques durante 1-2 turnos sin responder; Mira ataca desde lejos | Aceptada como temporal; probarla en partida real antes de dar M-1C por cerrada |
| R2 | Pruebas con `start_combat` que atacan (D4) | Colocar al enemigo en alcance en la prueba o añadir una prueba específica; no relajar la regla |
| R3 | `SimPlayer` en `stuck` si el control está solo en el controlador (D2) | Control definitivo en el núcleo |
| R4 | Sin canal de aviso al jugador (C1) | Decidir dónde se muestra el motivo |
| R5 | `range_type` queda sin uso | Retirarlo o dejarlo marcado como obsoleto, con su documentación |
| R6 | La política de aproximación del simulador cambia las series y mezcla efectos | Medir primero con la política nueva sin exigir alcance (línea base propia) y después con alcance |
| R7 | `MULTI_ENEMY` elige los objetivos extra por el orden de la lista, no por distancia (B3); con filtro solo se rechaza lo inalcanzable | Anotar; la prioridad por cercanía sería un cambio de reglas aparte |
| R8 | `AIActionRequester` manda los motivos nuevos a reserva sin reintento (B5) | No afecta en M-1C (la IA no está sometida); añadirlos a `STALE_REASONS` en M-2 |

## 6. Criterios de aceptación (borrador)
- `Combat.get_attack_range` devuelve, por arma y habilidad, el valor de los datos; falla de forma visible si una habilidad sin alcance propio se usa sin arma.
- Dentro de un combate, el protagonista a distancia mayor que su alcance recibe `OUT_OF_RANGE` sin cobrar coste ni cooldown; a distancia exacta y a una casilla menos, se acepta; diagonal cuenta 1.
- Fuera de combate o sin tablero, el comportamiento actual no cambia.
- Protagonista sin casilla dentro de un combate con tablero: `NO_ATTACKER_CELL`.
- `sweep`: solo golpea enemigos dentro de su alcance, respeta `max_targets`; con el objetivo elegido fuera de alcance se rechaza.
- `get_candidates` de enemigos y compañeros idéntico al actual; `scenario_hash` y snapshot sin cambios.
- La interfaz muestra el alcance, los enemigos fuera de alcance y el motivo; Tab sigue recorriendo todos.
- Banco: línea base nueva documentada; las series sin exigir alcance con la política de aproximación vs. las series con alcance exigido.
- Las 21 pruebas actuales siguen en verde (con los ajustes de R2) y las nuevas pasan.

## 7. Decisiones que necesitan tu respuesta
1. **¿Aceptas que durante M-1C los enemigos sigan atacando al protagonista desde cualquier distancia mientras él se aproxima?** (la pregunta de ChatGPT; condiciona todo lo demás).
2. Valores de jabalina (4), piedra (3) y bola de fuego (sin definir); el resto ya está decidido.
3. **Varios objetivos:** con `sweep` y el objetivo elegido fuera de alcance, ¿se rechaza (propuesta) o se golpea solo a los que estén dentro?
4. **Retirada de `range_type`** (nadie lo usa) o conservarlo.
5. **Dónde se muestra el aviso de `OUT_OF_RANGE`** (línea del registro de combate o mensaje junto al objetivo).
6. **Objetivo sin casilla** (un enemigo pendiente por tablero lleno): ¿inalcanzable?
7. **Banco:** aceptar que el simulador aprenda a moverse y que las cifras de referencia se midan de nuevo.
