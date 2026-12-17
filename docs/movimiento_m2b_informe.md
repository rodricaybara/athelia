# Athelia — M-2B: informe (interfaz del alcance, condiciones del movimiento de IA y simulador)

Fecha: 2026-12-17. Base: `2970078` (M-2A). Spec: `docs/movimiento_m2b_spec.md` (v4). **Estado: cerrada. Verificada en la nube y validada por Fernando el 2026-12-17 (30 pruebas en Windows y partida con interruptores encendidos y apagados).**

## 1. Resultado

El alcance ya se puede exigir sin dejar al jugador a ciegas, y el simulador sabe moverse. No se ha encendido nada: `enforced_for` y `ai_movement_for` siguen vacíos.

| Pieza | Qué hay |
|---|---|
| Telemetría | Evento `move` (IA y protagonista), sin el campo `moves`, `SCHEMA_VERSION` 3 y `version.movement_policy` fuera de `config_hash` |
| IA | Aturdido o moral `BROKEN`: no se mueve. Un turno `skipped` gasta `staggered` si el actor tiene el movimiento de IA encendido. `OUT_OF_RANGE` en `STALE_REASONS` |
| Interfaz | Línea «Movimiento» clicable, ataques apagados con `COMBAT_REASON_RANGE` cuando se exige el alcance, mensajes de `OUT_OF_RANGE` y `NO_ATTACKER_CELL` en el registro |
| Simulador | `movement_policy` `none` / `advance` / `hold`; argumentos `--movement-policy`, `--enforce-range`, `--ai-movement` |
| Pruebas | `iam2b_test` (43), `iam2b_combat_test` (55), `iam2b_arena_test` (63) |

## 2. Verificación

### Probado en la nube (Godot 4.8 stable, headless)

Sobre una copia limpia de `2970078` con los tres bloques de parches aplicados:

- `test/ia*_test.tscn`: **30 de 30 en verde, 0 errores de script.**
- `test_range_integrity` 10, `test_skill_catalog_integrity` 22, `test_movement_rules` 5: 0 fallos.

### Validado en el equipo de Fernando (2026-12-17)

- `.\test\run_ia_tests.ps1` en Windows: 30 de 30, 0 fallos, 0 errores de script.
- Partida con los interruptores apagados y encendidos, sin errores.

## 3. Compuerta

### Banco con `none` e interruptores vacíos

Mismos argumentos y semilla (1000) sobre `2970078` sin tocar y sobre la versión con M-2B. Comparación de todos los `.jsonl`, excluyendo tiempos e id de combate.

| Serie | Combates | Eventos comparados | Resultados distintos | Combates con algún evento distinto |
|---|---|---|---|---|
| `--scenario=all --n=50` | 250 | 28.397 | **0** | **0** |
| `--scenario=chain_forest_lair --n=60` | 117 | 17.374 | **0** | **0** |

Ningún evento `move`. Diferencias en `combat_start`, completas, iguales en los 367 combates:

```
combat_start.version.movement_policy  (nuevo: "none")
combat_start.version.schema_version   (2 → 3)
combat_start.version.git_dirty        (false → true: la copia de trabajo tenía cambios sin commitear)
```

`config`, `config_hash` y `scenario_hash` no cambian.

### Ejecuciones cortas con movimiento

n = 20, semilla 1000, `--enforce-range=player,enemy,companion --ai-movement=enemy,companion`. `config.rules` refleja los roles de la ejecución.

| Política | Escenario | Cortados | Eventos `move` (del protagonista) | Turnos de Defender en espera | Errores de script |
|---|---|---|---|---|---|
| `advance` | `weak_warriors_3` | 0 | 157 (57) | 20 | 0 |
| `advance` | `wolves_3` | 0 | 154 (54) | 20 | 0 |
| `hold` | `weak_warriors_3` | 0 | 100 (0) | 274 | 0 |
| `hold` | `wolves_3` | 0 | 102 (0) | 228 | 0 |

Estos dos escenarios son de tres enemigos. **En los escenarios grandes hay combates que no terminan**: ver §5.1.

## 4. Moral rota y aturdido, tal como se comportan

- **Moral `BROKEN`:** el paso de movimiento se corta antes de consultar alcances y planificador. El turno sigue con la decisión de siempre (normalmente, huir).
- **Aturdido, con reserva disponible:** no se mueve, pide su reserva, `Combat` la cancela y gasta el aturdimiento. Se mueve al turno siguiente.
- **Aturdido, con la reserva en recarga o sin reserva:** no se mueve y el turno acaba en `skipped`.

El último caso contradecía lo supuesto en la spec (§2: «se consume al intentar actuar»): un turno `skipped` no intenta ninguna acción, así que no lo consumía. Con alcance exigido y el actor lejos, un guerrero perdía dos turnos y un enemigo sin `defend` ni `recover` se quedaba aturdido y quieto para siempre. Se informó antes de corregir y Fernando eligió la opción A: el `skipped` también gasta el aturdimiento, **solo para actores con el movimiento de IA encendido** (`Combat._on_ai_turn_closed`). Con el interruptor apagado todo sigue como en M-2A, y hay prueba de ello.

## 5. Riesgos abiertos

1. **Bloqueo por caídos. Hay que resolverlo antes de activar en M-2C.** Los caídos conservan su casilla (M-1) y el planificador solo da pasos que acortan la distancia en línea recta. Una fila de caídos deja a los dos bandos sin moverse ni atacar hasta el tope de 60 rondas. Medido con `advance`, alcance y movimiento de IA encendidos, cinco escenarios, n = 12 (60 combates):

   | Variante | Cortados |
   |---|---|
   | Como está | 14 (12 de 12 en `forest_ambush`) |
   | El planificador sabe rodear (prototipo descartable) | 1, con el protagonista encerrado del todo por caídos |
   | Los caídos liberan su casilla (prototipo descartable) | **0** |

   Opciones: A, los caídos liberan su casilla (recomendada); B, el planificador aprende a rodear; C, ambas. Ninguna está implementada: las dos quedan fuera del alcance de M-2B.
2. **Protagonista aturdido que usa Defender.** Defender no pasa por `_on_execute_combat_action`, así que por lectura del código conservaría el aturdimiento. No hay prueba y no se ha tocado.

## 6. Lista de comprobación manual

### Con los interruptores como están

1. Abrir el editor una vez (reimporta `combat.csv`) y pasar `.\test\run_ia_tests.ps1`: 30 pruebas, 0 fallos, 0 errores de script.
2. Entrar en un combate. Clic en «Movimiento [M]»: se iluminan las casillas. Otro clic: se apagan. La tecla M hace lo mismo.
3. Gastar todos los puntos: la línea se atenúa y al pasar el ratón dice «No te queda movimiento este turno».
4. Atacar a un enemigo lejano: el ataque funciona como siempre y el alcance sigue diciendo «todavía no limita tus ataques».
5. Depurador → Errores: nada nuevo.

### Con los interruptores encendidos, solo en local

Editar `data/combat/range_rules.json` → `"enforced_for": ["player", "companion", "enemy"]` y `data/combat/movement_rules.json` → `"ai_movement_for": ["companion", "enemy"]`. Usar un combate de pocos enemigos (por §5.1).

1. Con un enemigo lejos seleccionado, el botón de ataque está apagado con «Alcance»; Defender y Huir, activos.
2. Pulsar la tecla del ataque apagado: sale «Ese objetivo está fuera de alcance.» en el registro y el turno sigue siendo tuyo.
3. Acercarse hasta quedar adyacente: el botón se enciende solo.
4. Con un enemigo adyacente y otro lejos, cambiar de objetivo: el botón se apaga y se enciende según el seleccionado.
5. Durante el alcance mostrado (tecla V o ratón sobre el ataque) no aparece «todavía no limita».
6. Terminar el turno con Defender: los enemigos se acercan antes de atacar.

Al acabar: `git restore data/combat/range_rules.json data/combat/movement_rules.json`. Los dos ficheros no deben entrar en el commit, y con ellos encendidos varias pruebas fallan a propósito.

## 7. Desviaciones y decisiones de implementación

1. **La línea «Movimiento» está en la tarjeta del protagonista** (`CombatUnitCard`), no en la barra de acciones. Se ha hecho clicable ahí.
2. **`get_offensive_ranges("player")` mira todas las habilidades desbloqueadas**, no solo el loadout. `SimPlayer` la cruza con su `attack_order`.
3. **`SimPlayer` apunta con `request_target`** cuando hay movimiento: un refuerzo recién llegado puede estar a tiro y no figurar aún en la lista de objetivos del controlador.
4. **`iam1b_combat_test` pierde una aserción** (74 en vez de 75): comprobaba por texto que `sim_player.gd` no usara el movimiento.
5. **Defender durante la espera no es observable en la telemetría** (no genera `action_result`). Va en `runs.jsonl` como `player.waits`, junto a `player.moves`, solo con `advance` o `hold`.
6. **El aviso «todavía no limita» no ha necesitado código**: ya era condicional. Se añade la prueba.
