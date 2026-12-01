# Athelia — IA-4c: contrato de resultados del combate (especificación)

**Fecha:** 2026-12-01 · **Base:** `docs/ia_combate_ia4_spec.md` (§1, §2, §10), `docs/ia_combate_spec_v1_7_1.md` (§10, §11.3, §12, §15), informes `ia4a` e `ia4b`
**Estado:** cerrada y validada (2026-12-01); informe en `docs/ia_combate_ia4c_informe.md`. Decisiones de §4 confirmadas (todas las recomendaciones). Sin maqueta: no cambia nada visible. §2 describe el código **anterior** a 4c.
**Añadido al implementar:** el arreglo del salto de turno corrige también `_companion_turn_index` (el companion caído sale de `get_active_members()`), y se elimina el código muerto de §2.1.

## 1. Alcance

Dentro: `CombatantStatus`, `_evaluate_outcome()` con prioridad `escaped > victory > defeat`, rescate a 1 PV antes de construir el resultado, `combat_result_ready(result)` justo antes de `combat_ended`, `combat_end` de telemetría con el resultado completo y estados «muerto» y «huido». `combat_ended(String)` se mantiene.

Fuera: lo que decide la IA, magnitudes (IA-5), diseño visual del combate (incluido el desbordamiento a 1152×648). `AI_VERSION` sigue en 0.5.0.

## 2. Fase 0: el código real

### 2.1 Dónde se decide el fin

| Punto | Qué hace |
|---|---|
| `GameLoop._check_combat_conditions()` | Sin enemigos en `turn_order` → victoria (con rescate); protagonista a 0 PV sin companion en pie → `end_combat("defeat")` |
| Quién la llama | `_start_player_turn` (solo si el protagonista está caído), `_end_player_turn`, `end_player_turn_from_special_action`, `_on_player_action_completed`, `_on_combat_action_completed` (companion y enemigo), `_on_companion_action_completed` y **`_on_character_died`** (a mitad de la acción) |
| `Combat._on_player_turn_started()` | Huida del protagonista: llama a `GameLoop.end_combat("escaped")` directamente, sin pasar por la comprobación |
| `GameLoop._resolve_last_stand_victory()` | Único sitio del rescate: 1 PV, borra `flag.player_downed`, emite `player_rescued_by_companions` (sin oyentes) y llama a `end_combat("victory")` |
| `combat_test.gd` | Tecla de depuración: `end_combat("victory")` con enemigos vivos |
| `_check_victory_condition()`, `_all_enemies_dead()` | Código muerto |

### 2.2 Orden de `end_combat()`

1. Cambia `GameState` (`game_state_changed`; el modo combate de `Skills` se apaga aquí).
2. Vacía `participants`, `turn_order`, ronda y encuentro. Los muertos y huidos ya se habían retirado antes.
3. Emite `combat_ended(result)`.
4. Vacía `_pending_victory_scene_id`.

### 2.3 Oyentes de `combat_ended`, en orden de conexión

El orden de los autoloads sale de `project.godot`; el de los nodos, de dónde se instancian.

| # | Oyente | Qué hace |
|---|---|---|
| 1 | `Skills` | Sale del modo combate y reinicia cooldowns |
| 2 | `Combat` | **Borra buffs, `_fled`**, último atacante, defensa y huida pendiente |
| 3 | `SceneOrchestrator` | Libera arena y `CombatScene`; **dentro de la misma emisión** entra en exploración o abre la escena de victoria; en derrota, Game Over |
| 4 | `SkillProgression` | Tiradas de mejora (no en derrota) |
| 5 | `CombatLootSpawner` | Botín pendiente solo con victoria |
| 6 | `Party` | Revive con 1 PV a los companions incapacitados (victoria y huida); limpia la lista |
| 7 | `PlayerCombatController` | Desactiva la entrada y suelta el objetivo |
| 8 | `CombatProductionScene` | Cierra la telemetría (diferido), libera la IA y da de baja a los enemigos (diferido) |
| 9-10 | `CombatOrderViewModel`, `CombatArenaViewModel` | Limpian selector, fichas y registro |

`exploration_test.gd`, `exploration_telmori_village.gd` y `combat_test.gd` también escuchan, pero no están en el camino de producción (`SCENE_EXPLORATION` es el mapa interactivo).

### 2.4 Cuando la última acción termina el combate (golpe letal)

`character_damaged` → `character_died` → `Combat` (`enemy_defeated`) → `GameLoop` → `end_combat()` → todos los oyentes de §2.3 → resto de oyentes de `character_died` → vuelta a `Combat`: buffs, `notify_skill_outcome`, `combat_action_completed`, `combat_action_executed`, `player_action_completed`.

Es decir, **`combat_ended` sale antes que el cierre de la acción que lo provocó**. Si el último enemigo huye, en cambio, `enemy_fled` → `combat_action_completed` → `GameLoop._retire_fled()` → `end_combat()`.

### 2.5 Telemetría de hoy

`combat_end`: `outcome`, `rounds`, `ai_rng_state`, `reinforcements` y `statuses` (`id`, `hp_state`, `conditions`). La construye `CombatProductionScene._on_combat_ended()` y se escribe en diferido.

### 2.6 Lo que no coincide con la documentación

1. **«Se evalúa una sola vez tras cada acción cerrada» (v1.7.1 §10): falso.** También se evalúa dentro de `character_died`, a mitad de la acción, y la huida del protagonista no pasa por la evaluación.
2. **`combat_end.statuses` nunca lleva `fled` ni buffs en `conditions`.** `Combat` (oyente 2) los borra antes de que la escena (oyente 8) los lea. Los muertos salen `badly_hurt` con `incapacitated`.
3. **«Seis oyentes» de `combat_ended`:** son 6 autoloads y 4 nodos de escena.
4. **`estado_actual.md`, umbral de huida «60 contra 6, 40 contra 3»:** el código es `20 + 10 × enemigos` → 80 contra 6 y 50 contra 3. Con ≈46 de estamina (cifra de la documentación, no comprobada) solo se puede huir con 2 enemigos activos o menos.
5. **`athelia_referencia_sistemas.md`, «Victoria: todos los enemigos muertos»:** muertos o huidos.

### 2.7 Observado leyendo el código (sin reproducir)

- **Salto de turno por tick (el de 4a): el código lo confirma.** El tick se aplica en `enemy_turn_started`; `_on_character_died` borra al muerto de `turn_order` sin corregir `current_turn_index` (`_retire_fled` sí lo corrige); la IA del muerto pasa turno, `completed` suma 1 y se salta al siguiente. El mismo patrón vale para `_companion_turn_index` (con un solo companion no se nota).
- **Protagonista que muere por su propio tick en *last stand*:** `_start_player_turn` sigue hasta `PLAYER_ACTION_SELECT`, y una huida pendiente se resolvería estando caído (contra §10).
- **Ninguno de los dos se alcanza con el contenido actual:** `bleeding` solo lo aplica `skill.attack.bleeding_strike`, que `player_new` no tiene, y ningún enemigo lo usa.
- **El golpe letal no cuenta para progresión:** `notify_skill_outcome` llega después de `combat_ended` y sale por `not _combat_active`.

## 3. Diseño propuesto

### 3.1 `core/combat/combat_result.gd` (nuevo, `class_name CombatResult`, estático y puro)

```gdscript
enum CombatantStatus { ALIVE, INCAPACITATED, DEAD, FLED, SURRENDERED }  # SURRENDERED reservado

static func evaluate_outcome(escaped: bool, active_enemies: int, player_down: bool,
		companion_standing: bool) -> String   # "escaped" | "victory" | "defeat" | ""
static func status_of(side: String, hp: float, fled: bool, incapacitated: bool) -> CombatantStatus
static func build(outcome: String, rounds: int, player_rescued: bool, combatants: Array) -> Dictionary
static func status_name(status: int) -> String
```

Resultado: `{outcome, rounds, player_rescued, combatants: [{id, side, status}]}`, congelado con `make_read_only()`.

| Combatiente | Estado |
|---|---|
| Enemigo retirado | `FLED` |
| Enemigo a 0 PV | `DEAD` |
| Protagonista o companion a 0 PV (o `Party.is_incapacitated`) | `INCAPACITATED` |
| Resto | `ALIVE` |

### 3.2 `GameLoop`

- Roster propio `[{id, side}]`: protagonista, `Party.get_party_members()`, enemigos en el orden de `start_combat()` y refuerzos al llegar. Hace falta porque muertos y huidos salen de `participants`. Un refuerzo que no llegó a entrar no figura.
- `_evaluate_outcome()`: reúne los datos y delega en `CombatResult.evaluate_outcome()`.
- `_check_combat_conditions()`: fuera de combate devuelve `true` sin efectos; anuncia la caída del protagonista si toca; evalúa; con victoria aplica el rescate; llama a `end_combat()`.
- `register_player_escape()` (nuevo, público): lo llama `Combat` en lugar de `end_combat("escaped")` (decisión 5).
- `end_combat()`: construye el resultado al entrar (ronda y estados todavía intactos), hace lo de hoy y emite `combat_result_ready(result)` inmediatamente antes de `combat_ended(result)`.

Orden de cierre: condiciones → rescate a 1 PV → resultado → `combat_result_ready` → `combat_ended`.

El resultado es la foto **antes** de los oyentes: Mira caída figura `INCAPACITATED` aunque `Party` la reviva a 1 PV justo después. Es lo que pide §10. Al emitirse la señal, `GameState` ya es el final y las listas están vacías: el resultado es autosuficiente.

### 3.3 Telemetría

`CombatProductionScene` escucha `combat_result_ready` y construye ahí el payload de `combat_end`, cuando `Combat` aún conserva `_fled` y los buffs y el contexto de IA vive. `_on_combat_ended` solo programa el cierre diferido.

```json
{"event":"combat_end","outcome":"victory","rounds":7,"player_rescued":false,
 "statuses":[{"id":"telmori_1","side":"enemy","status":"DEAD","hp_state":"badly_hurt","conditions":["incapacitated"]},
             {"id":"telmori_5","side":"enemy","status":"FLED","hp_state":"hurt","conditions":["fled"]}]}
```

En un cierre `aborted` no hay resultado: `status`, `side` y `player_rescued` van a `null`.

### 3.4 Ficheros

| Fichero | Entrega |
|---|---|
| `core/combat/combat_result.gd` | nuevo (primero) |
| `core/event_bus.gd` | 1 parche (señal) |
| `core/game_loop_system.gd` | completo (más de 5 cambios) |
| `core/combat/combat_system.gd` | 1 parche (huida) |
| `core/ai/combat_telemetry_header.gd` | parches |
| `scenes/combat/combat_production_scene.gd` | parches |
| `test/ia4c_test.gd` / `.tscn` | nuevos |

**Pruebas anteriores:** no espero ajustes. `build_end_payload` solo añade un parámetro opcional, ninguna prueba la llama, y `AI_VERSION` no cambia. Se comprobará pasando todas.

## 4. Decisiones (confirmadas)

| # | Pregunta | Opciones | Recomendación |
|---|---|---|---|
| 1 | La línea de huida del último enemigo no se ve | **A)** Al rediseño. **B)** En 4c: retrasar el cierre de la arena | **A.** No es solo la huida: la línea del golpe letal tampoco se ve. Hace falta una pausa o un resumen de fin de combate, que es diseño visual |
| 2 | Salto de turno si un enemigo muere por tick | **A)** Prueba y arreglo en 4c (enemigos y companions). **B)** Aparte | **A.** Primero la prueba que lo reproduce; arreglo de pocas líneas en el mismo fichero; es orden de turnos, no decisión de IA |
| 3 | Protagonista caído por su tick: actúa y puede huir | **A)** Arreglar en 4c. **B)** Solo impedir la huida. **C)** Anotar como pendiente | **A.** §10 dice que caído no puede huir; unas líneas. Hoy no se alcanza |
| 4 | Cuándo se evalúa el final | **A)** Se mantienen los puntos actuales, todos a través de `_evaluate_outcome()`, y se corrige §10. **B)** Aplazar al cierre de la acción | **A.** Con el contenido actual ninguna acción produce dos desenlaces, y los estados ya son finales al dispararse. B cambia un orden de señales validado y aun así no deja `combat_ended` detrás de todos los `completed` de la IA |
| 5 | Cómo entra la huida en la evaluación | **A)** `register_player_escape()` y misma evaluación. **B)** `Combat` sigue llamando a `end_combat("escaped")` | **A:** la prioridad queda en un solo sitio y se puede probar |
| 6 | Dónde viven el enum y las reglas puras | **A)** `CombatResult` nuevo. **B)** Dentro de `GameLoop` | **A:** se prueba sin combate y la narrativa no depende de `GameLoop` para el enum |
| 7 | Valores de `side` | **A)** `"player"` / `"enemy"` (§10). **B)** `"ally"` / `"enemy"` (`CombatTags`) | **A:** es el contrato escrito. La cabecera del log seguirá usando `ally`; se documenta |
| 8 | Forma de `combat_end` | **A)** Ampliar `statuses` (`side`, `status` como texto) y añadir `player_rescued`. **B)** Añadir además `combatants` | **A:** sin datos duplicados. Cambio aditivo: `SCHEMA_VERSION` sigue en 1 |
| 9 | Consulta posterior del resultado | **A)** Solo la señal. **B)** Además `GameLoop.get_last_combat_result()` | **A:** hoy no hay consumidor; el getter se añade cuando la narrativa lo necesite |
| 10 | Golpe letal sin progresión | **A)** Aparte, como pendiente. **B)** Arreglar en 4c (adelantar `notify_skill_outcome`) | **A:** es progresión, no contrato de resultados |

## 5. Validación

### 5.1 `test/ia4c_test` (0 fallos)

- **A. Desenlace:** tabla completa; `escaped` gana a `victory`; sin enemigos y protagonista caído → `victory` (también el último huye y Mira cae); `defeat` sin companion en pie; *last stand* → `""`.
- **B. Estados:** `DEAD`, `FLED`, `INCAPACITATED`, `ALIVE`; `SURRENDERED` nunca se asigna.
- **C. Resultado:** cada combatiente una sola vez, muertos, huidos y refuerzos incluidos; coherente con `outcome`; solo lectura.
- **D. Cierre en `GameLoop`:** rescate → protagonista con 1 PV y `ALIVE`, `player_rescued`; `combat_result_ready` inmediatamente antes de `combat_ended`, una sola vez; escape registrado.
- **E. Telemetría** (`log_dir` temporal): `status` `DEAD` y `FLED`, `fled` en `conditions`, `player_rescued`, cierre `aborted`.
- **F. Turnos:** un enemigo y un companion que mueren por tick no saltan al siguiente; protagonista caído por tick no actúa ni huye (según decisiones 2 y 3).
- **G. Contratos:** firma de `combat_ended` intacta, `AI_VERSION == "0.5.0"`, sin `TEMPORAL IA-4`.

Para D la prueba desconecta temporalmente `SceneOrchestrator` de `combat_ended` y `game_state_changed`, para que no instancie escenas.

Después, todas las pruebas de IA anteriores (recuentos de `ia4b`: 64, 88, 159, 41, 71, 63, 32, 54, 54, 51, 69 y 33).

### 5.2 Partidas

Todos los combates de producción se lanzan desde narrativa (emboscada y guarida); la ruta de exploración solo existe en el mapa de prueba. Los parches de ayuda llevan `TEMPORAL IA-4` y se entregan con la implementación.

| Partida | Ayuda temporal | Output | `combat_end` |
|---|---|---|---|
| Victoria (emboscada) | ninguna | `Combat ended: victory`; abre la escena de rastreo | `victory`, enemigos `DEAD` |
| Victoria con rescate | protagonista a 1 PV | `last stand begins`, `Player rescued` | `player_rescued: true`, `player` `ALIVE` |
| Derrota con *last stand* | protagonista a 1 PV y Mira a pocos | `last stand begins`, derrota, Game Over | `defeat`, ambos `INCAPACITATED`, enemigos `ALIVE` |
| Huida del protagonista (R) | umbral de huida a 0 | `Escape succeeded`, vuelta al mapa | `escaped`, evento `flee` con causa `player` |
| Huida de todos los enemigos (guarida, matando antes a los lobos) | umbrales de moral de 4a (90 / 95 / 70) | `huye del combate`, victoria | guerreros `FLED`, lobos `DEAD` |

Tras la huida del protagonista, comprobar que el punto del mapa sigue disponible para repetir el combate (por los flags debería, no está probado).

En todas: `event_seq` sin huecos, `combat_end` como última línea (después del `action_result` del golpe final) y Depurador → Errores sin avisos nuevos. Al cerrar, `Select-String 'TEMPORAL IA-4'` vacío.

## 6. Al cerrar

Informe `docs/ia_combate_ia4c_informe.md`, historial, referencia, estado actual (cierra IA-4; corregir la cifra de huida), estructura de carpetas, lecciones nuevas y v1.7.1 §10 y §11.3. `ai_changelog.md` no cambia (misma versión).
