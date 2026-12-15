# Prompt — M-1A: modelo espacial del tablero de combate

Para abrir en un chat nuevo del proyecto, con acceso al código.

---

Vamos a implementar **M-1A (modelo espacial del tablero de combate)**, primera fase del movimiento táctico. La especificación está aprobada; tu trabajo es implementarla por fases, sin ampliar el alcance.

**Lee antes:** `00_indice.md`, `estado_actual.md`, **`docs/movimiento_m1a_spec.md` (manda sobre todo lo demás)**, `athelia_referencia_sistemas.md` (Combat y GameLoop), `athelia_ui_architecture.md` (CombatArena), `ia_combate_spec_v1_7_1.md` (§13, extensiones hacia el tablero) y `docs/spike_28.md`–`docs/spike_30.md` por si el código ha cambiado. Si necesitas `docs/spike_25_informe.md` o `docs/ia_combate_legado_para_rediseno.md` y no están en el proyecto, pídemelos.

**Alcance:** posiciones como estado del core (`CombatBoardState`), ocupación, vecinos, distancia Chebyshev, colocación inicial y de incorporaciones con zonas de aparición, refuerzos pendientes, liberación de casilla de los huidos, y que la arena dibuje lo que le dice el core. **No entran:** puntos de movimiento, rutas, alcance de armas, línea de visión, terreno, obstáculos, cambios en la IA ni en las reglas de combate. Si algo de eso parece necesario, dímelo y espera.

## Decisiones cerradas (no se reabren)

- Tablero 18 × 10 leído de datos. `Vector2i(x, y)` con **x = columna, y = fila**.
- Ocho vecinos, distancia Chebyshev, diagonal = recto. **La distancia es geometría, no camino.**
- `CombatBoardState`: `RefCounted`, propiedad de `CombatSystem`, ciclo de vida como `DefenseModule`/`EscapeModule`. Nadie fuera de `Combat` coloca ni mueve; `Combat` solo expone `get_cell`, `get_board_size` y `get_occupant`.
- Datos: `data/combat/board_layout.json` (columns, rows, party_cells, enemy_cells, party_zone, enemy_zone). Zonas confirmadas: aliados columnas 0–6, enemigos columnas 10–17, todas las filas. `cell_size` se queda en `data/ui/combat_board.json`.
- Colocación: preferida → casilla libre de la zona más cercana → resto del tablero → **pendiente** (reintento en cada `round_started`, nunca `INVALID_CELL` dado por bueno). Determinista: desempate por `y`, luego `x`.
- Orden de colocación = orden actual de las fichas: `player`, `Party.get_party_members()`, `GameLoop.get_active_enemies()`.
- Huidos liberan su casilla en `Combat._apply_flee()`, **antes** de emitir `enemy_fled`. Caídos la conservan.
- Inicialización explícita: nueva señal `EventBus.combat_preparing(participants)`, emitida por `GameLoopSystem.start_combat()` justo antes de `combat_started`. No se depende del orden de conexión de listeners ni de lecturas diferidas.
- `companion_joined` solo coloca si hay combate activo; el ViewModel espera un fotograma antes de crear su ficha, como ya hace con los refuerzos.

## Antes de escribir código (Fase 0)

1. Ejecuta `test/run_ia_tests.ps1` y el banco `combat_sim_runner.gd` (`chain_forest_lair`, N=300, misma política que en el Spike 30) y **anota el punto de partida**: las series deben quedar idénticas al final.
2. Comprueba en el código y dime si algo contradice la especificación:
   - si las pruebas `ia*_test` arrancan combates con o sin arena, y si alguna emite `combat_started` a mano sin pasar por `start_combat()`;
   - si `Party.get_party_members()` devuelve un orden estable;
   - otros lectores de `combat_board.json`, `party_cells` y `enemy_cells` (pruebas, herramientas, escenas);
   - si `ia0c_test` o `ia4*_test` aseveran algo sobre huidos que dependa de la colocación o de la vista;
   - quién más podría llamar a `_apply_flee()` o retirar combatientes.
3. Preséntame el resultado y **espera mi visto bueno** antes de la fase a.

## Fases

Cada fase termina con sus pruebas en verde, el banco sin cambios y validada por mí antes de la siguiente. Los ficheros nuevos (sobre todo con `class_name`) se entregan antes que los parches que los usan; recuerda abrir el editor antes de probar un `class_name` nuevo.

**a. Datos y módulo puro** *(sin tocar `CombatSystem`, `GameLoop` ni la arena)*
- `data/combat/board_layout.json` con los valores actuales y las zonas; dejar `cell_size` en el JSON de UI.
- `core/combat/combat_board_state.gd` y su prueba, sin autoloads.
- *Acepta:* límites; ocupación y duplicados; vecinos de esquina (3), borde (5) e interior (8); distancia (3,3 → 6,5 = 3); búsqueda determinista con zona primero y resto después; tablero lleno → pendiente y reintento; mapas directo e inverso siempre coherentes; todas las casillas actuales dentro de su zona.

**b. Core: inicio de combate**
- `EventBus.combat_preparing` y una línea en `GameLoopSystem.start_combat()`.
- Integración en `CombatSystem`: crear `_board`, cargar el layout, reiniciar y colocar en `combat_preparing`, reiniciar en `_on_combat_ended`, getters públicos de solo lectura.
- *Acepta:* con `start_combat` las casillas son las del JSON y en el mismo orden que hoy, sin duplicados; el módulo ya está colocado cuando llega `combat_started`; queda vacío tras `combat_ended`; combates iniciados sin arena funcionan.

**c. Core: incorporaciones, pendientes y huidos**
- `reinforcement_spawned` y `companion_joined` (solo en combate) colocan; pendientes con reintento en `round_started` y aviso de colocación tardía (propón el hecho y espera mi aprobación del nombre).
- Liberación de la casilla en `_apply_flee()`.
- *Acepta:* refuerzos en casillas distintas y dentro de la zona enemiga; compañero que se une en combate; con un tablero minúsculo forzado en la prueba, un refuerzo queda pendiente y entra al liberarse una casilla; tras un `FLEE` la casilla queda libre y `get_cell` da `INVALID_CELL`; el caído conserva la suya; **resultado del combate, victoria y botín idénticos** a los de antes.

**d. Arena**
- `CombatTokenData.cell`; `_build_token()` la rellena con `Combat.get_cell()`; `push_error` si falta en un no pendiente (sin relecturas diferidas).
- `CombatBoardView`: sin asignación de casillas ni reserva; usa `data.cell`; `configure(board_size)` llamado desde el panel con el valor del ViewModel (la vista no toca `Combat`).
- `_on_companion_joined` espera un fotograma; corregir el comentario obsoleto sobre `combat_started`.
- *Acepta:* a pantalla completa y ~1152×648 las fichas están en **las mismas casillas que antes**; refuerzos y compañeros aparecen donde dice `Combat.get_cell()`; el huido sigue oculto; Output y Depurador → Errores sin avisos.

**e. Regresión y cierre**
- Todas las pruebas en verde; `ia25e_test` incluida.
- Banco `chain_forest_lair` y el resto de series **idénticos** a la medición inicial, y mismas decisiones de IA.
- Informe y actualización de documentación (ver Entrega).

## Reglas de trabajo

- Si el código real contradice la especificación, **dilo de inmediato y espera**; no la reinterpretes por tu cuenta.
- Respeta MVVM: la View no accede a sistemas core; el ViewModel se comunica por `changed(reason)`.
- Un campo nuevo en una data class lleva su `from_dict()` y su lectura en el registry.
- Parches «buscar → sustituir» con ancla única, para PowerShell/Windows.
- Con cada fase, cómo validar: prueba manual, qué debe verse en Output y en Depurador → Errores.
- No amplíes el alcance. Lo que descubras que queda fuera (movimiento, rutas, alcance, caídos como obstáculo, entidad sin casilla en `turn_order`) va a una lista de pendientes para M-1B.

## Entrega

Informe en `docs/movimiento_m1a.md`: lo cambiado, lo probado, lo no probado, cifras del banco antes y después, y pendientes para M-1B. Al cerrar, actualizar la documentación sin hacerla crecer: un párrafo en `athelia_historial_spikes.md` (con enlace al informe), el estado actual editado en su sitio en `athelia_referencia_sistemas.md` y `athelia_ui_architecture.md`, solo las lecciones nuevas en `athelia_lecciones_tecnicas.md`, y la tabla y los pendientes en `estado_actual.md`.
