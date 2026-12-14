# Spike 29 — Técnicas de combate nuevas

> Estado: **cerrado** (2026-12-14). 29a, 29b y 29c validadas en partida; documentación actualizada.
> Encargo: `docs/spike_29_prompt.md`.

## Línea base (commit `feb683d`, antes de cambios)

- Pruebas en verde salvo los fallos ya conocidos: `ProgressionTestScene` (T17b/T18), `test_ItemSystem`, `test_item_integration` (Test 6).
- Banco (N=300), victorias / rondas medias: `chain_forest_lair` 223 / 23,8 · `chain_forest_lair_nopot` 42 / 18,3 · `forest_ambush` 296 / 11,3 · `lair_alerted` 296 / 11,9 · `lair_stealth` 300 / 13,9 · `wolves_3` 300 / 5,5 · `weak_warriors_3` 300 / 6,2.

## Cifras aprobadas

Recarga en rondas: 2 = una de cada dos; 3 = una de cada tres.

| Técnica | % | Daño | Estamina | Recarga | Efecto |
|---|---|---|---|---|---|
| Finta | el suyo | ×0,36 | 10 | 2 | `vulnerable` 50, duración 2 |
| Estocada precisa | ×0,75 | ×1,8 | 15 | 2 | ignora 3 de armadura |
| Tiro certero | el suyo | ×1,8 | 20 | 2 | — |
| Tiro rápido | ×0,75 cada uno | ×1,2 cada uno | 20 | 2 | dos tiradas |
| Tiro incapacitante | el suyo | ×0,96 | 15 | 3 | `weakened` 50, duración 3 (dos ataques enemigos) |

## 29a

### Cambios
- Técnicas nuevas, solo datos: `attack_feint.tres`, `attack_aimed_shot.tres`, `attack_crippling_shot.tres`, con textos es/en e icono propio.
- Fuera `skill.attack.ranged`: definición, `player_base`, `combat_icons.json`, textos e icono.
- `CombatSystem.get_weapon_block_reason`: sin arma empuñada ninguna técnica vale (incluidas Golpe sangrante y Ataque temerario). Ataque ligero y Lanzar piedra no cambian.
- Héroe de pruebas (`player_new`): conoce las tres técnicas y recibe un arco corto en la mochila. Para lo segundo, las aventuras admiten `starting_items` (objetos sin equipar) en `AdventureStarter`.

### Probado
- `test/test_spike29_tecnicas.tscn`: 55 OK. Incluye combate real por `GameLoop` para Finta (el Ataque ligero siguiente hace +50 %, el de después no) y Tiro incapacitante (dos ataques enemigos debilitados), y el rechazo de Golpe sangrante sin arma sin cobrar estamina.
- Actualizadas por el cambio: `test_spike28_armas` (146), `test_skill_grid_viewmodel` (62), `test_character_creation_viewmodel` / `ia26a_test` (140).
- Resto de la batería igual que la línea base.
- Banco N=300: idéntico a la línea base en los siete escenarios (el jugador automático aún no usa las técnicas nuevas).

### Sin probar
- Cargar una partida guardada que tuviera «Ataque a distancia».

### Notas
- El `vulnerable` de Finta afecta a cualquier atacante: Mira lo aprovecha en la misma ronda, además de la siguiente.
- El resumen de creación de personaje muestra las tres habilidades añadidas al héroe de pruebas. Desaparecerá con el Spike 30.

### Validación
Partida real con espada y con arco: `vulnerable` +50 % en el ataque siguiente, `weakened` expira tras dos ataques enemigos. La reducción de daño de `weakened` no llegó a verse (esos ataques fallaron o fueron Defender; lo cubre la prueba). `test_spike29_tecnicas`: 55 OK en su equipo.

## 29b

### Cambios
- `attack_precise_thrust.tres` con textos, icono y alta en el héroe de pruebas.
- Porcentaje por datos: `SkillDefinition.roll_value_modifier` (0,75) y `get_roll_value()`, única fuente para la tirada, la estimación de la IA y la ventana de habilidades. `precision_up` se suma después.
- Armadura por datos: `"ignore_armor"` en el efecto `DAMAGE` (3), aplicado en `_mitigate_damage` (golpe real y estimación).
- La ventana de habilidades muestra «Probabilidades (tira al N %)» cuando difiere del valor.
- `duplicate_definition()` no copiaba `weapon_skill_id` ni `requires_weapon`; corregido.

### Comprobación previa
El HUD no muestra porcentajes: no había nada que cambiar en él.

### Probado
- `test_spike29_tecnicas`: 77 OK. Contra un enemigo de pruebas con armadura 3 no se resta nada (el Ataque ligero sí resta 3); en combate real tira contra 53 con la habilidad a 70.
- Resto de la batería igual; banco N=300 idéntico a la línea base.
- Captura de la ventana de habilidades: el texto cabe.

### Notas
- Ningún enemigo tiene armadura: en el juego actual ignorarla no tiene efecto, y Estocada solo cambia porcentaje y daño.

### Validación
Partida real: Estocada tira contra el 75 % (con la habilidad entrenada a 72, contra 54), bloqueada con el arco, sin errores en el depurador. Se mantiene el 75 %; rebalanceo más adelante si resulta penoso. A petición de Fernando, la descripción dice ahora el porcentaje (una prueba comprueba que coincide con los datos).

## 29c

### Cambios
- `attack_rapid_shot.tres` con textos, icono y alta en el héroe de pruebas.
- Disparos por datos: `"hits": 2` en el efecto `DAMAGE`. `CombatSystem` tira una vez por disparo (`_resolve_shot`) y junta un solo resultado (`_merge_shots`): un `combat_action_completed`, un `action_result`, coste y recarga una vez.
- Cada disparo aplica daño (armadura incluida) y avisa a la progresión de la técnica y, si acierta, del arma.
- Estimación de la IA: acierto = acertar alguno; daño esperado y máximo, la suma de los dos.
- Registro de combate: una línea por disparo.

### Decisiones tomadas al implementar
- Si el primer disparo mata, el segundo no se tira (ni da progresión).
- `guaranteed_hit` (de Esquivar) y `precision_up` valen para los dos disparos de la acción.
- Una pifia en un disparo no anula el otro.

### Probado
- `test_spike29_tecnicas`: 112 OK (dos tiradas y daño sumado en combate real con un solo turno, primer disparo que mata, mezcla acierto/fallo, pifia, armadura por disparo, registro). Seis pasadas seguidas sin fallos.
- Resto de la batería igual que la línea base.

### Validación
Partida real con arco: una línea por disparo contra el 53 %, daño sumado, acierto y fallo mezclados en ambos órdenes, el acierto garantizado de Esquivar aplicado a los dos, un solo turno y recarga de 2 rondas. El daño reducido por `weakened` (Tiro incapacitante) se vio en esa partida. Fernando la da por buena.

### Notas
- Un Tiro rápido con dos aciertos consume de una vez los dos avances de progresión por combate, de la técnica y del arma.

### Sin probar en partida
- Que el primer disparo mate (cubierto por la prueba).

## Pendiente tras el cierre
- Rebalancear Finta (ver banco) y, si resulta penosa, el 75 % de Estocada precisa.
- Ningún enemigo tiene armadura: ignorarla no tiene efecto todavía.
- Cargar una partida que tuviera «Ataque a distancia».
- El banco no ejercita Golpe sangrante ni Ataque temerario.

## Banco (N=300, victorias)

El jugador automático es `player_new` con espada: de las técnicas de 1 mano conoce Finta y Estocada (Golpe sangrante y Ataque temerario no están en su kit, así que el banco no las ejercita). «Ataque pesado» es de dos manos: con espada no puede usarlo.

| Escenario | Código 29c, política anterior | Política con técnicas |
|---|---|---|
| `chain_forest_lair` | 223 (= base) | **131** |
| `chain_forest_lair_nopot` | 42 (= base) | 9 |
| `forest_ambush` | 296 | 283 |
| `lair_alerted` | 296 | 267 |
| `lair_stealth` | 300 | 287 |
| `wolves_3` / `weak_warriors_3` | 300 / 300 | 300 / 300 |

Por separado, en `chain_forest_lair`: solo Estocada 228 (equivale a no usarla), **solo Finta 163**.

- El código no cambia el resultado; la diferencia es por usar las técnicas.
- El jugador automático las usa siempre que puede, sin elegir cuándo: es el peor caso para Finta. Gasta un turno en ×0,36 a cambio de +50 % en el siguiente ataque y en el de Mira, y si falla no deja nada.
- **Pendiente de rebalanceo:** Finta.
- `sim_player_policy.json` queda con las técnicas de 1 mano primero. Referencia nueva: `chain_forest_lair` 131/300. Para comparar solo cambios de código, usar `["skill.attack.heavy", "skill.attack.light"]` (223/300).
