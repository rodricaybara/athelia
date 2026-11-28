# Athelia — IA-3a: motor de órdenes (informe de cierre)

**Fecha:** 2026-11-28 · **Spec:** `docs/ia_combate_ia3_spec.md` (subfase 3a) y `ia_combate_spec_v1_7_1.md` §4.2, §5, §8, §11.3, §12
**Estado:** cerrada y validada. `AI_VERSION` 0.4.0. IA-3 sigue abierta (faltan 3b y 3c).

## Qué se hizo

Mira decide con el mismo evaluador que los enemigos. Una orden es una **bonificación** (magnitud de datos × `obedience`) sobre las candidatas que `CombatOrders` marca; nunca añade ni quita candidatas. Sin interfaz: la orden inicial sale de la estrategia de `Party`.

| Fichero | Cambio |
|---|---|
| `core/ai/combat_orders.gd` (nuevo) | Ids de orden, `normalize`, `from_legacy_strategy`, `get_scale`, `resolve`, `matches`. Puro, sin RNG |
| `core/ai/ai_decision_runner.gd` (nuevo) | Parte común de `EnemyAI` y `CompanionAI`: snapshot, decisión, evento `decision`, petición, reintentos y `skip_turn` |
| `core/combat/enemy_ai.gd`, `core/companions/companion_ai.gd` | Reescritos sobre el runner. Fuera los selectores heredados y `attack_skill_id` |
| `core/ai/combat_ai.gd` | `decide(…, order_id := &"")`; devuelve `order_id`, `order_applicable`, `order_reason`, `order_value`; `order_bonus` en el desglose y `orden=` en la consola |
| `core/ai/combat_ai_context.gd`, `combat_ai_state.gd` | `set_order()`; `active_order` en uso |
| `data/ai/ai_scales.json`, `core/ai/ai_scales.gd` | Sección `orders` (obligatoria y validada) |
| `data/ai/profiles/companion.tres` (nuevo), `companion_mira.tres`, `companion_base.tres` | Perfil `companion`; Mira gana `skill.attack.heavy` (valor 60) |
| `core/event_bus.gd` | `mira_order_requested` y `mira_order_changed` |
| `scenes/combat/combat_production_scene.gd` | Orden inicial, validación del cambio, evento `order_changed` |
| `core/ai/combat_telemetry.gd`, `combat_telemetry_header.gd` | 0.4.0; `combat_start.mira_order` |
| `test/ia3a_test.gd` / `.tscn` (nuevo) | 54 comprobaciones (bloques A–H) |
| `test/ia1a_test.gd`, `ia1c_test.gd`, `ia2a_test.gd`, `ia2b_test.gd` | Aserciones y listas de ficheros escaneados |

Magnitudes (provisionales, IA-5): `protect` 8, `attack_weakest` 6, `attack_dangerous` 6, `defensive` 6, `conserve` −5. Perfil `companion`: pesos de `soldier`, sin preferencia de objetivo, `target_bonus` 0, flexibilidad 5, supervivencia 0,25 / 6, `obedience` 1,0, sin huida ni moral.

## Fase 0: hallazgos

- `EnemyAI` y `CompanionAI` duplicaban decidir, pedir, emitir y reintentar: se extrajo el runner.
- El cuarto argumento de `evaluate()` era un `Dictionary` y `decide()` no recibía orden.
- Una partida nueva deja a Mira en `AGGRESSIVE`: su orden inicial es `attack_weakest`.
- Con el protagonista caído la fase es `PLAYER_INCAPACITATED` (no figuraba en la referencia) y `turn_phase_changed` no es fiable en ese momento: se consulta `GameLoop.get_current_phase()`.
- `dodge` de Mira produce una línea `ℹ️` en el Output por combate, no un aviso del Depurador.
- La estructura de carpetas decía que `companion_ai` ya usaba `TargetPicker` y `CombatSnapshot`; no era así.
- `wolf_test.tres` ya tenía `beast` y `medium` (pendiente caducado en `estado_actual.md`).

## Decisiones

Las nueve de la spec se cerraron con la recomendada. Añadido a petición de Fernando: ataque pesado para Mira (dos ataques; el pesado, de 25, es `costly` porque supera 0,4 × 52,5 de estamina).

## Diferencias respecto a la spec

- Las magnitudes llevan signo en los datos; `resolve()` no devuelve `sign`.
- `decide()` usa `&""` como «sin orden» (enemigos, `order_id` vacío); `evaluate()` recibe la orden ya resuelta, no el id.
- `active_order` sigue vacío por defecto: solo los companions reciben orden.
- La escena valida contra `companion_ids`, con la comprobación de fase inyectable (`order_phase_check`).
- `set_order()` solo devuelve `false` si no hay estado de IA.
- `order_changed` lo escribe la escena con `log_event()`, no el recorder.
- `mira_order_changed(companion_id, order_id)`, no `(order_id)`.
- Un companion incapacitado emite `decision` con `kind: "skip"`.

## Validación

| Prueba | Resultado |
|---|---|
| `ia3a_test` | 54 OK (2 advertencias provocadas: `protect_ally`, `ia3a_unknown`) |
| `ia0c_test` / `ia0d_test` | 64 / 85 OK |
| `ia1a_test` / `ia1b_test` / `ia1c_test` | 159 / 41 / 71 OK |
| `ia2a_test` / `ia2b_test` | 63 / 32 OK |

`ia0c_test` daba 67 en informes anteriores. Hoy omite su sección E (`RUN_GAMELOOP_TEST = false`), que esta subfase no tocó: es la causa probable, no comprobada.

**Partida 1** (seis enemigos con Mira, `combat_20261128_155947_…jsonl`): victoria en 11 rondas. `mira_order` inicial `attack_weakest`; decisiones `evaluator`; seis `order_changed`; repetir la orden da «sin cambios»; 0 desgloses que no sumen y 0 huecos en `event_seq`. `protect` bonificó solo al lobo que había atacado al protagonista; `attack_weakest`, solo al lobo herido; `attack_dangerous`, solo a los guerreros. `conserve` salió «sin efecto» en las rondas 8–11 porque el ataque pesado no era pagable.

**Partida 2** (telemetría desactivada): victoria en 20 rondas, sin líneas de telemetría en el Output (la carpeta de logs no se revisó). `conserve` resta 5 al ataque pesado (ronda 1). Con el protagonista caído en la ronda 3, Mira mantiene `protect`: bonifica a quien le derribó (rondas 4–8) y pasa a `attacker_not_valid` cuando ese enemigo deja de ser objetivo (9–20). El rechazo del cambio con el protagonista caído no se provocó en partida; lo cubre `ia3a_test`.

Depurador: solo avisos anteriores (`skill_roller.gd:109`, `combat_arena_viewmodel.gd:434`). Cambios `TEMPORAL IA-3` retirados (confirmado por Fernando).

## Observaciones para IA-5 (sin cambiar)

- `defensive` apenas se nota: `defend` ≈4,6 y `recover` ≈10,4 con el bono, frente a ataques de 11–16. Mira no los eligió.
- Tras dos ataques pesados, Mira alterna el ligero (gasta 10, recupera 10) y se queda en 22,5 de estamina: el pesado deja de ser candidata.
- `hp_state` y `threat` tienen tres niveles: los empates son frecuentes y entonces la orden bonifica a todos.
- La orden pesa, pero la flexibilidad permite elegir otra candidata (ronda 4 de la partida 2).

## Pendientes que deja

- Guardado antiguo con Mira: sin comprobar que reciba el ataque pesado (3c).
- Los rechazos de orden solo se imprimen y la orden inicial no emite `mira_order_changed`: 3b necesita decidir cómo informa a la interfaz.
- `docs/ai_changelog.md`: entrada 0.4.0 entregada; falta el tag `ai-v0.4.0`.
