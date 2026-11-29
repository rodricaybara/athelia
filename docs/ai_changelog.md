# Athelia — Registro de cambios de la IA de combate

`ai_version` (constante `CombatTelemetry.AI_VERSION`) identifica la **lógica de decisión** de la IA de combate y viaja en el bloque `version` de cada log (`combat_start`). Se sube **a mano**, siguiendo versionado semántico, cada vez que cambia lo que la IA decide (evaluador, perfiles, órdenes, moral), y cada subida lleva su entrada aquí. Los datos que sí se detectan solos van en `config_hash` (perfiles, `ai_scales.json`, skills de combate) y el código exacto, en `git_commit`.

El evaluador existe desde `0.3.0`: se etiqueta en git como `ai-v0.3.0` al cerrar IA-2b.

## 0.4.0 — 2026-11-28 (IA-3a)

Mira usa el evaluador y obedece órdenes. Cambia el comportamiento de `CompanionAI`.

- Mira elige skill y objetivo con `CombatAI.decide()` y el perfil nuevo `companion` (sin preferencia de objetivo propia); desaparecen los selectores heredados y `kind: "legacy_selector"`.
- Órdenes `free`, `protect`, `attack_weakest`, `attack_dangerous`, `defensive` y `conserve` (`CombatOrders`): bonificación de `ai_scales.json` (`orders`) × `obedience`, sin eliminar candidatas. La inicial sale de la estrategia de `Party` (desde IA-3c, 2026-11-29, de la orden por defecto de `Party`; sin cambio de versión porque la IA decide igual).
- Mira gana `skill.attack.heavy`.
- `EnemyAI` y `CompanionAI` comparten `AIDecisionRunner`; la decisión de los enemigos no cambia.
- Telemetría: `combat_start.mira_order`, evento `order_changed`, `order_id`/`order_applicable`/`order_reason`/`order_value` en `decision` y `order_bonus` en el desglose.

## 0.3.0 — 2026-11-27 (IA-2b)

Los enemigos usan el evaluador. Cambia el comportamiento de `EnemyAI`.

- `EnemyAI` elige skill y objetivo con `CombatAI.decide()`: ya no pide siempre `basic_attack`; también `heavy_attack`, `defend` y `recover`.
- Pesos de consideración en los cuatro perfiles; `beast` baja `decision_flexibility` de 15 a 5.
- Las candidatas de recuperar o defender sin efecto no se puntúan (`decision.discarded`).
- En un reintento se conserva el objetivo preferido mientras siga siendo válido.
- Evento `decision` completo (`kind: "evaluator"`), bloque de consola (`CombatAI.verbose`) y `buffs_applied` en el resultado de las skills `SELF`.
- Mira sigue con su selector heredado.

## 0.2.0 — 2026-11-25 (IA-1c)

Primera lógica de decisión real. Cambia el comportamiento de `EnemyAI`.

- Los enemigos eligen objetivo por el `target_preference` de su perfil (`TargetPicker`: `weakest`, `most_dangerous`, `last_attacker`, `random`, `none`); sin preferido, uno válido con el RNG de IA. Siguen pidiendo `basic_attack`; ya no atacan siempre al jugador.
- Gestión de fallos de acción (`AIActionRequester`): STALE se reintenta con `request_id` nuevo y el mismo `decision_seq` (máximo 2 reintentos); ERROR o reintentos agotados van a una reserva (defensa, luego recuperar) y, si no hay, `skipped`. Toda acción de IA acaba en `combat_action_completed`.
- Mira conserva su selector heredado; emite `decision` con `kind: "legacy_selector"` y recibe la gestión de fallos.
- Telemetría: eventos `decision` y `action_result` (por intento) y `log_event()`; `decision_seq` por combate.
- Próximo cambio de versión: IA-2 (evaluador y elección de skill).

## 0.1.0 — 2026-11-24 (IA-1b)

Primera entrada. La IA todavía **no decide nada nuevo**: los enemigos siguen pidiendo `basic_attack` contra el jugador y Mira elige como antes.

- Contratos de IA-1a: `BehaviorProfile` y sus cuatro perfiles base, `CombatAIState`, `CombatAIContext` (RNG de IA por combate), `CombatSnapshot`.
- Telemetría mínima de IA-1b: `CombatTelemetry` escribe `combat_start`, `combat_end` y `error` en `user://logs/combat/`.
- Próximo cambio de versión: IA-1c (elección de objetivo por `target_preference` y gestión de fallos de acción), que ya cambia el comportamiento de `EnemyAI`.
