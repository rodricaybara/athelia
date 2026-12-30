# I-2 — Informe: un actor no apto no ejecuta acciones de combate

**Fecha:** 2026-12-29
**Spec:** `docs/integridad_i2_fase1_spec.md` (versión 2, aprobada)
**Base:** `5a37a29`
**Commits:** `8888989` (spec de Fase 1) y `5ff1d24` (cambio y prueba)
**Estado:** **cerrada** (2026-12-30): implementado, probado en Linux y validado en Windows y en partida.

## Comprobaciones previas

- **`_can_act_now`:** un solo uso (`_on_ai_turn_closed`).
- **Pruebas contradictorias:** no se encontró ninguna que espere que un actor no apto ejecute una acción.

## Cambio

Solo `core/combat/combat_system.gd` (14 líneas añadidas, 1 modificada):

- En `_on_execute_combat_action`, antes del aturdimiento, el actor sin PV, caído o huido recibe `combat_action_failed` con `ACTOR_CANNOT_ACT`.
- `_can_act_now` incluye `_fallen` y es la única definición de actor apto.

Prueba nueva: `test/ia_i2_test.gd` y `ia_i2_test.tscn` (casos 1 a 10b de la spec).

## Resultados (Godot 4.8 oficial, Linux arm64)

| Ejecución | Resultado |
|---|---|
| `ia_i2` con el cambio | 242 OK, 0 fallos |
| `ia_i2` sin el cambio (control) | 119 OK, 123 fallos: la prueba detecta el defecto |
| 44 escenas `ia*` antes del cambio | 0 fallos, 0 errores de script |
| 45 escenas `ia*` después | 0 fallos, 0 errores de script |
| 3 de integridad y spikes 28 y 29, antes y después | 0 fallos |

`ACTOR_CANNOT_ACT` solo aparece en el log de `ia_i2`: ninguna otra prueba llega a disparar el rechazo.

No se ejecutaron series de combates (la spec no las pide).

## Sin cambios

Defender y Huir, movimiento, objetos, pertenencia, turno, `GameLoop`, IA y reglas de alcance. C-04 y D-03 siguen abiertos. Un actor con 0 PV puestos a mano, sin caída, todavía puede moverse.

## Validación (2026-12-30, Fernando, Windows)

- `.\test\run_ia_tests.ps1`: todas las escenas en verde y sin errores de script; `ia_i2` 242 OK.
- Un combate con seis enemigos y compañera (victoria, con una huida enemiga): ninguna línea con `ACTOR_CANNOT_ACT` en Output y sin errores según Fernando.
