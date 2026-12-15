# Athelia — M-1A: modelo espacial del tablero (especificación v2)

Estado: **v2 aprobada por Fernando (2026-12-15), con C1 y C2 confirmadas. Implementada y cerrada el 2026-12-15** (informe: `docs/movimiento_m1a_informe.md`). El plan por fases y el prompt de implementación están en `docs/movimiento_m1a_prompt.md`. Los nombres marcados *(nuevo)* eran propuestas y ya existen con ese nombre; el resto se comprobó en el código (2026-12-15).

Alcance: solo el modelo espacial (posiciones, ocupación, vecinos, distancia, colocación inicial y de incorporaciones, liberación de casillas de huidos). **Fuera de M-1A:** puntos de movimiento, rutas, alcance de armas, línea de visión, terreno y obstáculos, decisiones de la IA.

Cambios respecto a la v1: zonas de aparición y refuerzos pendientes (R2), liberación de casillas de huidos (R3), orden de inicialización garantizado sin depender de listeners (R4), verificación de que liberar casillas no altera victoria, huida ni botín (apartado 4).

---

## 1. Fase 0 — lo que hace hoy el código

| Hecho | Dónde |
|---|---|
| Las posiciones solo existen en la vista: `CombatBoardView._cells` (entity_id → `Vector2i`). `Combat` no guarda ninguna. | `ui/combat/combat_board_view.gd` |
| Colocación: la casilla n-ésima de `party_cells` / `enemy_cells` por orden de llegada de la ficha; si se agotan, columna de reserva (2 aliados, `columns-3` enemigos, fila `index % rows`). Sin comprobar ocupación. | `CombatBoardView._add_combatant()`, `_cell_at()` |
| El orden de llegada de fichas es el del ViewModel: `player`, luego `Party.get_party_members()` (todos, también incapacitados) y luego `GameLoop.get_active_enemies()`, que **recorre `turn_order`, es decir, orden de iniciativa**, no el de `enemy_ids`. | `CombatArenaViewModel._on_combat_started()`; `GameLoopSystem.get_active_enemies()` |
| `Combat` ya tiene módulos `RefCounted` (`DefenseModule`, `EscapeModule`) creados con `.new()` en `_ready()` y con `reset()` en `_on_combat_ended()`. | `core/combat/combat_system.gd` (`_ready`, `_on_combat_ended`) |
| `Combat` está conectado a `combat_started` y `combat_ended`. **No** a `reinforcement_spawned` ni a `companion_joined`. | `CombatSystem._ready()` |
| `start_combat()` calcula `participants`, `_roster` y `turn_order` y **después** emite `combat_started` de forma síncrona. Es el único sitio que lo emite. | `GameLoopSystem.start_combat()` |
| `_spawn_reinforcements()` añade todos los refuerzos a `participants` y `turn_order` de golpe, al empezar una ronda, y emite `reinforcement_spawned(enemy_id, definition_id)` por cada uno. El ViewModel espera un fotograma antes de crear su ficha. | `GameLoopSystem._spawn_reinforcements()`; `CombatArenaViewModel._on_reinforcement_spawned()` |
| `PartyManager.join_party()` registra al compañero, lo añade a `_party_members` y **después** emite `companion_joined`, también fuera de combate. El ViewModel crea la ficha **en el acto** (sin esperar fotograma). | `core/companions/party_manager.gd`; `CombatArenaViewModel._on_companion_joined()` |
| **Huida:** `Combat._apply_flee()` (solo enemigos) marca `_fled[id]` y emite `enemy_fled`. `GameLoop` anota el id y lo retira de `participants`/`turn_order` al cerrar la acción en curso (`_retire_fled`). El ViewModel marca `token.has_fled`; la ficha se oculta (`CombatFigure.visible = not has_fled`) pero su hueco (`slots`) se conserva. | `CombatSystem._apply_flee`; `GameLoopSystem._on_enemy_fled`, `_retire_fled`; `CombatArenaViewModel._on_enemy_fled`; `CombatBoardView.slots` |
| **Caídos:** la ficha sigue en su casilla, atenuada (`is_defeated`). | `CombatTokenData.is_defeated` |
| `data/ui/combat_board.json` (columns, rows, cell_size, party_cells, enemy_cells) solo lo lee `CombatBoardView` (en los ficheros revisados). | `LAYOUT_PATH` |
| Un comentario del ViewModel afirma que `combat_started` no se emite desde `game_loop_system.gd`. Es falso: se emite en `start_combat()`. | `CombatArenaViewModel._on_combat_started()` |

---

## 2. Decisiones

### Cerradas
- Tablero 18 × 10 (de datos, no fijo en código).
- `Vector2i(x, y)` con **x = columna, y = fila** (coherente con el JSON actual y con `_place()`).
- Posiciones = estado del core; la vista no asigna ni modifica posiciones.
- Una ficha por casilla. Ocho vecinos. Distancia Chebyshev. Diagonal = recto.
- Módulo `CombatBoardState` (`RefCounted`, propiedad de `CombatSystem`); `cell_size` queda en datos de UI y dimensiones/posiciones pasan a `data/combat/board_layout.json`.
- Mismas series del banco y mismos resultados deterministas: M-1A no cambia reglas, IA, costes ni resultados.
- Huida abstracta en esta fase (sin desplazamiento físico).

### Ajustes de la revisión (incorporados en esta versión)
- **R2.** Refuerzos: buscar primero en la zona de aparición de su bando, después en el resto del tablero; si no cabe, quedan **pendientes**, no con `INVALID_CELL` como si hubieran entrado (3.9).
- **R3.** Huidos liberan su casilla; caídos la conservan (3.10).
- **R4.** El orden de inicialización se garantiza con un protocolo explícito, no con el orden de conexión de listeners (3.11).
- **R5.** Criterio de regresión reforzado (apartado 7, T7).

### Confirmadas (2026-12-15)
- **C1. Valores de las zonas de aparición.** Propuesta provisional, que contiene todas las casillas actuales de `combat_board.json`: aliados columnas 0–6, enemigos columnas 10–17, todas las filas (columnas 7–9 quedan como tierra de nadie). Están en datos y se ajustan sin tocar código.
- **C2. Nombre de la señal nueva** de preparación del combate (3.11): `combat_preparing`.

---

## 3. Especificación

### 3.1 Coordenadas, dimensiones y datos
- Celda = `Vector2i(columna, fila)`; válida si `0 <= x < columns` y `0 <= y < rows`.
- `INVALID_CELL = Vector2i(-1, -1)` *(nuevo)*: «sin casilla».
- `data/combat/board_layout.json` *(nuevo)*: `columns`, `rows`, `party_cells`, `enemy_cells` (valores movidos tal cual del JSON actual) y `party_zone`, `enemy_zone` *(nuevo)* como rectángulos `[x0, y0, x1, y1]` inclusivos (C1). En `data/ui/combat_board.json` queda solo `cell_size`.

### 3.2 Fuente única de verdad
`CombatBoardState` *(nuevo, `core/combat/combat_board_state.gd`, `class_name`, `extends RefCounted`)*, propiedad de `CombatSystem` (`_board`). Ni la vista ni el ViewModel guardan posiciones: solo copian la casilla a su ficha.

### 3.3 Registro y consulta
- `cell_of(id) -> Vector2i` (`INVALID_CELL` si no tiene), `has(id) -> bool`.
- Mapa `entity_id → Vector2i` y mapa inverso `Vector2i → entity_id`; la coherencia entre ambos es un invariante comprobable.

### 3.4 Ocupación
- `occupant_at(cell) -> String` ("" si libre), `is_free(cell) -> bool` (dentro del tablero y sin ocupante).
- `place(id, cell) -> bool`: falla sin cambios si la celda está fuera, ocupada, o si `id` ya tiene casilla.
- `remove(id)`: libera la casilla. Lo usan el reinicio del combate y la huida (3.10).

### 3.5 Límites
`is_inside(cell) -> bool`, `size() -> Vector2i`.

### 3.6 Vecinos
`neighbors(cell) -> Array[Vector2i]`: adyacentes **dentro del tablero**, sin mirar ocupación, en orden fijo (N, NE, E, SE, S, SO, O, NO). Esquina 3, borde 5, interior 8.

### 3.7 Distancia
`distance(a, b) -> int = max(|ax-bx|, |ay-by|)`, función estática pura. **Es geometría, no camino:** ninguna función de M-1A afirma que exista una ruta transitable. La ruta (M-1B) usará `neighbors` + `is_free`.

### 3.8 Colocación inicial y criterio de búsqueda
- `place_next(id, is_party) -> Vector2i`: la preferida es la casilla `n` de `party_cells`/`enemy_cells`, con `n` = nº de entidades de ese bando ya colocadas (contador por bando, como hacía la vista). Si la lista se agota, la preferida es la primera casilla del bando.
- Búsqueda de la casilla final (R2), en este orden:
  1. La preferida, si está libre y dentro de la zona del bando.
  2. La casilla libre **de la zona del bando** más cercana a la preferida (distancia Chebyshev; empate por `y`, luego `x`).
  3. Si la zona no tiene ninguna libre, la casilla libre **del resto del tablero** más cercana a la preferida, con el mismo desempate.
  4. Si el tablero está lleno: la entidad queda **pendiente** (3.9).
- El criterio es determinista, para no alterar la repetibilidad del banco.
- **Orden de colocación = orden actual de las fichas:** `player`, `Party.get_party_members()`, `GameLoop.get_active_enemies()`. Con los datos actuales cada ficha cae en la misma casilla que hoy. Solo cambia la reserva con más de 4 aliados o más de 14 enemigos (hoy columna fija; después, la más cercana dentro de su zona).

### 3.9 Incorporaciones a mitad de combate y pendientes
- `reinforcement_spawned(enemy_id, _)` → `place_next(enemy_id, false)`, en orden de emisión.
- `companion_joined(companion_id)` → `place_next(companion_id, true)`, **solo si `GameLoop.is_in_combat()`** (`join_party` también se llama fuera de combate; esos compañeros se colocan al iniciar el siguiente combate). Si ya tiene casilla, no hace nada.
- **Pendientes (R2):** si `place_next` no encuentra casilla, el módulo guarda el id en `pending_ids()`, `Combat` hace `push_error` una vez y `get_cell(id)` devuelve `INVALID_CELL`. En cada `round_started`, `Combat` reintenta los pendientes. Esto es «esperar a la ronda siguiente» sin tocar `GameLoop`. La entidad sigue en `turn_order`; en M-1A nada consume su casilla.
- Aviso a la arena de una colocación tardía: mecanismo por definir en T5 (nombre del hecho, probablemente vía `combat_feedback`). Con los datos actuales no ocurre; se ejercita en la prueba con un tablero minúsculo.
- La ficha de un pendiente llega con `INVALID_CELL` y la vista no la dibuja hasta que reciba casilla.

### 3.10 Liberación de casillas (R3)
- **Huidos libran su casilla:** `Combat._apply_flee()` llama a `_board.remove(entity_id)` justo después de marcar `_fled[id]` y **antes** de emitir `enemy_fled`, de modo que los oyentes ya ven la casilla libre. Solo huyen enemigos (`_apply_flee` rechaza aliados; la huida del protagonista termina el combate por `EscapeModule`).
- **Caídos conservan su casilla** hasta el fin del combate (siguen dibujados, atenuados). Si en el futuro un caído pasa a ser obstáculo táctico, el modelo ya lo permite.
- La ficha de un huido conserva su copia de `cell` en `CombatTokenData` y su hueco en `slots`, ya oculta. El ViewModel nunca vuelve a leer la casilla de fichas ya creadas, así que liberar la casilla en el core no mueve ni muestra nada en la arena (verificación en el apartado 4).

### 3.11 Orden de inicialización garantizado (R4)
Principio: **ninguna lectura de posiciones puede depender del orden de conexión de listeners.**

- **Inicio de combate:** nueva señal `EventBus.combat_preparing(participants: Array)` *(nuevo, C2)*, emitida por `GameLoopSystem.start_combat()` **inmediatamente antes** de `combat_started` (una línea; `participants`, `_roster` y `turn_order` ya están calculados). `Combat` se conecta a ella, hace `_board.reset()` y coloca a todos. Como la emisión es síncrona, cuando se ejecuta cualquier oyente de `combat_started` (por ejemplo la arena) todos los de `combat_preparing` ya han terminado. Es un protocolo de dos fases, no una casualidad de conexión.
- **Refuerzos:** `Combat` coloca de forma síncrona al recibir `reinforcement_spawned`; el ViewModel ya espera un fotograma antes de construir la ficha, lo que garantiza que haya terminado.
- **Compañeros:** como `PartyManager` emite `companion_joined` de forma síncrona y el ViewModel crea la ficha al momento, el ViewModel pasará a esperar un fotograma, igual que con los refuerzos (cambio de una línea en `_on_companion_joined`).
- **Se elimina** la «relectura diferida» de la v1. En su lugar, si el ViewModel lee `INVALID_CELL` de un combatiente que no está pendiente, es un error de programación: `push_error`.
- **Reinicio:** `_board.reset()` al recibir `combat_preparing` (así un combate anterior terminado de forma anómala no deja restos) y en `_on_combat_ended`.
- **Alternativa descartada:** colocar «a demanda» dentro de `get_cell()`. Cubre cualquier orden sin tocar `GameLoop`, pero obliga a que un getter tenga efectos laterales.

### 3.12 Relación con `CombatSystem`, la IA y la arena
**`CombatSystem` (cambios mínimos; la lógica vive en el módulo, el fichero ya tiene ~1900 líneas):**
- `_ready()`: crear `_board`, cargar `board_layout.json`; conectar `combat_preparing`, `reinforcement_spawned`, `companion_joined` y `round_started`.
- `_apply_flee()`: liberar casilla (3.10). `_on_combat_ended()`: reiniciar.
- API pública de solo lectura: `get_cell(id)`, `get_board_size()`, `get_occupant(cell)`. **No se expone el módulo mutable.**

**Arena:**
- `CombatTokenData.cell: Vector2i` *(nuevo, = INVALID_CELL)*; `CombatArenaViewModel._build_token()` lo rellena con `Combat.get_cell(id)`.
- `CombatBoardView` deja de asignar casillas: se eliminan `_party_cells`, `_enemy_cells`, `_party_count`, `_enemy_count` y `_cell_at()`; `_add_combatant()` usa `data.cell`. Sin casilla de reserva en la vista.
- Dimensiones: `CombatBoardView.configure(board_size: Vector2i)` *(nuevo, parte del contrato de vista)*, llamado por el panel con el valor que expone el ViewModel. La vista no consulta `Combat` directamente.
- Corregir el comentario obsoleto sobre `combat_started` en `_on_combat_started()`.

**IA:** sin cambios en M-1A. Las posiciones llegarán a la IA solo por el snapshot congelado, nunca consultando `Combat` mientras puntúa (regla de `CombatSnapshot`). En M-4 se añadirán campos de distancia y subirá `SCHEMA_VERSION`. `get_candidates()` no cambia.

**Señales nuevas:** solo `combat_preparing`. El movimiento (M-1B) necesitará un hecho `combatant_moved`; se decide entonces.

### 3.13 Ciclo de vida
Como `DefenseModule` y `EscapeModule`: creado una vez en `Combat._ready()` y reiniciado al preparar y al acabar cada combate. Al ser `RefCounted` no es un nodo. El resumen de fin de combate no necesita casillas, así que reiniciar en `combat_ended` no afecta a la arena.

---

## 4. ¿Liberar la casilla de un huido altera victoria, huida o botín?

Comprobado por lectura: **no.** Ninguno de estos consumidores lee posiciones.

| Consumidor | Qué usa | Posiciones |
|---|---|---|
| Victoria/derrota (`GameLoopSystem._check_combat_conditions`, `_retire_fled`) | `turn_order`, `participants`, salud. Un enemigo retirado cuenta como inactivo. | No |
| Resultado del combate (`GameLoopSystem._build_combat_result`, `CombatResult.status_of`) | `_roster`, salud, `Combat.is_fled(id)`, incapacitación | No |
| Botín (`CombatLootSpawner`) | Solo `EventBus.enemy_defeated`; un huido no suelta botín | No |
| Arena (`_on_enemy_fled`, `CombatFigure`, `CombatBoardView.slots`) | `has_fled`, ocultar la figura, conservar el hueco | Solo la copia de `cell` ya guardada en la ficha |
| IA (`get_candidates`, `_get_opponents`, `_is_valid_target`) | `is_fled`, salud, `GameLoop.get_active_enemies()` | No |

Lo que no he comprobado: si alguna prueba `ia*_test` asevera algo sobre huidos que dependa de la vista o de la colocación (ver apartado 6). T6 cubre esto con una prueba.

---

## 5. Incompatibilidades y riesgos

1. **Cambia `GameLoopSystem`:** una línea (emitir `combat_preparing`) y una señal en `EventBus`. No altera orden de turnos ni resultados, pero es un contrato del ciclo de vida; por eso se señala.
2. **Orden de colocación de enemigos** = orden de iniciativa. Determinista, pero si cambia la iniciativa de un enemigo, cambia su casilla. Es lo que ocurre hoy.
3. **Aliados:** la arena muestra a todo el grupo, pero `participants` solo incluye a los activos. El módulo debe colocar a todos los miembros mostrados.
4. **Zonas (C1):** si una zona es demasiado pequeña para una formación futura, la colocación desborda al resto del tablero. Es un ajuste de datos.
5. **`class_name` nuevo:** abrir el editor antes de las pruebas; el fichero nuevo se entrega antes que los parches que lo usan.
6. **Lector único del JSON:** solo he revisado los ficheros que he leído; hay que buscar otros lectores de `combat_board.json` antes de moverlo.
7. **Entidad pendiente en `turn_order`:** existe un caso límite (tablero lleno) en el que actúa sin casilla. Irrelevante en M-1A; M-1B deberá definirlo.

## 6. Por verificar al empezar la implementación
- Si las pruebas `ia*_test` arrancan combates con o sin arena (el módulo debe funcionar sin vista) y si alguna emite `combat_started` a mano sin pasar por `start_combat()`.
- Que `Party.get_party_members()` devuelve un orden estable.
- Otros lectores de `combat_board.json`, `party_cells` y `enemy_cells`.
- Que las pruebas de huida existentes (`ia0c_test`, `ia4*_test`) no dependen de la colocación.

## 7. Tareas pequeñas y verificables

| # | Tarea | Verificación |
|---|---|---|
| T1 | Crear `data/combat/board_layout.json` con los valores actuales más las zonas (C1); dejar `cell_size` en el JSON de UI. | Casillas idénticas a las actuales; todas dentro de su zona. |
| T2 | Crear `CombatBoardState` y su prueba pura (sin autoloads). | Límites; ocupación y duplicados; vecinos de esquina (3), borde (5) e interior (8); distancia con casos mixtos (3,3→6,5 = 3); búsqueda determinista **con zona primero y resto del tablero después**; tablero lleno → pendiente y reintento; invariante de mapas coherentes. |
| T3 | Señal `combat_preparing` (EventBus + una línea en `GameLoopSystem.start_combat`) e integración en `CombatSystem` (creación, reinicios, colocación, getters). | Prueba con `start_combat`: casillas = las del JSON en el mismo orden, sin duplicados; el módulo ya está colocado cuando llega `combat_started`; vacío tras `combat_ended`. |
| T4 | `CombatTokenData.cell`, ViewModel (con `push_error` si falta casilla) y `CombatBoardView` (+ `configure`). | A pantalla completa y ~1152×648: fichas en las mismas casillas que antes; Output y Depurador → Errores sin avisos. |
| T5 | Refuerzos, `companion_joined` (con espera de un fotograma en el ViewModel) y pendientes. | Combate con refuerzos: casillas distintas y libres, dentro de la zona enemiga; compañero que se une en combate; con un tablero de 2×2 forzado en la prueba, un refuerzo queda pendiente y entra al liberarse una casilla. |
| T6 | Liberación de huidos. | Tras un `FLEE` la casilla queda libre y `get_cell` da `INVALID_CELL`; el caído conserva la suya; la ficha del huido sigue oculta y sin moverse; el resultado del combate y el botín son idénticos. |
| T7 | Regresión. | `run_ia_tests.ps1` en verde; series del banco `chain_forest_lair` idénticas antes y después; ninguna decisión de IA, coste ni resultado cambia. |
| T8 | Cierre del spike según las reglas del proyecto. | Historial, referencia de sistemas, arquitectura de UI, lecciones y `estado_actual.md` actualizados sin apilar versiones. |

## 8. Criterio de cierre de M-1A
Posiciones en el core como única fuente de verdad; la vista sin autoridad sobre ellas; inicialización garantizada sin depender del orden de listeners; huidos liberan casilla y caídos la conservan; combates y series del banco idénticos; ninguna regla de movimiento, alcance ni IA tocada.
