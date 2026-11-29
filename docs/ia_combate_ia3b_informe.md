# Athelia — IA-3b: selector de orden en combate (informe de cierre)

**Fecha:** 2026-11-29 · **Spec:** `docs/ia_combate_ia3b_spec.md` · **Base:** `docs/ia_combate_ia3a_informe.md`
**Estado:** cerrada y validada. `AI_VERSION` sigue en 0.4.0 (no cambia lo que decide la IA ni la telemetría). IA-3 sigue abierta (falta 3c).

## Qué se hizo

El jugador ve la orden activa de Mira bajo su ficha y la cambia en su turno, con botón (lista al lado) o con la tecla T (orden siguiente).

| Fichero | Cambio |
|---|---|
| `ui/combat/combat_order_viewmodel.gd` (nuevo) | `CombatOrderViewModel`, hijo de `CombatArenaViewModel` (`order`); `changed("order")` |
| `ui/combat/combat_order_selector.gd` (nuevo) | `CombatOrderSelector`: botón, línea de estado y lista, construidos por código |
| `ui/combat/combat_arena_viewmodel.gd`, `combat_arena_panel.gd` | Hijo `order`; el panel instancia el selector bajo la ficha del companion |
| `core/ai/combat_orders.gd` | `HOST_GROUP` y motivos de bloqueo `LOCK_*` |
| `scenes/combat/combat_production_scene.gd` | Grupo «host de órdenes» y API de lectura; rechaza el cambio con el companion incapacitado |
| `localization/combat.csv` | 21 claves `COMBAT_ORDER_*` (ES y EN) |
| `project.godot` | Acción `combat_cycle_order` (tecla física T) |
| `core/event_bus.gd` | Comentarios de las señales de orden |
| `test/ia3b_test.gd` / `.tscn` (nuevo) | 54 comprobaciones (bloques A–E) |

## Fase 0: hallazgos

- La escena de combate entra en el árbol antes que el HUD y fija la orden inicial sin señal; `combat_started` llega después de ambos, así que la interfaz la **consulta**.
- El menú de acciones no se bloquea por turno: lo hace `PlayerCombatController.input_enabled`. No servía de referencia para el selector.
- `player_turn_started` llega antes de `PLAYER_ACTION_SELECT`: el selector escucha `turn_phase_changed` y vuelve a preguntar a la escena.
- La tecla T estaba libre.

## Contrato

- La escena es el «host de órdenes» (grupo `CombatOrders.HOST_GROUP`): `get_order_companion_id()`, `get_active_order(id)`, `get_order_lock(id)` (`""`, `LOCK_NOT_YOUR_TURN`, `LOCK_PLAYER_DOWN`, `LOCK_COMPANION_DOWN`).
- La orden solo cambia con `mira_order_requested`; la interfaz solo se actualiza con `mira_order_changed`.
- «Sin efecto» sale de `ai_decision_made` (`order_applicable`, `order_reason`); `free` no avisa. La última decisión manda y cambiar de orden borra el aviso.
- Los botones del selector no toman foco. Sin companion no hay selector; con varios, solo uno.

## Validación

| Prueba | Resultado |
|---|---|
| `ia3b_test` | 54 OK, 0 fallos |
| `ia3a_test` | 54 OK, 0 fallos |
| Depurador | Sin errores (confirmado por Fernando) |

- **Seis enemigos, 1152×648** (2026-11-28, victoria en 13 rondas): lista sin mover fichas ni tapar enemigos; 148 eventos, 0 huecos, 7 `order_changed`; aviso «nadie te ha atacado» coherente con el Output.
- **Protagonista caído** (parche temporal, retirado y comprobado): selector desactivado y `protect` aplicada a quien le derribó hasta dejar de ser objetivo.
- **Mira incapacitada** (1680×1050, inglés): selector visible y desactivado, texto sin recortes; victoria.
- **Dos combates en la misma sesión** (2026-11-29, 6 y 8 enemigos): el segundo empieza en `attack_weakest` tras acabar el primero en `attack_dangerous`; una línea por cambio.

**Sin validar en partida:** combate sin companion (lo cubre el test) y el texto de «protagonista caído» en pantalla (cubierto por el test; en partida se confirmó el botón desactivado).

## Combate de la guarida (análisis de telemetría)

`combat_20261129_124812_…bb13.jsonl`: primer análisis fuera de la emboscada. 8 enemigos, victoria en 15 rondas, 168 eventos sin huecos, 90 acciones `OK`, sin errores ni reintentos. Mira: 12/15 aciertos, 241 PV quitados, 4 bajas; protagonista: 9/15, 189, 4. Los enemigos quitaron 28 PV en total.

- **`kill_possible` usa los PV reales del objetivo** (`CombatSystem.estimate_damage()`), contra la spec §6 (D1, solo información observable). En R1, `wolf_2` (50 PV) y `wolf_3` (45 PV) se veían igual de sanos y el ataque ligero puntuó 10,7 y 14,4. Viene de IA-0c; sin cambiar.
- Basta el mejor grado posible para `kill_possible`: el ataque pesado «podía matar» a los 8 enemigos sanos. El daño de Mira (19–26) satura la referencia 10.
- La orden (+6) supera la flexibilidad (5): en 15 de 15 decisiones solo fueron elegibles objetivos marcados.
- Los soldados empatan siempre entre protagonista y Mira (`preferred_tie` en 19 de 19).

## Pendientes que deja

- Tab no cambia de objetivo tras pulsar un botón de acción (se queda con el foco). Anterior a 3b; se arregla con el rediseño de la pantalla de combate (`focus_mode = FOCUS_NONE`).
- El registro de combate muestra claves sin traducir (`character_telmori_wolf_name`, `character_telmori_warrior_name`).
- El texto de los botones de acción desactivados no se lee.
- El aviso de estado (naranja, pequeño) se lee poco sobre el mapa.
- `kill_possible` con PV reales: decidido corregirlo antes o durante IA-5, siempre antes de ajustar los pesos, para no ajustarlos dos veces.
