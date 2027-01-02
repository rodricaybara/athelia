# Athelia — M-2D.4 (A3b): alcance exigido a la compañera (informe de cierre)

Fecha: 2026-12-29. Estado: **cerrada**, con la validación en partida **parcial** (§6). Spec: `docs/movimiento_m2d4_spec.md` (v3). Partida de código: `a7e90b9`.

## 1. Qué cambió

Una línea de datos: `data/combat/range_rules.json` pasa a `"enforced_for": ["player","enemy","companion"]`. El alcance significa ahora lo mismo para los tres roles. Sin cambios en `core/`, `ui/` ni la IA.

| Commit | Contenido |
|---|---|
| `f354a05` (A) | Solo pruebas: `iam2d4_test` (65 comprobaciones); `iam1c_test`, `iam2b_combat_test` e `iam2c_a2_test` dejan de exigir que `companion` esté excluida |
| `b67ec73` (B) | La línea del JSON. Revertirlo restablece PE |

## 2. Qué se vio en la Fase 0

- `companion` estaba soportada igual que `enemy` (rechazo de la acción, candidatas y conjunto de impactos): no hacía falta tocar código.
- Las órdenes actúan al puntuar **candidatas**, que ya llegan filtradas por alcance. Si el objetivo preferido está lejos, la orden se aplica sobre los alcanzables; `protect` deja de aplicarse (`attacker_not_valid`). Sin nadie a alcance, Mira elige entre sus acciones no ofensivas.
- El runner no pasa `target_override` al planificador: las órdenes no influyen en a quién se acerca.
- El aviso «todavía no limita» depende solo del protagonista.

## 3. Comprobaciones

| Comprobación | Dónde | Resultado |
|---|---|---|
| Batería antes de cambiar nada | Linux | 42 de IA y 3 de integridad, 0 fallos |
| Batería tras A y tras B | Linux | 43 y 3, 0 fallos, 0 errores de script |
| `run_ia_tests.ps1` tras A y tras B | Windows | 43 escenas, 0 fallos, 0 errores de script (las 3 de integridad no están en el script) |
| Reversibilidad: commit A frente a `m2d3_prod_advance_*` | Linux | 0 combates distintos (1465/1500, 168/300, 54/300) |
| Identidad con E3: commit A (roles por argumento) frente a `m2c1b_E3_advance_*` | Linux | 0 combates distintos |
| Producción tras B (sin argumentos) frente a E3 | Linux | 0 combates distintos; `config_hash` `acf781ca52f0…` |
| Líneas base `m2d4_prod_advance_*` (sin argumentos de roles, con traza) | Linux | idénticas a la producción tras B; 0 cortados, 0 invariantes rotas, sin `git_dirty`, 0 errores de script |
| Robustez `none` y `hold` (N = 100) | Linux | 1400 combates, 0 cortados, 0 invariantes rotas, 0 errores de script |

**Discrepancia con la spec (§2 y §4.3):** la referencia de E3 son las series `m2c1b_E3_*`, no `m2d0_*`. La spec aprobada no se edita.

## 4. Medición frente a PE

Series de Linux, `advance`, semilla 1000, N = 300 por escenario, muestreo activado. PE es la repetición en Linux sobre el commit A. Diferencia emparejada ± error estándar.

| Grupo | Victorias % | Rondas | Daño al protagonista | Daño a Mira | Daño de Mira | Combates en que Mira cae % |
|---|---|---|---|---|---|---|
| `all` (1500) | 97,7 → 96,9 (−0,7 ± 0,6) | 11,92 → 12,45 | 23,1 → 25,9 (+2,9 ± 0,5) | 35,2 → 34,4 | 179 → 176 | 8,0 → 7,5 |
| `chain` (300 cadenas) | 56,0 → 53,0 (−3,0 ± 3,9) | 29,61 → 30,32 | 95,9 → 100,3 (+4,3 ± 2,2) | 84,0 → 82,7 | 350 → 348 | 73,7 → 76,7 |
| `nopot` (300 cadenas) | 18,0 → 13,3 (−4,7 ± 2,6) | 23,37 → 23,57 | 72,0 → 73,0 (+1,0 ± 0,5) | 73,3 → 74,2 | 313 → 312 | 89,0 → 92,0 |

| Escenario (`all`) | Victorias % | Daño al protagonista | Mira cae % |
|---|---|---|---|
| `forest_ambush` | 99,7 → 98,3 | 39,2 → 44,0 | 1,7 → 3,3 |
| `lair_alerted` | 91,3 → 91,3 | 31,6 → 31,6 | 31,0 → 27,0 |
| `lair_stealth` | 97,3 → 95,0 | 38,2 → 47,4 | 7,3 → 7,0 |
| `weak_warriors_3` | 100 → 100 | 2,7 → 3,1 | 0 → 0 |
| `wolves_3` | 100 → 100 | 3,8 → 3,6 | 0 → 0 |

Ninguna diferencia de victorias llega al umbral práctico de 7 puntos. **No se ha compensado nada.**

**Turnos enemigos** (`turns.jsonl`, `all`): A 73,8 · B 4,1 · L 8,6 · P 3,4 · D 10,1 %, sin comprobaciones de la traza fallidas. No se presenta como comparación causal con la traza de PE (Windows).

## 5. Comportamiento de Mira

Sale de los eventos `decision`, `move` y `action_result`; la clasificación por turno es una deducción sobre ellos, no un campo del log.

| Turnos propios (`all`) | PE | M-2D.4 |
|---|---|---|
| Ataca | 97,8 % | 90,9 % |
| Sin objetivo a alcance | 0 % | 6,8 % |
| Aturdida | 1,8 % | 1,7 % |
| Elige otra cosa teniendo objetivo | 0,4 % | 0,6 % |

- **Solo pierde el primer turno.** Los turnos sin objetivo son como mucho uno por combate y en todos usa `companion.defend`: en 1200 se mueve y no llega; los otros turnos sin candidatas con objetivo (300, sin movimiento) coinciden con el turno de aturdimiento de la emboscada. No hay bloqueos ni turnos sin acción.
- **Órdenes:** el simulador usa siempre `attack_weakest`. Las demás solo están cubiertas por `iam2d4_test`; su efecto en el equilibrio no está medido.
- **`lair_alerted`:** Mira no cae más que con PE (31,0 → 27,0 %, ± 3,5).
- La traza `CombatTurnTrace` cubre solo enemigos: no hay comparación causal de Mira con ella.

## 6. Partida real (Fernando, Windows)

Cuatro combates el 2026-12-29, leídos desde Output:

| Combate | Escenario | Resultado | Qué se vio |
|---|---|---|---|
| 1 | 3 guerreros y 3 lobos, sorpresa enemiga; orden `attack_weakest` | victoria, ronda 13 | Los 7 ataques de Mira fueron a objetivos de su lista de candidatas; en las rondas 2 y 3 la lista excluyó a los lejanos. Mira cayó en la ronda 8 y se levantó con 1 HP. |
| 2 | Emboscada; Mira con arco | derrota, ronda 11 | Dispara desde su posición (tiene enemigos a su alcance, 8). En la ronda 1 puede apuntar a 4 de 6. Tira al 10 % (valor base de `skill.weapon.projectile`: su definición no le da otro, ver `proyectil_p1_fase0_informe.md`): 1 acierto en 10 disparos. |
| 3 | `forest_ambush`; protagonista con arma arrojadiza | victoria, ronda 12 | Órdenes `attack_weakest` → `attack_dangerous` → `defensive`. Lanzar piedra alcanza 4, 6, 2 y 3 enemigos según la posición. `telmori_warrior_1` huye por moral. |
| 4 | `lair_alerted`, 8 enemigos; orden `attack_weakest` | escapado, ronda 16 | Huir (56 de stamina, 40 requeridos) y Defender. Lanzar piedra alcanza a 8 en la ronda 2 y a 3 en la 11. Caen 5, huyen 2 y queda 1. |

En los cuatro, sin `OUT_OF_RANGE` ni errores de script en Output. La pestaña Depurador → Errores no se ha revisado. El log no guarda posiciones: las distancias no se han verificado desde él.

**Cubierto de la spec §7:** `lair_alerted` (§7.2), compañera con arco (§7.4), Huir y Lanzar piedra (§7.5).

**Pendiente:** las órdenes `protect` y `conserve` (§7.3) y Recuperar (§7.5).

## 7. Registrado sin arreglar

- El turno de Mira sin objetivo a alcance no muestra ningún mensaje.
- El comentario desfasado de `combat_system.gd` (≈ 105) sigue.
- Las posiciones por ronda no se registran (decisión pendiente; tarea aparte, solo en el simulador y sin alterar resultados).
- La tirada narrativa de `skill.exploration.search` contra 0 % antes de la emboscada viene de los datos (`telmori_day2_approach.json`, `roll_modifier: -85`).
- Si la última acción del combate es de un enemigo, su cooldown se registra en segundos (`cooldown 0.0 s`) porque el modo combate ya está apagado. Sin efecto visto.
- El coste de Huir se fija al intentarlo: en el combate 4 siguió en 40 aunque uno de los dos enemigos huyó antes de resolverse.
- Con la orden `defensive`, Mira atacó en los 6 turnos del combate 3 pese a que en los dos últimos defender era la opción mejor puntuada (sorteo entre opciones cercanas).

## 8. Líneas base nuevas

Producción, commit `b67ec73`, Linux: `m2d4_prod_advance_{all,chain,nopot}`, con muestreo y traza.

| Grupo | Victorias | Rondas |
|---|---|---|
| `all` | 1454/1500 | 12,45 |
| `chain` | 159/300 | 30,32 |
| `nopot` | 40/300 | 23,57 |

Sustituyen a las de M-2D.3 como referencia de regresión; aquellas se conservan para la reversibilidad. Una sola semilla base.

## 9. Validación manual en partida (2027-01-02)

Fernando, Windows, editor. Completa lo que §6 dejaba pendiente.

### Observado

**Combate 1, `lair_alerted`** (4 lobos y 4 telmori; Mira con espada, 75 %): victoria en la ronda 15. Depurador → Errores vacío. En Output no aparece `SCRIPT ERROR`, `OUT_OF_RANGE`, `INVALID_TARGET` ni `ACTOR_CANNOT_ACT`.

| Orden o acción | Rondas | Resultado |
|---|---|---|
| `attack_weakest` | desde el inicio | orden inicial |
| `protect` | R2 | `sin efecto: no_attacker` |
| `protect` | R3 | con efecto: `order_bonus +8.00` sobre `telmori_1`, que había golpeado al protagonista en R2; Mira lo atacó (100 %) |
| `protect` | R4–R10 | `sin efecto: attacker_not_valid`: el último atacante del protagonista (`telmori_3` o `telmori_4`) no estaba entre las candidatas de Mira |
| `conserve` | R11–R14 | `sin efecto: no_matching_candidates`, sin errores |
| `companion.recover` | todo el combate | siempre «Descartada (sin efecto)»; no se eligió |

`telmori_4` (R11) y `telmori_1` (R13) huyen por moral; la victoria se cuenta bien.

**Combate 2** (combate de producción, escenario sin identificar; lobos y guerreros telmori): Lanzar piedra, `rolled 36 vs 48% → SUCCESS`, daño 6.0, `AREA attack hits 5 enemies`: `wolf_2`, `wolf_3` (muere), `warrior_1`, `warrior_2` y `warrior_3` (objetivo). Ningún aliado alcanzado, sin `INVALID_TARGET`, Depurador → Errores vacío. Cierra el pendiente de I-1 (impacto en área).

### Deducido o explicado, no confirmado en Output

- Que `attacker_not_valid` se debiera al alcance.
- Explicación de Fernando: Mira solo tiene ataque básico, gasta 10 de estamina y recupera 10 por ronda; su estamina no baja y `conserve` y Recuperar no tienen condición para activarse. Cubrirlos en partida exigiría un kit con acciones más caras (no lo pide nadie ahora).

### Observaciones ajenas a M-2D.4 (pendientes, sin decidir)

- Un lobo sin candidatas con `recover` disponible lo ejecuta con `+0.0 stamina` (gasta turno y cooldown); con `recover` en cooldown pasa turno (`no_candidates`).
- Tras cerrar el combate aparece `companion_mira used skill.attack.light (cooldown 0.0 s)`; sin consecuencias observadas.
- Sin valorar si un daño plano de 6.0 en área es lo previsto.
