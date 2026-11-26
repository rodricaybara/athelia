# Athelia — IA-2a: evaluador de acciones (informe de cierre)

**Fecha:** 2026-11-26 · **Spec:** `docs/ia_combate_ia2_spec.md` (subfase 2a) y `docs/ia_combate_spec_v1_7_1.md` §5, §11.3, §12
**Estado:** cerrada y validada. `AI_VERSION` sigue en 0.2.0 (el evaluador no se ejecuta en combate).

## Qué se hizo

| Fichero | Cambio |
|---|---|
| `core/ai/combat_ai.gd` (nuevo) | `CombatAI`: `evaluate()`, `pick()`, `decide()`, `resolve_reference_damage()`, avisos una vez por proceso |
| `core/ai/target_picker.gd` | `pick(…, attack_action_id := "", fallback_draw := true)`; sin cambio de comportamiento por defecto |
| `data/ai/ai_scales.json` | `threat_level_value` y `vulnerability` (cambia `config_hash`) |
| `core/ai/ai_scales.gd` | Valida `reference_damage_default`, `threat_level_value` y `vulnerability` |
| `test/ia2a_test.gd` / `.tscn` (nuevo) | 63 comprobaciones (bloques A–F) |
| `test/ia0c_test.gd` | Aserción obsoleta desde IA-1c corregida |

## Fase 0: lo que la spec no decía

- No había conflicto con el nombre `CombatAI`.
- Las skills `SELF` salen con `target_ids` vacío, acierto 1,0 y daño 0; `costs` es `{recurso: cantidad}`.
- El snapshot trae de sí mismo `hp_ratio`, vida y estamina actuales y las candidatas.
- La clave de escala se llama `reference_damage_default`.
- `validate()` admite `ally_in_danger`: el evaluador la ignora.
- `TargetPicker` consumía RNG también al sortear sin preferido: de ahí `fallback_draw`.
- `recover` (enemigo y Mira) **no cuesta nada**; `defend` 10, `heavy_attack` 15; cooldowns 2, 3 y 2.
- «Derribado» no existe; un `incapacitated` nunca es objetivo; `damage_reduction` es visible pero no debilita.

## Decisiones

Las 8 de la spec se cerraron con las recomendaciones (división 2a/2b, pesos de §4.2, referencia de daño global, armadura temporal en 2b, `decision` completo y consola en 2b, sin candidatas → pasar turno, 0.3.0 al cerrar 2b). En 2a ningún `.tres` de perfil recibe pesos.

## Datos reales (sonda, combate de seis enemigos)

| Actor | `basic_attack` (daño esperado) | `heavy_attack` | `SELF` |
|---|---|---|---|
| Lobo (50 PV, 35 EN) | 0,50 | 0,62 (`costly`) | `recover`, efecto 0 |
| Guerrero (60 PV, 45 EN) | 0,55 | 0,74 | `defend`, efecto 20,2 |

Jugador y Mira: armadura 12, amenaza alta, sanos y sin condiciones.

## Resultado del evaluador con los pesos de §4.2 (bloque F)

| Actor | Puntuaciones | Elegibles |
|---|---|---|
| Guerrero (preferido: jugador) | básico jugador 12,55 · pesado jugador 11,74 · básico Mira 4,55 · defender 4,33 · pesado Mira 3,74 | básico 53,6 % · pesado 46,4 % |
| Lobo (flexibilidad 15) | 4,60 · 4,31 · 0,60 · 0,31 · `recover` 0,00 | casi uniforme: 23,9 · 23,5 · 18,0 · 17,5 · 17,1 % |

- Con armadura 12, `expected_damage` normaliza a 0,05–0,07 frente a la referencia 10 y casi no pesa; la utilidad de `defend` satura a 1,0.
- Amenaza y vulnerabilidad no discriminan entre jugador y Mira.
- Se mantiene `reference_damage = 10`: no se ajusta a una armadura provisional.

## Validación

| Prueba | Resultado |
|---|---|
| `ia2a_test` | 63 OK, 0 fallos; 4 advertencias `[CombatAI]` provocadas; reparto 54,7 / 36,1 / 9,1 / 0 % |
| `ia1c_test` | 71 OK, 0 fallos |
| `ia0c_test` | 67 OK, 0 fallos tras la corrección |
| Combate real (seis enemigos con Mira) | Victoria; enemigos solo con `basic_attack`, sin líneas `[CombatAI]`, telemetría abierta y cerrada |
| Sonda `TEMPORAL IA-2` | Retirada; la marca solo aparece como texto en el contrato de `ia2a_test` |

**Incidencia:** `ia0c_test` fallaba en «el enemigo cierra su turno con `{skipped, actor}`». Desde IA-1c `Combat` no cierra el turno ante `INVALID_TARGET`; la prueba no se había vuelto a ejecutar. Ahora comprueba que `Combat` no emite el cierre.

## Pendiente para IA-2b

1. Pesos en los cuatro `.tres` y verificación por el log de carga.
2. `EnemyAI` y su `redecider` usan `decide()`; en un reintento se conserva el preferido mientras siga siendo válido (`decide()` aún no admite recibirlo).
3. Flexibilidad 15 de `beast` frente a una dispersión de puntuaciones de unos 4,6.
4. `recover` con efecto 0: sigue siendo candidata y recibe `survival_bonus`.
5. Pruebas que romperán: `ia1a_test` (`soldier.weights.is_empty()`) e `ia1c_test` (`AI_VERSION == "0.2.0"`).
6. `decision` completo, `CombatAI.verbose` (no implementado), `docs/ai_changelog.md` 0.3.0 e `ia2b_test`.
