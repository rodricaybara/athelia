# Athelia — I-1, Fase 1: el núcleo exige que el objetivo sea un adversario (especificación)

Fecha: 2026-12-29. Estado: **versión 3 (caso 12 aclarado tras la revisión de ChatGPT); pendiente de revisión y de autorización. No autoriza ningún cambio de código ni de pruebas.**
Base: `docs/integridad_i1_fase0_informe.md` (conclusión (b), aceptada en la revisión de ChatGPT).

## 1. Objetivo

Que una petición directa contra un combatiente del propio bando, o contra uno mismo, se rechace en `CombatSystem` antes de cualquier coste o efecto propio de la acción (estamina, foco, consumibles, cooldown, buffs de tirada, daño y efectos), aunque hoy ninguna vía normal la genere.

**Excepción expresa:** aturdimiento y desarme se procesan antes de validar el objetivo y conservan su comportamiento. Un actor aturdido o desarmado puede gastar el turno o el estado sin que el bando llegue a comprobarse.

**Fuera de alcance:** C-01 a C-05 y D-01 a D-03 de la auditoría; `_is_valid_target()`, `_get_opponents()`, `get_candidates()`, `estimate_damage()`; unificar la lógica de bandos; IA, interfaz, datos, equilibrio y movimiento.

## 2. Contrato

| `target_type` | Objetivo seleccionado | Impactos |
|---|---|---|
| `SINGLE_ENEMY` | Debe ser un adversario válido | El seleccionado |
| `MULTI_ENEMY`, `AREA` | Debe ser un adversario válido | Como hoy: lista construida con los adversarios |
| `SELF` | Se ignora el recibido | El actor, como hoy |

**Adversario válido** = objetivo legal (`_is_valid_target`), actor y objetivo con bando válido, y bandos distintos.

**Bando válido** = identificador no vacío, registrado en `Resources` y, en combate, presente en `participants` o miembro del grupo. No incluye la vida ni la huida del **actor**: hoy el núcleo no las comprueba al ejecutar y cambiarlo queda fuera de I-1 (se anota como pendiente en el cierre).

Bandos (comprobado por lectura): solo hay dos. `get_side()` devuelve aliado (protagonista y miembros de `Party`, incapacitados incluidos) o enemigo, a partir de `_is_ally()`. No se ha encontrado ningún neutral ni otra categoría en `core/`. Si algún día aparece una, este contrato se revisa en el helper.

## 3. Cambio en `core/combat/combat_system.gd`

Un helper privado y una comprobación en `_on_execute_combat_action`, justo después del bloque de `_is_valid_target` (≈ línea 332) y antes de arma, alcance y `Skills.request_use`:

```gdscript
## ¿Puede clasificarse en un bando para esta acción? No basta con que la entidad exista:
## en combate debe estar en participants o ser del grupo. No mira vida ni huida.
func _has_side(entity_id: String) -> bool:
	if entity_id.is_empty() or not Resources.has_entity(entity_id):
		return false
	return not GameLoop.is_in_combat() or GameLoop.participants.has(entity_id) or _is_ally(entity_id)


func _is_adversary(actor_id: String, target_id: String) -> bool:
	if not _has_side(actor_id) or not _has_side(target_id):
		return false
	return get_side(actor_id) != get_side(target_id)
```

`get_side()` devuelve «enemigo» para cualquier identificador que no sea del grupo; `_has_side()` evita que un identificador inválido cuente como adversario.

- Si la habilidad no es `SELF` y `not _is_adversary(actor, target)`: emitir `combat_action_failed` con `INVALID_TARGET`, con la misma copia local de `_current_request_id` que usa el bloque contiguo, y una línea de log propia («objetivo no adversario»).
- Uno mismo queda cubierto: comparte bando.
- No se crea un motivo nuevo: `GameLoop` ya devuelve la selección al jugador y la IA ya trata `INVALID_TARGET` como `STALE`.
- Se actualiza el comentario del bloque para que mencione el bando.
- En 1b no se limpia ningún otro comentario, no se refactorizan validaciones y no se toca la lógica de objetivos de área.

## 4. Pruebas (antes que el cambio)

### 4.1 Prueba nueva: `test/ia_i1_test.gd` y `.tscn`

El nombre empieza por `ia` para que la recoja `run_ia_tests.ps1` (43 → 44 escenas). Con tablero, alcance exigido y objetivos **a tiro**, para que ningún rechazo pueda deberse a `OUT_OF_RANGE`.

| # | Caso | Esperado |
|---|---|---|
| 1 | Protagonista → enemigo | Se ejecuta (control) |
| 2 | Protagonista → Mira | `INVALID_TARGET` |
| 3 | Protagonista → sí mismo | `INVALID_TARGET` |
| 4 | Mira → protagonista | `INVALID_TARGET` |
| 5 | Mira → sí misma, con un ataque | `INVALID_TARGET` |
| 6 | Enemigo → otro enemigo | `INVALID_TARGET` |
| 7 | Enemigo → sí mismo, con un ataque | `INVALID_TARGET` |
| 8 | Barrido con Mira seleccionada y enemigos a tiro | `INVALID_TARGET`, sin impactos |
| 9 | Lanzar piedra con Mira seleccionada y enemigos a tiro | `INVALID_TARGET`, sin impactos |
| 10 | Barrido y Lanzar piedra con un enemigo seleccionado | Se ejecutan; ningún impacto en aliados |
| 11 | Habilidad `SELF` con un aliado como objetivo | Se aplica al actor |
| 12a | `_is_adversary` con identificador vacío, como actor y como objetivo | `false` |
| 12b | Igual, con identificador no registrado | `false` |
| 12c | Enemigo registrado y fuera de `participants`, frente al protagonista, en los dos sentidos | `false` |
| 12d | Miembro del grupo fuera de `participants`, frente a un enemigo participante, en los dos sentidos | `true` |

Los casos 12a a 12d se ejecutan en combate, llaman al helper y antes comprueban `Combat.has_method("_is_adversary")`, para que en 1a salga como fallo y no como error de script. Los actores de los casos 2 a 9 no están aturdidos ni desarmados.

En cada rechazo (casos 2 a 9) se comprueba: **exactamente un** `combat_action_failed`, con el actor, `INVALID_TARGET` y el `request_id` de la petición; sin `combat_action_executed`; vida y estados del objetivo y de los demás sin cambios; estamina (y foco, si la entidad lo tiene) sin cambios; sin cooldown; `precision_up` y `guaranteed_hit` sin consumir.

Contra el código actual, los casos 2 a 9 y 12a a 12d deben **fallar**. Si alguno pasa, la prueba no está midiendo lo que dice.

### 4.2 Reconstrucción de `test/ia0c_test.gd`

Hoy `ia0c_attacker` y `ia0c_t1…t3` son del mismo bando. No basta con cambiar expectativas:

| Parte | Problema con la regla nueva | Reconstrucción |
|---|---|---|
| B, estimación frente a media real (ligero, pesado, barrido) | El daño real sería 0 | El objetivo principal pasa a ser el protagonista, adversario del atacante, con `BIG_HP` |
| D, daño antes y después de Defender | Pasaría con 0 frente a 0 sin probar nada | Ataca el protagonista; restaurar su valor de habilidad antes de cada medida, porque los aliados progresan al atacar; exigir `before > 0` |
| Línea 517, «enemigo contra objetivo caído» | La regla de bando enmascararía la comprobación de huido | El enemigo ataca al protagonista con 0 PV (adversario no legal); restaurar después |
| Línea 510, «atacar a un FLED» | Ninguno: ya son bandos opuestos | Sin cambios |

**Progresión en la parte D (comprobado por lectura):** al atacar un aliado progresa la habilidad que se tira y, con un acierto, también la de arma de la técnica (`weapon_skill_id`). Se restauran las dos antes de cada medida, junto con salud, estamina, cooldown y buffs. En 1a se comprueba que las dos medidas parten del mismo estado; si algún otro estado cambia con los ataques y no se puede restaurar, se para y se informa.

La versión reconstruida debe dar **0 fallos también con el código actual**. Así se separa el cambio de la prueba del cambio de regla. Si el recuento (hoy 67) varía, se documenta.

## 5. Orden de trabajo y paradas

1. **1a, solo `test/`:** reconstruir `ia0c` (verde con el código actual) y escribir `ia_i1` (casos 2 a 9 y 12a a 12d en rojo). Parada.
2. **1b, `core/`:** el cambio de §3. Todo en verde. Parada.
3. **1c, identidad y cierre:** series, informe y documentación.

## 6. Criterios de aceptación

- Batería completa (`run_ia_tests.ps1`): 44 escenas, «0 fallos» y «errores de script: 0». En Windows la ejecuta Fernando.
- **Identidad:** series `all`, `chain` y `nopot` (`advance`, semilla 1000, N = 300) antes y después, en la misma máquina, con el mismo Godot y el árbol limpio. Se comparan `runs.jsonl` y los `combat_*.jsonl` evento a evento, excluyendo identificadores, tiempos, nombres de log y commit: **0 diferencias**. Se comprueba que la comparación detecta una alteración deliberada **en `runs.jsonl`** y, por separado, **otra en un evento de `combat_*.jsonl`**. `combat_compare` solo no basta.
- La base de la comparación debe coincidir con la referencia vigente (`m2d4_prod_advance_*`: 1454/1500, 159/300 y 40/300). Si no coincide, se para y se explica antes de seguir.
- **En partida:** un combate con Mira, usando ataque, Barrido y Lanzar piedra. Output sin ninguna línea «objetivo no adversario» y Depurador → Errores sin novedades. Clic sobre Mira con un ataque: como hoy, no la selecciona.

## 7. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Alguna vía legítima ataca a su propio bando | Fase 0 no encontró ninguna; las series y la partida lo confirman |
| R2 | Las pruebas pasan sin probar nada | Casos 2 a 9 y 12a a 12d en rojo antes del cambio; `before > 0` en `ia0c` |
| R3 | Una habilidad futura de apoyo a aliados chocará con la regla | Usará un `target_type` propio con su contrato; no se anticipa aquí |
| R4 | El aturdimiento se gasta en una petición que luego se rechaza | Excepción declarada en §1; ver D4 |

## 8. Decisiones propuestas (Fernando puede vetarlas)

| # | Decisión |
|---|---|
| D1 | La regla se aplica al objetivo seleccionado en `SINGLE_ENEMY`, `MULTI_ENEMY` y `AREA` |
| D2 | La comprobación va fuera de `_is_valid_target()` |
| D3 | Se reutiliza `INVALID_TARGET` |
| D4 | No se cambia el orden: aturdimiento y desarme se evalúan antes que el objetivo (excepción de §1) |
| D5 | Sin fuego amigo ni daño propio: si se quisieran, serían una decisión de diseño aparte |
| D6 | El `push` lo hace Fernando |
