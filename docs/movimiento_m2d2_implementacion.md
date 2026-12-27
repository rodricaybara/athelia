# M-2D.2 — Implementación del desempate (paso 2)

Spec: `movimiento_m2d2_spec.md`. Base: código de `d32a245`. Todo lo de abajo está probado en Linux (Godot 4.8.stable); en Windows está pendiente.

## Cambios

| Fichero | Cambio |
|---|---|
| `core/combat/combat_movement_planner.gd` | Parámetro `prefer_reachable` y desempate; clave `tie` cuando se evalúa |
| `core/combat/combat_movement_rules.gd` | Clave opcional `tie_reachable_for` (ausente = `[]`) |
| `core/combat/combat_system.gd` | `tie_reachable_roles` e `is_tie_reachable_enabled()` |
| `core/ai/ai_decision_runner.gd` | Pasa el interruptor al planificador real; el inyectado conserva 5 argumentos |
| `core/ai/combat_telemetry_header.gd` | Registra `rules.movement.tie_reachable_for` solo si no está vacío |
| `data/combat/movement_rules.json` | `"tie_reachable_for": []` (regla apagada) |
| `test/tools/combat_sim_runner.gd` | `--plan-tie-reachable`, `--turn-trace=tie` |
| `test/tools/combat_turn_trace.gd` | Réplica con la regla, registro de intervención, modo `tie` |
| `test/iam2d2_test.gd` y `.tscn` | Nuevos, 42 comprobaciones |

## Resultados

**Batería:** 41 de 41 pruebas `ia*` sin fallos ni errores de script.

**Interruptor apagado** (código anterior frente a nuevo; E2, PE y E3 en los tres escenarios, `--n=10`):
- `runs.jsonl`: sin diferencias.
- Eventos: solo difieren `combat_id`, `elapsed_ms`, `version.run_label` y `version.git_dirty`.
- `config_hash`: idéntico en E2, PE y E3.
- Frente a los registros de Windows de las mismas semillas: sin diferencias en `runs.jsonl` (salvo `log_files`, excluido).

**Interruptor encendido para `enemy`:**
- `config_hash` distinto en los tres casos.
- Con traza y sin ella: mismos `runs.jsonl` y mismos eventos (salvo los campos volátiles).

| Traza | E2 (modo `tie`) | PE (`on`) | E3 (`on`) |
|---|---|---|---|
| Turnos enemigos | 3728 | 4135 | 4619 |
| Cambia la elección | 36 | 47 | 34 |
| Mantiene el menor id (alcanzable) | 284 | 346 | 385 |
| Ninguno alcanzable | 439 | 508 | 587 |
| Turnos P | no se clasifica | 0 | 0 |
| Fallos de intervención, réplica distinta, P con atacable empatado | 0 | 0 | 0 |

En todas las intervenciones con un empatado alcanzable, el enemigo terminó pudiendo atacar al elegido.

Estas cifras son comprobaciones de funcionamiento, no resultados de la regla: la muestra es pequeña y no se ha medido ningún efecto en el equilibrio.

## Correcciones a la spec

1. **§2.3 era incorrecta.** `ai_decision_runner.gd` nunca pasa `target_override` al planificador real, así que las órdenes de Mira no influyen hoy en a quién se acerca. El desempate respeta `target_override` en el planificador, pero en el juego ese camino no se usa. Solo importa si algún día se activa la regla para `companion`. Anotado, sin arreglar.
2. **§4.1 tiene un cuarto caso.** Además de «cambia la elección», «ninguno alcanzable» y «elige alcanzable pero no completa el movimiento», existe «mantiene el menor id porque ya era alcanzable» (`mantiene_alcanzable`).

## Sigue abierto

- Reserva del control E2: estas semillas coinciden con Windows, pero no se han comprobado los 300 registros de referencia.
- Sin autorizar: series N=300, activación en producción, commit y push.
