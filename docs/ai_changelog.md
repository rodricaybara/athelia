# Athelia — Registro de cambios de la IA de combate

`ai_version` (constante `CombatTelemetry.AI_VERSION`) identifica la **lógica de decisión** de la IA de combate y viaja en el bloque `version` de cada log (`combat_start`). Se sube **a mano**, siguiendo versionado semántico, cada vez que cambia lo que la IA decide (evaluador, perfiles, órdenes, moral), y cada subida lleva su entrada aquí. Los datos que sí se detectan solos van en `config_hash` (perfiles, `ai_scales.json`, skills de combate) y el código exacto, en `git_commit`.

El tag `ai-vX.Y.Z` en git se pone cuando exista el evaluador (IA-2); hasta entonces la versión es `0.x`.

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
