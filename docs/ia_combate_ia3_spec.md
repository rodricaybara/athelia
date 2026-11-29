# Athelia — IA-3: Mira con órdenes (especificación)

**Fecha:** 2026-11-28 · **Base:** `docs/ia_combate_spec_v1_7_1.md` (§4.2, §8, §11.3, §15 IA-3, §16)
**Estado:** **IA-3a cerrada y validada** (2026-11-28, `AI_VERSION` 0.4.0, `docs/ia_combate_ia3a_informe.md`). **IA-3b cerrada y validada** (2026-11-29, `docs/ia_combate_ia3b_informe.md`). **IA-3c cerrada y validada** (2026-11-29, `docs/ia_combate_ia3c_informe.md`). **IA-3 cerrada.**

IA-3 hace que **Mira decida con el mismo evaluador que los enemigos** y que el jugador la dirija con **órdenes generales** (`free`, `protect`, `attack_weakest`, `attack_dangerous`, `defensive`, `conserve`) que actúan como bonificaciones, nunca como restricciones. Las órdenes **sustituyen a las antiguas estrategias de `Party`**.

## 1. Subfases

| Subfase | Contenido | Estado |
|---|---|---|
| **IA-3a** — Motor de órdenes | `CombatOrders`, `order_bonus`, `AIDecisionRunner`, Mira con el evaluador, señales, telemetría | **cerrada** |
| **IA-3b** — Selector en combate | Selector discreto en el panel de Mira (botón y atajo) en `CombatArenaViewModel`; intención por `EventBus`; estado visible y bloqueado fuera de la fase del jugador; claves `tr()`; maqueta de 2-3 layouts | **cerrada** |
| **IA-3c** — Party y migración | `Party.default_order` por companion, pantalla Party con selector de orden por defecto, migración de partidas guardadas, retirada de `CompanionStrategy` | **cerrada** |

**IA-3 se da por cerrada con IA-3c.** 3b y 3c son independientes entre sí.

## 2. Decisiones cerradas

1. Tres subfases (a, b, c).
2. Perfil propio `companion` (`obedience` 1,0, `target_preference: none`), también en `companion_base`.
3. La orden inicial sale de la estrategia de `Party` con una sola tabla, `CombatOrders.from_legacy_strategy()` (`AGGRESSIVE` → `attack_weakest`, `DEFENSIVE` → `attack_dangerous`, `AREA_FOCUS`/`BERSERKER` → `free`).
4. Magnitudes en `ai_scales.json` (`orders`): 8 / 6 / 6 / 6 / −5 (`protect`, `attack_weakest`, `attack_dangerous`, `defensive`, `conserve`); provisionales hasta IA-5.
5. El cambio entra por `EventBus.mira_order_requested`; la escena de combate lo valida y emite `mira_order_changed`.
6. `dodge` de Mira sigue sin ser candidata; evasión y `DefenseModule` para companions, spike propio.
7. Código de decisión común en `AIDecisionRunner`.
8. Una orden no aplicable no aporta nada y el `decision` lo indica.
9. Una orden desconocida se trata como `free`, con aviso y `error` en la telemetría.

## 3. Contrato que dejó 3a (lo que usan 3b y 3c)

- **`CombatOrders`** (`core/ai/combat_orders.gd`): `ORDER_IDS` (conjunto cerrado y en orden de presentación), `is_valid()`, `normalize()`, `from_legacy_strategy()`, `resolve()` → `{order_id, applicable, reason, targets, tags}`. `protect_ally` reservada. Motivos: `no_order`, `free`, `no_attacker`, `attacker_not_valid`, `no_targets`, `no_matching_candidates`.
- **Señales:** `mira_order_requested(companion_id: String, order_id: StringName)` y `mira_order_changed(companion_id, order_id)`.
- **Validación en `CombatProductionScene`:** companion de este combate y fase `PLAYER_ACTION_SELECT`. Con el protagonista caído no hay fase de selección y la orden se mantiene.
- **Estado:** `CombatAIState.active_order`; se descarta al acabar el combate.
- **Telemetría:** `combat_start.mira_order`; `order_changed` (`companion_id`, `order_id`, `previous_order_id`).

## 4. IA-3b: puntos que había que resolver (cerrados en `docs/ia_combate_ia3b_spec.md`)

- La orden inicial **no emite** `mira_order_changed`: la interfaz necesita cómo conocerla.
- Los rechazos solo se imprimen: decidir si el selector calcula por sí mismo cuándo está bloqueado o si hace falta una señal. `turn_phase_changed` no es fiable al caer el protagonista; `GameLoop.get_current_phase()` es público.
- Cómo se muestra una orden **sin efecto** (p. ej. `protect` sin atacante, `conserve` sin nada costoso): hoy solo lo dicen el Output y el `.jsonl`.
- Atajo de teclado (acción nueva en el InputMap) y textos `tr()` de las seis órdenes.
- Companion: el motor admite varios; la interfaz del MVP, uno.
- La View no accede a core (MVVM); `combat_arena_panel.gd` ya tiene accesos directos pendientes de la auditoría del hito.

## 5. IA-3c: alcance (cerrado en `docs/ia_combate_ia3c_spec.md`)

- `default_order` persistente en `Party` y su paso por el guardado; migración con `from_legacy_strategy()`.
- Pantalla Party: selector de orden por defecto en lugar del de estrategia (`party_manager`, `party_viewmodel`, `party_ui`, `party.csv`).
- Retirada de `CompanionStrategy`.
- Comprobar que un guardado antiguo con Mira recibe sus skills (incluido el ataque pesado).

## 6. Fuera de alcance de IA-3

Moral, `flee` y `combat_result_ready` (IA-4); ajuste de magnitudes y pesos (IA-5); `dodge`, `guaranteed_hit` y evasión de companions (spike propio); `protect_ally` y `ally_in_danger`.

## 7. Al cerrar cada subfase

Informe en `docs/ia_combate_ia3<x>_informe.md`; documentación según las instrucciones del proyecto; la spec v1.7.1 si cambia §8, §10 u §11.3, y `docs/ai_changelog.md` si cambia lo que la IA decide. Anclas de parche de una sola línea; cambios temporales con la marca `TEMPORAL IA-3` y retirada comprobada.
