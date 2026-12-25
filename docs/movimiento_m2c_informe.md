# Athelia — M-2C: informe de cierre

Fecha: 2026-12-25. **Estado: aprobado por Fernando el 2026-12-25; documentación general aplicada y batería en verde en Linux y Windows. Cerrado en `9e3b2e1`, con `push` hecho.** Spec: `docs/movimiento_m2c_spec.md` (compuerta, §9) y `docs/movimiento_m2c4_spec.md`.

## 1. Qué se hizo

| Paso | Resultado | Informe |
|---|---|---|
| M-2C.0 | Auditoría antes de medir | `docs/movimiento_m2c0_informe.md` |
| M-2C.1a | Herramientas de medición | `docs/movimiento_m2c1a_informe.md` |
| M-2C.1b | Series N = 300 | `docs/movimiento_m2c1b_informe.md` |
| M-2C.2 y 2a | Decisión y extracción; A3 pospuesto | `docs/movimiento_m2c_medidas.md`, `docs/movimiento_m2c2a_informe.md` |
| A1a, A1b | Movimiento de enemigos y compañeros activado | `docs/movimiento_m2c_a1_informe.md` |
| A2 | Alcance exigido al protagonista | `docs/movimiento_m2c_a2_informe.md` |
| M-2C.4 | Líneas base y cierre | `docs/movimiento_m2c_lineas_base.md` |

## 2. Estado de producción que queda congelado

| Regla | Estado |
|---|---|
| Movimiento | activo: protagonista, enemigos y compañeros (`ai_movement_for: ["enemy","companion"]`) |
| Alcance | exigido solo al protagonista (`enforced_for: ["player"]`) |
| A3 | pospuesto |
| A4 | no previsto |

## 3. Líneas base

Commit `91fa30ca7c3b1cd8fa9745b6428e84d15b8f23c9`, Godot `4.8.stable.official.6b1d9928d` (Linux), árbol limpio antes y después. Interruptores efectivos: los de §2. `config_hash` `c9e979cb0899a7c5d507b1e6e601299de914d97e499cd405ec55cdfdb7255a08`. Semilla 1000, N = 300, `advance`, muestreo activado.

| Serie | Victorias | Rondas medias | Combates |
|---|---|---|---|
| `m2c4_prod_advance_all` | 1429 de 1500 combates | 11,68 por combate | 1500 |
| `m2c4_prod_advance_chain` | 141 de 300 cadenas | 26,62 por cadena | 581 |
| `m2c4_prod_advance_nopot` | 12 de 300 cadenas | 19,07 por cadena | 581 |

Sin diferencias mecánicas con E2 `advance` de M-2C.1b (2662 combates). E0: 1437 de 1500. Las diez primeras cadenas coinciden con E2 (1 victoria, 9 derrotas). Detalle y excepciones de metadatos en `docs/movimiento_m2c_lineas_base.md`.

## 4. Batería de cierre

| Entorno | Resultado |
|---|---|
| Linux, `91fa30c`, 2026-12-25 | 39 escenas de IA y 3 de integridad: 0 fallos, 0 errores de script, árbol limpio. `iam2r_continuations` 32 OK |
| Windows (Fernando), 2026-12-25 | 39 escenas de IA y 3 de integridad: 0 fallos, 0 errores de script en las de IA. Integridad: 10, 22 y 5 correctas. `iam2r_continuations` 32 OK: la intermitencia conocida no apareció |

## 5. Pruebas que dependen de los interruptores

Ninguna está rota con la configuración activa.

| Prueba | Interruptor | Estado y motivo | Cobertura con la configuración activa |
|---|---|---|---|
| `iam1b_arena_test` | alcance | Compatible por aislamiento: prueba movimiento | `iam2c_a2_test` |
| `iam1b_combat_test` | alcance y movimiento de IA | Compatible por aislamiento | `iam2c_a2_test`, `iam2a_combat_test` |
| `iam1c_arena_test` | alcance | Compatible por aislamiento: conducta sin exigencia | `iam2c_a2_test` |
| `test_spike29_tecnicas` (fuera de la batería) | alcance | Compatible por aislamiento: daño de técnicas | `iam2c_a2_test` (Barrido, Lanzar piedra) |
| `iam1c_test` | alcance | Comprueba el dato de producción | ella misma |
| `iam2a_combat_test` | movimiento de IA | Comprueba producción; la telemetría fija sus valores | ella misma |
| `iam2b_combat_test` | ambos | Comprueba producción; `NOT_ENABLED` aislado | ella misma |
| `iam2c_a2_test` | ambos | Comprueba producción | ella misma |

Otras pruebas fijan sus propios roles. El aislamiento no se ha revisado sección por sección; `test_spike29_tecnicas` se ha ejecutado aparte en Linux: 112 OK, 0 fallos.

## 6. Decisiones

- **D1:** M-2C se cierra con A3 pospuesto y A4 no previsto. A3 sería una fase nueva con su propia spec.
- **D2:** las comprobaciones en partida que faltan quedan para próximas partidas; no bloquean.
- **D3:** el `push` lo hace Fernando.

## 7. Pendientes (registrados, sin corregir)

- **A3:** requiere decisión expresa.
- **`no_targets`:** ambigüedad del motivo (¿sin objetivos válidos, o también objetivos sin recursos?). No se afirma que sea falta de stamina.
- **Barrido:** la descripción dice «adyacentes»; el código solo comprueba el alcance del atacante. `max_targets: 2`.
- **Emboscada:** perder el Defender por aturdimiento es coherente con las reglas; es una cuestión de experiencia de juego.
- **`iam2r_continuations`:** libera una retención con un temporizador de 0,1 s y exige al menos 80 ms de reloj real. Un fallo registrado (70 ms), en la batería completa de Windows de M-2C.2a; repetida sola, pasó. Causa probable sin verificar: el temporizador avanza por fotogramas y la medida usa el reloj real.
- **En partida:** compañero con arma a distancia, Lanzar piedra, ausencia del aviso «todavía no limita».
- **Aceptado:** pasividad de `hold` y `none` con alcance exigido; selección automática de objetivo y asimetría con enemigos y compañeros.
- **Sin datos:** órdenes `protect` de Mira.
