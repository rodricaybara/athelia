# Athelia — M-2D.2: desempate del planificador por objetivo alcanzable (especificación)

Fecha: 2026-12-27. Base: `d32a245`. Estado: **revisada tras la primera revisión, pendiente de aprobación**. Este documento no implementa nada.

## 1. Problema

Medido en M-2D.1 (`docs/movimiento_m2d1_informe.md`): los 10 997 turnos P son empates de distancia Chebyshev entre la compañera y el protagonista. `CombatMovementPlanner.plan` elige por id menor (`companion_mira`), no llega a atacarla con el presupuesto y sí podía llegar al protagonista.

Pregunta de M-2D.2: si el desempate tiene en cuenta a quién se puede llegar a atacar, ¿cómo cambian los ataques enemigos, el reparto del daño y las victorias, y cambia ese efecto cuando además se exige alcance a los enemigos?

## 2. Regla

Solo cambia la elección del objetivo, y solo si se cumplen todas:

1. el interruptor está activo para el bando del actor;
2. la distancia mínima a un oponente es **mayor** que `max(ranges)`. Si es menor o igual, el actor no se mueve (regla 1 actual, sin cambios);
3. no hay `target_override` válido (las órdenes de la compañera mandan);
4. el presupuesto es mayor que 0 y hay **dos o más** oponentes a la distancia mínima.

Entre esos empatados, por orden de id, se elige el **primero que tenga alguna casilla alcanzable a `<= max(ranges)`**. Si ninguno la tiene, el de menor id, como ahora.

Con presupuesto 0 la regla no se evalúa: se conserva el resultado actual (`no_budget`, sin moverse, objetivo el de menor id entre los más cercanos).

«Alcanzable» usa el mismo `board.reachable(actor, budget)`, la misma distancia y el mismo `max(ranges)` que la elección de destino. La regla y el destino comparten el cálculo dentro de `plan()`, no son dos búsquedas escritas por separado.

No cambian: la distancia como primer criterio, la elección de casilla, el movimiento cuando no se llega, ni el evaluador. Un oponente más lejano nunca se prefiere a uno más cercano.

## 3. Alcance del cambio (Fase 0)

Comprobado por lectura del código:

- El planificador lo llaman `core/ai/ai_decision_runner.gd` (enemigos y compañeros), **`test/tools/sim_player.gd`** (política `advance` del protagonista simulado) y la réplica de `combat_turn_trace.gd`.
- Por eso la regla **no puede ser el comportamiento por defecto de `plan()`**: cambiaría también al protagonista simulado y las series dejarían de ser comparables.
- El alcance exigido no interviene en el planificador. La regla también cambia el movimiento enemigo **con la configuración de producción (E2)**.
- `test/iam2a_test.gd` fija «a igual distancia, menor id». Sigue siendo válido con el interruptor apagado.

## 4. Diseño

| Fichero | Cambio |
|---|---|
| `core/combat/combat_movement_planner.gd` | Parámetro final opcional `prefer_reachable: bool = false`. Si la regla se evalúa, el resultado añade `tie` = `{tied, reachable, chosen}`; si no, el diccionario es el actual. Sigue puro |
| `core/combat/combat_movement_rules.gd` | Clave opcional `tie_reachable_for` (roles `enemy`, `companion`); ausente = `[]` |
| `data/combat/movement_rules.json` | `"tie_reachable_for": []` (producción apagada) |
| `core/combat/combat_system.gd` | Variable del interruptor y consulta pública `is_tie_reachable_enabled(entity_id)` |
| `core/ai/ai_decision_runner.gd` | Pasa la consulta solo a la llamada a `plan()`. El planificador inyectado en tests conserva sus 5 argumentos (y por tanto no aplica la regla) |
| `core/ai/combat_telemetry_header.gd` | `rules.movement.tie_reachable_for` **solo si no está vacío**, para no alterar los logs ni el `config_hash` actuales |
| `test/tools/combat_sim_runner.gd` | `--plan-tie-reachable=enemy[,companion]`, solo para la serie, restaurado al terminar |
| `test/tools/combat_turn_trace.gd` | La réplica usa el mismo parámetro y registra la intervención (§4.1). Modo nuevo `--turn-trace=tie` |
| `test/iam2d2_test.gd` y `.tscn` | Nuevos |

Es la primera fase de M-2D que toca `core/` y `data/`: necesita autorización expresa.

**Identidad de la configuración.** `config_hash` sale de `build_config()` → `build_rules()`, que enumera las claves una a una y no lee el JSON (comprobado por lectura). Con la lista vacía no se añade la clave, así que el hash no debe cambiar; con ella activa, la cabecera registra los roles y el hash cambia. Ambas cosas se comprueban por ejecución (§7).

### 4.1 Registro de cada intervención

La regla **interviene** cuando se cumplen las cuatro condiciones de §2; **cambia la elección** cuando el elegido no es el de menor id. Para cada intervención la traza guarda:

- oponentes empatados, cuáles tienen casilla de ataque alcanzable y cuál se elige;
- destino de la réplica, movimiento observado y casilla final;
- distancia desde la casilla final al elegido y si permite atacarlo (`<= max(ranges)`, con las ofensivas utilizables en ese momento).

E2+T no puede usar las categorías A–P–D, porque sin alcance exigido a los enemigos no significan lo mismo. `--turn-trace=tie` guarda solo estos registros, sin categorías.

## 5. Series

N=300, semilla base 1000, `advance`, `--ai-movement=enemy,companion`, grupos `all`, `chain` y `nopot`. Tratamiento: `--plan-tie-reachable=enemy`.

| Tratamiento | Alcance exigido | Control ya medido |
|---|---|---|
| E2+T (producción más regla) | protagonista | `m2c1b_E2_advance_*` |
| PE+T | protagonista y enemigos | `m2d1_PE_advance_*` |
| E3+T | todos | `m2d1_E3_advance_*` |

Son 9 series nuevas. PE+T y E3+T llevan `--turn-trace=on`; E2+T, `--turn-trace=tie`. El interruptor para `companion` no se mide en esta fase.

Se ejecutan en Linux. Los controles son los ficheros ya existentes (E2 y E3 de Windows, `m2c1b`; PE de `m2d0`, que M-2D.1 reprodujo registro a registro) y no se repiten. M-2D.1 no comprobó E2 en Linux: se comprueba en el paso 2 con pocas semillas.

## 6. Qué se mide

- **Victorias:** diferencia emparejada por escenario e índice (en cadenas, la cadena entera), con error estándar, como en M-2D.0.
  - Efecto de la regla: E2+T − E2, PE+T − PE, E3+T − E3.
  - Efecto de exigir alcance con la regla puesta: PE+T − E2+T y E3+T − E2+T, junto a PE − E2 y E3 − E2.
- **Ataques enemigos por turno**, desde los eventos, en las tres configuraciones.
- **Interacción**, para victorias y para ataques por turno:
  - `I_PE = (PE+T − PE) − (E2+T − E2)`: ¿cambia el efecto de la regla al exigir alcance a los enemigos? Es la principal.
  - `I_E3 = (E3+T − E3) − (E2+T − E2)`: secundaria, porque E3 exige además alcance a la compañera.
- **Reparto A, B, L, P, D** en PE y E3, con y sin regla.
- **Reparto del daño** entre protagonista y compañera, y rondas por combate.

**Criterios, fijados antes de ver datos:**

- *Controles de la regla, no resultados:*
  - 0 turnos P con un oponente atacable empatado a la distancia mínima (consecuencia de la definición);
  - en toda intervención con algún empatado alcanzable, el actor termina en una casilla desde la que puede atacar al elegido. Las excepciones se cuentan por motivo (movimiento rechazado, actor caído o huido en el camino, cambio de estado) y cualquiera sin explicación invalida la serie;
  - 0 diferencias entre la réplica del planificador y el movimiento observado.
- No se expresará ningún porcentaje de la subida de victorias como «causado» por P: los combates divergen y los efectos interactúan. Se informan las diferencias y las interacciones con su error estándar.
- Si quedan P sin empate, se cuentan y se describen. No se amplía la regla en esta fase.
- Una diferencia de victorias de **7 puntos o más** en `chain` o `nopot` se trata como cambio de equilibrio: lo decides tú antes de plantear activarla.
- Activar la regla en producción es una decisión aparte. Este informe no la activa.

## 7. Validación

1. **Tests del planificador:** empate con el id menor inalcanzable y el mayor alcanzable (con y sin interruptor); ambos alcanzables; ninguno; tres empatados; oponente más lejano alcanzable (no se elige); presupuesto 0; distancia igual al alcance y menor; `target_override`; orden de la lista indiferente; tablero sin modificar; cuando se elige un alcanzable, el destino está a alcance de él.
2. **Interruptor apagado**, en pocas semillas y para E2, PE y E3: eventos iguales a los de `d32a245`, quitando solo los campos volátiles de M-2D.1 y el commit de la cabecera; **`config_hash` idéntico**; `runs.jsonl` igual a los registros de control de esas semillas.
3. **Interruptor activo:** la cabecera registra `tie_reachable_for` con sus roles y el `config_hash` es distinto.
4. **Aislamiento por rol:** con el **mismo estado y las mismas entradas**, activar `enemy` no altera el plan que reciben la compañera ni el protagonista simulado. No se exige que sus partidas completas sean iguales.
5. **Planificador inyectado:** los tests existentes pasan sin cambios, y uno nuevo comprueba que con el interruptor activo se le sigue llamando con 5 argumentos.
6. **Traza:** réplica igual al movimiento; comprobación de la casilla final de §4.1; invariantes de M-2D.1; modo `tie` sin efecto sobre eventos ni `runs.jsonl`.
7. Batería `ia*` completa.

## 8. Límites

- El desempate solo mira el turno actual; no planifica rodeos ni resuelve los turnos L.
- Con la regla, los combates divergen desde el primer movimiento distinto: las diferencias de victorias incluyen todo lo que ocurre después.
- Desplazará ataques hacia el protagonista, con efecto desconocido sobre las victorias.
- Un solo compañero y sus ids actuales; alcances efectivos 1; sin partida real.

## 9. Pasos, cada uno con revisión

1. Aprobación de esta spec.
2. Implementación, tests y control de identidad en pocas semillas. Sin push y sin activar la regla en producción. Tú validas en Windows y haces el commit.
3. Revisión de esos resultados. Después, y con autorización aparte, las 9 series.
4. Informe `docs/movimiento_m2d2_informe.md`.
