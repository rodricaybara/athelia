# Athelia — M-2: movimiento de enemigos y compañeros y activación del alcance (especificación)

Fecha: 2026-12-16. Parte de `docs/movimiento_m2_fase0.md` (v3, aprobada). **M-2A está especificada en detalle; M-2B y M-2C se concretan aquí en lo ya decidido y se detallarán al cerrar M-2A.** Base: commit `f6dfbdb` (M-1C). Esta especificación no implementa nada.

## 1. Alcance y criterio central

- **M-2A (esta especificación en detalle):** núcleo del movimiento de IA, **sin activar**.
- **M-2B:** interfaz y simulador.
- **M-2C:** activación progresiva y equilibrio.
- **Fuera de M-2:** huida y moral rota con movimiento (D11), órdenes de Mira que condicionen el movimiento (D3), línea de visión, zonas de control, cualquier cambio en `CombatAI`, `CombatSnapshot`, `CombatOrders` y `scenario_hash`.
- **Criterio de M-2A:** con los interruptores vacíos, **el juego y el banco se comportan exactamente igual que tras M-1C**; con ellos activados dentro de las pruebas, el movimiento funciona de verdad. No basta con que el banco no cambie: las pruebas demuestran que el movimiento funciona cuando se activa, que espera a la presentación y que no altera el RNG ni la secuencia de decisiones cuando está apagado.

## 2. Decisiones cerradas (Fase 0 v3)

1. Turno de IA = mover (acción libre, con presupuesto) + una acción, como el jugador.
2. Planificador independiente del evaluador: puro, determinista, **sin RNG**; no llama a `TargetPicker` ni a `CombatAI`.
3. Objetivo del movimiento en v1: oponente vivo más cercano, desempate determinista. Las órdenes de Mira **no** lo condicionan (limitación provisional; el planificador recibe el objetivo como parámetro).
4. Sin objetivo a alcance tras mover: evaluador → **reserva existente** → `skipped` solo si no hay reserva. **No se toca esa lógica.**
5. Dos interruptores independientes en datos: `enforced_for` (alcance, existe) y `ai_movement_for` (movimiento de IA, nuevo).
6. `CombatMovementTiming` **no** se mueve al núcleo. La sincronización usa retenciones de presentación.
7. `config_hash` incorpora una sección `rules` con las **reglas mecánicas efectivas**; no se ignora en ninguna comparación.
8. Si no hay camino al oponente más cercano, el actor no se mueve ni busca otro objetivo (v1).

### Decisiones mías que Fernando puede vetar
- **Fichero nuevo `data/combat/movement_rules.json`** (no `range_rules.json`): contiene `ai_movement_for` y el tope de presentación. Separa «alcance» de «movimiento» y evita mezclar reglas mecánicas con un valor de presentación.
- **`NOT_ENABLED` y `NOT_YOUR_TURN`** como motivos nuevos de `request_move` (el actual `NOT_PLAYER` se sustituye por ellos para quien no es el protagonista).
- **Roles del interruptor de movimiento:** solo `"companion"` y `"enemy"` (el protagonista se mueve por entrada del jugador).
- **Sin movimiento si el actor no puede actuar** (huido, caído o fuera de combate); sí se mueve si está desarmado.
- **Cierre de las retenciones al acabar o empezar un combate** (red de seguridad contra retenciones huérfanas).

## 3. Datos

### 3.1 `data/combat/movement_rules.json` (nuevo)
```json
{ "schema_version": 1, "ai_movement_for": [], "presentation_hold_max_seconds": 3.0 }
```
- `ai_movement_for`: roles a los que se permite moverse por IA (`"companion"`, `"enemy"`). **Vacío en producción.**
- `presentation_hold_max_seconds`: tope de espera de `wait_presentation` (>0), en segundos de reloj antes de escalar por `presentation_time_scale`. **No** entra en `config_hash` (es presentación).

### 3.2 Lector `CombatMovementRules`
`core/combat/combat_movement_rules.gd`, puro, mismo patrón que `CombatRangeRules` (`PATH`, `SCHEMA_VERSION`, `ROLES`, `load_file`, `parse`; `parse` devuelve `{ok, data|error}`; valida roles, tipos, duplicados y tope > 0). Un fichero inválido hace fallar la prueba de datos, no el juego (el juego usa los valores por defecto: lista vacía y 3.0 con un `push_error`).

### 3.3 Prueba de integridad
Se amplía `test_range_integrity` o se crea `test_movement_rules`: el fichero existe y es válido; los roles son conocidos; ningún rol repetido; tope positivo.

## 4. M-2A — Núcleo

### 4.1 `Combat`: movimiento de cualquiera
- **`request_move(entity_id, cell)`** deja de ser solo del protagonista. Orden de validación (el actual se conserva para el jugador): para quien no es el protagonista, `NOT_ENABLED` si su rol no está en `ai_movement_for`; `NOT_YOUR_TURN` si no es el actor en turno; `WRONG_PHASE` con la fase del actor (jugador: `PLAYER_ACTION_SELECT`; compañero: `COMPANION_ACTION_RESOLVE`; enemigo: `ENEMY_ACTION_RESOLVE`); después `NO_CELL`, `OUT_OF_BOARD`, `OCCUPIED`, `UNREACHABLE`, `NO_BUDGET` como hoy. Si es válido, mueve, descuenta y **después** emite `combatant_moved`, **igual que ahora** (la emisión síncrona al final es contrato: ver 4.5).
- **Presupuesto por actor.** `_movement_left` ya es un diccionario por entidad. Se asigna con `get_movement_points(actor)` al empezar el turno del actor: el jugador, como hoy; los compañeros y enemigos en `_on_companion_turn_started` y `_on_enemy_turn_started`, **solo si su rol está en `ai_movement_for`**. Se borra la entrada del actor al terminar su turno, y todo al acabar el combate. `_on_turn_phase_changed` deja de borrar presupuestos ajenos al jugador a mitad de un turno de IA.
- **Actor en turno de IA.** `Combat` guarda qué compañero o enemigo está actuando (variable interna, sin API que permita falsearla) para `NOT_YOUR_TURN`.
- **`is_ai_movement_enabled(entity_id) -> bool`**: el rol del actor está en `ai_movement_for`. Variable pública de prueba `ai_movement_roles` (como `range_enforced_roles`).
- Con `ai_movement_for` vacío, el camino del jugador y todo lo demás **no cambia**; ningún actor de IA recibe presupuesto.

### 4.2 `Combat.get_offensive_ranges(actor_id) -> Array[Dictionary]`
Solo lectura, sin efectos secundarios, sin referencias a estructuras internas (devuelve copias). Cada entrada: `{ "skill_id": String, "range": int }`, ordenada por `skill_id`. Incluye **las acciones ofensivas utilizables por el actor ahora**: habilidades con etiqueta de ataque y objetivo distinto de `SELF` que **puede ejecutar en este momento** (arma equipada y bloqueo por arma, desarme, cooldown, recursos), sin anticipar recuperaciones. `range` sale de `get_attack_range`. Lista vacía si el actor no puede actuar o no tiene ninguna.
Debe **reutilizar** la comprobación de «utilizable» de `get_candidates`/`_on_execute_combat_action` (extraerla a una función común) para no duplicar lógica. Esa extracción no puede cambiar el comportamiento de `get_candidates`: lo prueba la comparación de sus resultados antes y después.

### 4.3 `CombatMovementPlanner` (`core/combat/combat_movement_planner.gd`)
`class_name`, `RefCounted`, solo métodos estáticos. **Sin acceso a autoloads**: recibe datos.

```
static func plan(board: CombatBoardState, actor_id: String, budget: int,
		opponent_ids: Array, ranges: Array, target_override: String = "") -> Dictionary
```
Devuelve `{ "moves": bool, "destination": Vector2i, "target_id": String, "cost": int, "reason": String }` con `reason` ∈ `in_range`, `approach`, `no_ranges`, `no_target`, `no_budget`, `no_path`.

Algoritmo (v1):
1. Sin `ranges` → `no_ranges` (no se mueve). Sin oponentes con casilla → `no_target`.
2. `rmax = max(ranges)`. Si algún oponente está a distancia ≤ `rmax` (`CombatBoardState.distance`), → `in_range` (no se mueve; **no se acerca a otro**).
3. `budget <= 0` → `no_budget`.
4. Objetivo: `target_override` si es válido; si no, el oponente de menor distancia, **desempate por `entity_id`** (comparación de cadenas).
5. Casillas candidatas: `board.reachable(actor_id, budget)` (excluye la propia). Entre las que dejan al objetivo a distancia ≤ `rmax`: la de **menor coste**; empate: menor distancia al objetivo; empate: orden por fila y luego columna. Si ninguna llega: la de menor distancia al objetivo (mismo desempate), solo si **mejora** la distancia actual; si no → `no_path`.
6. Si no hay camino al objetivo más cercano **no** se busca otro objetivo (v1; documentado y probado).
7. No consume RNG, no lee ni escribe estado global, no emite eventos.

### 4.4 Integración en `AIDecisionRunner`
- `decide_and_act()` pasa a ser asíncrono (`await`); `EnemyAI` y `CompanionAI` lo esperan (`await _runner.decide_and_act()`; ya están en corrutinas).
- Al inicio, **antes de `next_decision_seq()`** y de cualquier consulta de decisión: si `Combat.is_ai_movement_enabled(actor_id)` y el actor puede actuar y está en pie, hace el paso de movimiento: `get_offensive_ranges` → oponentes vivos con casilla → `CombatMovementPlanner.plan` → si mueve, `Combat.request_move(actor, destino)` → `await GameLoop.wait_presentation()` → comprueba que el combate sigue activo y el actor sigue en pie. Después continúa con el flujo actual (snapshot nuevo, decisión, petición de acción).
- Con el interruptor apagado, el runner **no llama a nada nuevo**: ni `get_offensive_ranges`, ni el planificador, ni `wait_presentation`. La numeración de decisiones y los eventos de decisión son idénticos.
- El movimiento **no** emite `ai_decision_made` ni consume `decision_seq`.
- Los oponentes se obtienen por la API pública de `Combat` (`_get_opponents` ya existe: usar o exponer su equivalente de lectura); orden estable por id.

### 4.5 Retenciones de presentación (`GameLoop`)
- `hold_presentation(key: String)`: añade `key` al conjunto (idempotente).
- `release_presentation(key: String)`: la quita; **idempotente y segura** si no existe o se llama dos veces. Emite una señal interna cuando el conjunto queda vacío.
- `wait_presentation() -> void` (corrutina): si el conjunto está vacío, **vuelve de inmediato**. Si no, espera a que quede vacío o a que pase el tope `presentation_delay(presentation_hold_max_seconds)`, lo que ocurra primero; al agotarse el tope, `push_warning` con las claves pendientes y las libera (el combate continúa). Con `presentation_time_scale = 0` el tope es 0: vuelve de inmediato.
- Las retenciones se vacían al empezar y al acabar un combate.

**Contrato de sincronía (verificado sobre `f6dfbdb`):** `Combat.request_move` emite `combatant_moved` al final; el ViewModel se conecta con `connect` normal (no diferido) y su manejador y el de la vista (`changed("moved")` → `animate_move`) se ejecutan en esa misma emisión. Por tanto la retención existe cuando `request_move` devuelve el control al runner. **Una prueba lo comprueba** (4.7) y **nadie puede cambiar esa conexión a diferida ni mover la emisión antes del cambio de estado.**

### 4.6 Presentación: ViewModel y vista
- **`CombatArenaViewModel._on_combatant_moved`:** si `last_move.duration > 0`, toma la retención `"move:<entity_id>"` **antes** de `changed.emit("moved")`. Guarda sus claves para liberarlas en `_exit_tree`.
- **`CombatBoardView`:** nueva señal `move_presented(entity_id)`, emitida en **todos** los finales de una animación: fin del tween (`_on_animation_finished`), cancelación (`_finish_animation` por fin de combate o limpieza), `_finish_all_animations`, `clear()`, y cuando `animate_move` **sale sin animar** (sin ficha, sin camino o duración 0).
- **Sustitución:** cuando `animate_move` reemplaza una animación en curso de la **misma** ficha, el corte de la anterior **no** emite `move_presented` (la clave de retención es la misma: el movimiento nuevo hereda la retención y se libera con el final del nuevo). Si se emitiera, liberaría la retención nueva antes de empezar.
- **Panel:** conecta `move_presented` con un método del ViewModel (`notify_move_presented(entity_id)`) que libera la retención. La vista no habla con `GameLoop`.
- Ocultar o destruir el panel libera sus retenciones (`_exit_tree` del ViewModel y red de seguridad del tope).
- El bloqueo temporal del jugador de M-1B no cambia.

### 4.7 `config_hash` y telemetría
- **`CombatTelemetryHeader.build_config`** añade `"rules"`: reglas **mecánicas efectivas, normalizadas y ordenadas**, no el contenido bruto de ficheros:
  - `range`: `enforced_for` ordenada y `unarmed_range`.
  - `movement`: `ai_movement_for` ordenada, y las constantes efectivas que fijan el presupuesto (coeficiente de DES y redondeo) si son accesibles por API pública.
  - `weapon_ranges`: `{item_id: weapon_range}` de los ítems con `weapon_skill_id`, ordenado — **solo si `scenario_hash` no cubre ya** esa propiedad (el implementador lo comprueba y lo documenta, para no duplicar).
  - **Excluido:** `presentation_hold_max_seconds` y cualquier valor de presentación.
- Se sube `CombatTelemetry.SCHEMA_VERSION` (1 → 2). Los movimientos de IA se registran como campo `moves` del turno del actor (actor, origen, destino, coste), solo cuando hay alguno. El implementador lee `combat_telemetry_recorder.gd` y propone el punto de enganche (la señal `combatant_moved`); no debe añadir eventos a `ai_decision_made`.
- Efecto previsto en la cabecera con los interruptores vacíos: cambian `schema_version` y `config_hash`. Todo lo demás (eventos, resultados, `scenario_hash`) idéntico.

### 4.8 Compuerta de M-2A
1. Las pruebas existentes (24 de `run_ia_tests`, `test_range_integrity`, `test_skill_catalog_integrity`) en verde.
2. Banco, cinco escenarios (`--scenario=all --n=50`, semilla 1000) y `chain_forest_lair` N = 60: **mismos eventos, mismos resultados, mismo `scenario_hash`; en la cabecera solo difieren `schema_version` y `config_hash`; y el `config` embebido difiere exclusivamente por la clave nueva `rules`.** Se adjunta la evidencia de la diferencia de `config`.
3. Pruebas nuevas en verde (sección 6).
4. Validación en partida real de Fernando: combate normal igual que antes, sin avisos nuevos.
Se **para** y se espera la validación antes de M-2B.

## 5. M-2B y M-2C (lo ya decidido)

**M-2B — Interfaz y simulador.** Línea «Movimiento» de la barra de acciones clicable (abre y cierra el modo con ratón; teclado equivalente, sin cambiar M-1B); botones de ataque apagados fuera de alcance con `COMBAT_REASON_RANGE`; mensaje al fallar por `OUT_OF_RANGE` y `NO_ATTACKER_CELL`; retirada del aviso «todavía no limita tus ataques»; `OUT_OF_RANGE` en `STALE_REASONS` de `AIActionRequester` (`NO_ATTACKER_CELL` no); `SimPlayer` con dos políticas por datos: **«avanza»** y **«espera hasta alcanzar»** (referencia principal). Compuerta: banco idéntico con interruptores vacíos; ratón y teclado equivalentes.

**M-2C — Activación y equilibrio.** Orden: 1) `ai_movement_for` con `["enemy","companion"]` y `enforced_for` vacío; 2) `enforced_for` con `["player"]`; 3) todos. Activar alcance a un rol sin movimiento para ese rol deja a los enemigos quietos: no se hace. Banco completo N = 300 con las dos políticas; métricas: rondas medias, rondas hasta el primer ataque, daño recibido por protagonista y compañeros, victorias/derrotas/huidas, melé frente a distancia, turnos sin alcanzar objetivo, **turnos de reserva durante la aproximación**, atacar-y-retirarse con arco y lanza. Valores de arco (8) y lanza (2) provisionales, ajustables solo por datos. Nueva línea base; se conserva la de M-1C. Informe `docs/movimiento_m2_informe.md` y documentación.

## 6. Pruebas de M-2A

Las pruebas que necesiten el turno de un enemigo o compañero **crean sus nodos de IA** (patrón de `ia4a_test`) o usan la escena de producción: sin ellos `GameLoop` espera para siempre (E1).

**`iam2a_test` (lógica pura y datos)**
- `CombatMovementRules`: válido, rol desconocido, repetido, tope ≤ 0, tipo erróneo.
- `CombatMovementPlanner` con un `CombatBoardState` real: ya a alcance → no se mueve y no se acerca a otro objetivo; lejos → se acerca; destino de menor coste dentro de alcance; empates (dos objetivos a igual distancia, dos casillas equivalentes) → siempre el mismo resultado; presupuesto 0; sin ranges; sin oponentes; sin camino al más cercano → `no_path` **sin buscar otro objetivo**; `target_override`; varias ranges (usa `max`); no consume RNG (se compara el estado del RNG global y del contexto de IA antes y después).
- Retenciones: `release` doble y de clave inexistente son inocuos; `wait_presentation` inmediata sin retenciones; sale por el tope con una retención que nunca se libera (con escala 0 y con escala pequeña); se vacían al empezar y acabar combate.

**`iam2a_combat_test` (Combat + IA reales)**
- `request_move` de compañero y de enemigo: válido; `NOT_ENABLED` con la lista vacía; `NOT_YOUR_TURN`; `WRONG_PHASE`; `OCCUPIED`; `UNREACHABLE`; `NO_BUDGET`; `NO_CELL`; el jugador sigue exactamente igual.
- Presupuesto: se asigna al empezar el turno del actor, no se borra a mitad de su turno, se limpia al terminar el turno y el combate; un actor de IA sin interruptor **no** recibe presupuesto.
- `get_offensive_ranges`: espada (1), lanza (2), arco (8), habilidad con alcance propio; arma bloqueada, cooldown y recursos insuficientes la excluyen; solo lectura (el estado de `Combat` antes y después es idéntico); `get_candidates` devuelve lo mismo antes y después de la extracción de la comprobación común.
- **Interruptor apagado:** un combate con IA real produce los **mismos eventos de decisión, la misma numeración y el mismo estado de RNG de IA** que sin los cambios, y no se llama al planificador, a `get_offensive_ranges` ni a `wait_presentation` (se comprueba con contadores en la prueba).
- **Interruptor encendido** (por `ai_movement_roles`): un lobo a 7 casillas se acerca con su presupuesto y, si llega, ataca en el mismo turno; si no llega, actúa la reserva o `skipped` (D4); un guerrero conserva su reserva (`defend`). El movimiento no gasta `decision_seq`. El planificador **no elige acción**: tras mover se construye un snapshot nuevo y decide el evaluador (se verifica que la decisión se calcula con la casilla nueva).
- Activación por separado: movimiento activo y `enforced_for` vacío → los enemigos se acercan y atacan; `enforced_for` activo y movimiento vacío → el comportamiento conocido de M-1C (documentado como combinación a evitar).
- Cuatro enemigos y un jugador en un rincón: nadie se pisa y nadie se bloquea para siempre; el combate termina.
- Repetición con la misma semilla: mismas casillas y mismos eventos.
- Telemetría: el movimiento queda registrado, `SCHEMA_VERSION` = 2, `config_hash` incluye `rules` y cambia al cambiar un interruptor.

**`iam2a_arena_test` (con vista, a escala 1 como `iam1b_arena_test`)**
- Un movimiento de IA con vista toma la retención y `wait_presentation` espera a que la ficha termine; el ataque posterior llega **después** de la animación.
- Cancelación a mitad (fin de combate o `clear`) libera; panel oculto o destruido libera; sustitución de una animación por otra de la misma ficha **no** libera la retención nueva; `animate_move` sin animar (duración 0 o sin ficha) libera de inmediato; una vista que nunca avisa se resuelve por el tope y el combate continúa.
- **Contrato de sincronía:** tras `Combat.request_move` de un actor de IA, y antes de ceder el control, la retención ya existe.
- El mismo combate, en simulador (sin vista) y en arena, termina con **idénticas casillas y eventos**.

## 7. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | El interruptor apagado altera algo (consultas, RNG, numeración) | Contadores y comparaciones de eventos y de RNG en `iam2a_combat_test`; banco con compuerta |
| R2 | La extracción de «utilizable» cambia `get_candidates` | Comparación antes/después y las 24 pruebas |
| R3 | `decide_and_act` asíncrono altera el orden de los eventos | Con el interruptor apagado no hay `await` real; comparación de eventos |
| R4 | Retención huérfana o liberada antes de tiempo | Claves idempotentes, liberación en todos los finales, sustitución sin emitir, tope y vaciado al empezar y acabar combate |
| R5 | Combate que acaba mientras se espera la presentación | Comprobación tras el `await` y vaciado de retenciones |
| R6 | El `config_hash` no distingue configuraciones | Sección `rules` efectiva y normalizada; prueba de cambio por interruptor |
| R7 | El tope de presentación colgaría pruebas lentas | Tope escalado por `presentation_delay`; 0 en simulador |
| R8 | Pruebas sin nodos de IA se cuelgan (E1) | Regla del §6 |
| R9 | `ItemDefinition`/lectores: campo nuevo sin lectura | No hay campos nuevos en datos de ítem en M-2A; el lector nuevo tiene su prueba |
| R10 | Alcance exigido a un rol sin movimiento | Orden de activación de M-2C |
| R11 | Doble movimiento del mismo actor en un turno | Presupuesto único por turno; prueba con dos movimientos seguidos |

## 8. Pendiente después de M-2A
Especificar en detalle M-2B y M-2C con lo que revele M-2A (informe `docs/movimiento_m2a_informe.md`); decidir el tope de presentación definitivo y la política de órdenes de Mira como evolución.
