# Athelia — M-2R, Parte 1: auditoría de caídos y aturdimiento

Fecha: 2026-12-17. Commit auditado: `9cdd5519fbebc6f1079e832d7926277d50eb75e4` («M-2B: interfaz del alcance, condiciones del movimiento de IA y simulador»).

**No se ha implementado nada.** No hay parches, no se ha tocado el repositorio ni `data/`, no hay commit y no se ha cambiado el aturdimiento. Todo lo de abajo sale de copias descartables en `/tmp/work`; `/tmp/base` sigue idéntica al commit.

Convención: **[E]** = ejecutado en la nube en esta auditoría · **[L]** = leído en el código, no ejecutado · **[P]** = pendiente, solo se puede comprobar en el equipo de Fernando.

## Resumen

- **R-1.** El bloqueo se reproduce exacto (14 de 60). A, A′ y B dejan esos 60 combates en 0 cortes, así que **esa muestra no sirve por sí sola para elegir**. Lo que las separa son los encierros: **B sigue cortándose** (2 de 30 en `chain_forest_lair`, que está en el criterio de cierre), **A′ tiene un bloqueo residual** demostrado en tablero construido y **solo A los resuelve todos**. A exige a cambio trabajo en la vista y una regla de revivir.
- **R-2.** La hipótesis es cierta. Defender y Huir no gastan `staggered`; un protagonista sorprendido puede defenderse tres turnos seguidos y pierde el primer ataque en el cuarto. Compañero y enemigo **sí** lo gastan al defenderse por la reserva de IA.
- **Recomendación:** R-1 → **A**. R-2 → «siguiente oportunidad de actuar» y opción **b**. Detalle en §5.

---

## 1. Entorno y reproducción

| Comprobación | Resultado |
|---|---|
| Commit | `9cdd551`, contiene M-2B (pruebas `iam2b_*`, argumentos del simulador, `CombatTelemetry.SCHEMA_VERSION = 3`) [E] |
| Godot | `4.8.stable.official.6b1d9928d`, headless, Linux, 2 núcleos [E] |
| Importación de `/tmp/base` | 0 `SCRIPT ERROR`, 0 `Parse Error`. Salen `Cannot open file res://localization/*.translation`, ya presentes en la base [E] |
| 30 pruebas `ia*` + 3 de integridad | **33 de 33 en verde**, 0 errores de script [E] |
| `advance`, 5 escenarios, n = 12, semilla 1000, interruptores encendidos | **14 cortados**: 12 `forest_ambush`, 2 `lair_stealth`. Coincide con M-2B [E] |
| Lo mismo con `hold` | **2 cortados**: 1 `forest_ambush`, 1 `lair_stealth` [E] |
| Banco `none`, `--scenario=all --n=50`, semilla 1000 | 0 cortes. V/D: 47/3, 46/4, 47/3, 50/0, 50/0 [E] |
| Banco `none`, `chain_forest_lair --n=60`, semilla 1000 | 0 cortes. V/D: 25/35 [E] |

Nota menor para futuros prompts: el `grep '^=+ IA-.*OK.*fallos'` no recoge el resumen de ocho suites (`ia0c`, `ia0d`, `ia1a`, `ia1b`, `ia1c`, `ia2a`, `ia2b`, `ia5a`), que escriben `FALLOS` en mayúsculas y con otro formato. Están en verde, pero con ese patrón un fallo en ellas podría pasar inadvertido; conviene mirar el código de salida.

---

## 2. R-1: caídos y casillas

### 2.1 Las nueve preguntas de la spec §4.1

**1. Ocupación. ¿Quién considera ocupada la casilla de un caído?**

`CombatBoardState` no sabe qué es un caído: para él solo hay ids con casilla. Y nadie se la quita: `CombatSystem._on_character_death` (`combat_system.gd:2029`) no llama a `_board.remove`. Por tanto, hoy:

| Consulta | ¿Cuenta al caído? |
|---|---|
| `CombatBoardState.occupant_at` (:127) | Sí, devuelve su id |
| `is_free` (:132), `place` (:166), `move` (:239) | Sí, la casilla no está libre |
| `reachable` (:197), `path_to` (:223) | Sí, obstáculo completo (`_blocked_for`, :249), también para la regla de esquinas |
| `place_next` (:275), `retry_pending` (:300) vía `_find_cell` (:331) | Sí, la saltan |
| `Combat.request_move` (:1431) | Sí, `OCCUPIED` |
| `Combat.get_board_snapshot` (:1492) | Sí, la copia incluye a los caídos |
| `Combat.get_opponent_ids` (:1484) | **No**: solo devuelve vivos |
| `CombatMovementPlanner.plan` | Como obstáculo sí (usa la copia); como objetivo no |
| `SimPlayer` | Igual que el planificador (planifica sobre `get_board_snapshot`) |
| ViewModel `_build_token` (:238) y `CombatBoardView.sync` (:101) | Sí, ficha dibujada en su casilla |

Esa asimetría es el bloqueo entero: **no se les puede atacar, pero sí estorban.**

**2. Atravesar. ¿Puede alguien cruzar hoy la casilla de un caído?** No. [E] Con un caído en (5,5) y el actor en (4,5), `path_to` a (6,5) da `[(5,4), (6,5)]`: rodea.

**3. Terminar encima.** No, por ninguna vía. [E] `move` y `place` devuelven `false`; `place_next` con un caído en (4,3), primera casilla de datos del grupo, coloca en (3,2). Refuerzos (`_on_reinforcement_spawned`, :2174) y compañeros que se unen (`_on_companion_joined`, :2180) pasan por `place_next`. [L]

**4. Revivir dentro del mismo combate.**

| Camino | ¿Durante el combate? | Casilla |
|---|---|---|
| `GameLoop._rescue_player_if_down` (:1106) | Solo con victoria, desde `_check_combat_conditions` (:1022), inmediatamente antes de `end_combat`. Después del último movimiento | Irrelevante: el combate acaba |
| `PartyManager.revive` (:138) → `companion_revived` | **No.** Su único llamante es `PartyManager._on_combat_ended` (:254), tras victoria o huida | Irrelevante: el tablero se vacía |
| Poción propia del protagonista | No estando caído: `PlayerCombatController.request_item` exige PV > 0 [L] | — |
| Curar a otro desde inventario o ficha de grupo | No: esa entrada está bloqueada en `COMBAT_ACTIVE` [L] | — |
| `ui/combat/combat_hud.gd:208` | Llama a `request_use_item` sin mirar los PV, pero no encontré ninguna referencia a `combat_hud.tscn`: parece código sin uso [L] | — |
| Regeneración por buff en `_process_resource_ticks` (:2221) | Teórico: sangrado y regeneración se procesan en el mismo bucle, así que un buff de regenerar vida podría levantar a alguien que acaba de caer en ese tick. No encontré ninguna habilidad en `data/` que aplique esa regeneración [L] | Conservaría la suya |
| Refuerzos | No reviven a nadie: son ids nuevos | — |

**Conclusión: hoy, en producción, no hay ningún camino normal para que un caído se levante a mitad de combate.** La regla de revivir hay que definirla (la spec lo exige), pero es un contrato de cara al futuro, no un bug activo.

**5. Último esfuerzo del protagonista.** `GameLoop._incapacitate_player` (:1091) pone `flag.player_downed` y emite `player_incapacitated`. A partir de ahí `_start_player_turn` (:688) desvía a `_skip_downed_player_turn` (:710): turnos de compañeros y enemigos, hasta victoria o derrota. No emite `player_turn_started`, así que no hay presupuesto de movimiento ni ticks. Su casilla se trata como la de cualquier caído: **la conserva y nadie puede pisarla.** [L]

**6. Presentación.** El caído se dibuja atenuado en su casilla (`UITokens.COLOR_TOKEN_DEFEATED`); el huido se oculta. Si una ficha viva terminase sobre un caído dibujado:
- Se verían dos fichas en la misma casilla, ordenadas por orden de creación, no por quién está vivo. [L]
- `CombatFigure` tiene `mouse_filter = MOUSE_FILTER_STOP` siempre (`combat_figure.gd:26`): el cadáver podría **quedarse con el clic** destinado al vivo. [L] / [P] comprobarlo con ratón.
- No sería un caso raro: con A y `advance`, **en 57 de 60 combates** hubo en algún momento un vivo sobre la casilla de un caído. [E]

**7. Consumidores externos.** No encontré ninguno en telemetría (los eventos `move` llevan `from`/`to`, no casillas de caídos), botín, resumen ni `CombatResult` (`GameLoop._build_combat_result`, :1071, no incluye casillas). [L] En pruebas hay uno que lo afirma expresamente: `test/iam1a_combat_test.gd` («el caído conserva su casilla»). [E, ver §2.5]

**8. Refuerzos.** Con casillas liberadas (A) sí puede cambiar dónde aparecen: si el caído estaba en una casilla preferida de `board_layout.json`, `place_next` vuelve a usarla. [E: (4,3) en vez de (3,2)]. Con interruptores apagados **no cambia ningún resultado del banco**: traza idéntica evento a evento en las tres variantes. [E]

**9. Huidos como precedente.** `Combat._apply_flee` (:1320) hace `_board.remove` antes de emitir `enemy_fled`. La ficha conserva su copia de `cell` y no da problemas por dos motivos: el ViewModel la marca `has_fled` y la vista la oculta (`visible = not has_fled`), y **un huido no vuelve**, así que esa copia obsoleta nunca se vuelve a usar. [E, lo cubre `iam1a_combat_test`]. El precedente vale para liberar la casilla, pero no para revivir: ahí la copia obsoleta sí se usaría (ver §2.4).

### 2.2 Comparativa medida

Protocolo de §4.3: `--enforce-range=player,enemy,companion --ai-movement=enemy,companion --scenario=all --n=12 --seed-base=1000`, 60 combates por celda.

**`advance`**

| | Base | A | A′ | B |
|---|---:|---:|---:|---:|
| Cortados | **14** | 0 | 0 | 0 |
| Victorias / derrotas / huidas | 45 / 1 / 0 | 57 / 3 / 0 | 60 / 0 / 0 | 57 / 3 / 0 |
| Rondas medias (todos) | 24,1 | 12,6 | 12,4 | 12,1 |
| Rondas medias (sin los cortados) | 12,8 | 12,6 | 12,4 | 12,1 |
| Rondas hasta el primer ataque (media; máx.) | 1,20; 2 | 1,20; 2 | 1,20; 2 | 1,20; 2 |
| Combates con un vivo sin casilla | 0 | 0 | 0 | 0 |
| Combates con dos vivos en la misma casilla | 0 | 0 | 0 | 0 |
| Combates con un vivo sobre la casilla de un caído | 0 | **57** | 0 | 0 |
| Errores de script | 0 | 0 | 0 | 0 |
| Avisos o errores de tipo nuevo frente a la base | — | ninguno | ninguno | ninguno |

**`hold`**

| | Base | A | A′ | B |
|---|---:|---:|---:|---:|
| Cortados | **2** | 0 | 0 | 0 |
| Victorias / derrotas / huidas | 30 / 28 / 0 | 31 / 29 / 0 | 34 / 26 / 0 | 30 / 30 / 0 |
| Rondas medias (todos) | 19,7 | 17,3 | 18,0 | 17,4 |
| Rondas medias (sin los cortados) | 18,3 | 17,3 | 18,0 | 17,4 |
| Rondas hasta el primer ataque (media; máx.) | 1,42; 2 | 1,42; 2 | 1,42; 2 | 1,42; 2 |
| Combates con un vivo sin casilla | 0 | 0 | 0 | 0 |
| Combates con dos vivos en la misma casilla | 0 | 0 | 0 | 0 |
| Combates con un vivo sobre la casilla de un caído | 0 | **26** | 0 | 0 |
| Errores de script | 0 | 0 | 0 | 0 |
| Avisos o errores de tipo nuevo | — | ninguno | ninguno | ninguno |

«Primer ataque» = ronda del primer `action_result` con tirada, de cualquier combatiente. «Sin casilla / comparten casilla» se comprobó con la misma sonda en las cuatro variantes, en cada cambio de fase, acción y movimiento.

**Dos ampliaciones.** `chain_forest_lair` está en el criterio de cierre y 60 combates me parecían pocos para fiarme de un cero.

| Cortados | Base | A | A′ | B |
|---|---:|---:|---:|---:|
| `chain_forest_lair`, `advance`, n = 30, semilla 1000 | **30 / 30** | 0 / 30 | 0 / 30 | **2 / 30** |
| `chain_forest_lair`, `hold`, n = 30, semilla 1000 | 1 / 30 | 0 / 30 | 0 / 30 | 0 / 30 |
| 5 escenarios, `advance`, n = 25, **semilla 5000** | **32 / 125** | 0 / 125 | 0 / 125 | 0 / 125 |
| **Total `advance` con interruptores** | **76 / 215** | **0 / 215** | **0 / 215** | **2 / 215** |

Los porcentajes de victoria no deben leerse como equilibrio: las muestras son pequeñas, y medir eso es M-2C.

### 2.3 Qué separa a las tres: los encierros

Volqué el tablero de los dos cortes de B. Son el mismo:

```
columna  5 6 7 8
fila 0   . x . x      P  protagonista (7,1), vivo
fila 1   . x P x      E  enemigo (5,3), vivo, 60 PV
fila 2   . x x x      x  caído
fila 3   E . . .      .  libre
```

El protagonista tiene 7 de sus 8 vecinas ocupadas por caídos y la octava, (7,0), es un bolsillo sin salida. **No existe ruta que rodear**, así que ningún planificador lo resuelve: es un límite de B, no un defecto del prototipo.

Eso permite predecir dónde fallaría A′. Lo comprobé con el `CombatBoardState` y el `CombatMovementPlanner` reales de cada variante, hasta 20 turnos por caso [E]:

| Tablero construido | Puntos de movimiento | Base | A | A′ | B |
|---|:-:|:-:|:-:|:-:|:-:|
| T1. El bolsillo de arriba; se mueve el enemigo | 1 · 2 · 4 | ✗ ✗ ✗ | ✓ ✓ ✓ | ✗ ✗ ✓ | ✗ ✗ ✗ |
| T2. El mismo; se mueve el protagonista | 1 · 2 · 4 | ✗ ✗ ✗ | ✓ ✓ ✓ | ✗ ✓ ✓ | ✗ ✗ ✗ |
| T3. Objetivo quieto con 8 caídos alrededor; atacante fuera, **alcance 1** | 1 · 2 · 4 | ✗ ✗ ✗ | ✓ ✓ ✓ | **✗ ✗ ✗** | ✗ ✗ ✗ |
| T4. El mismo, atacante con **alcance 2** | 1 · 2 · 4 | ✓ ✓ ✓ | ✓ ✓ ✓ | ✓ ✓ ✓ | ✓ ✓ ✓ |
| T5. Actor dentro del anillo de 8 caídos, rival fuera | 1 · 2 · 4 | ✗ ✗ ✗ | ✓ ✓ ✓ | ✗ ✓ ✓ | ✗ ✗ ✗ |

✓ = llega a alcance · ✗ = `no_path`.

Lectura:
- **A** resuelve todos, porque los caídos dejan de existir para el tablero.
- **A′** resuelve salir de un encierro **si el presupuesto alcanza para saltar por encima** (con 1 punto y una capa de caídos, no puede: la primera casilla válida cuesta 2). Y **no resuelve T3 con ningún presupuesto**: puede pasar por encima de los caídos, pero no tiene dónde quedarse a alcance 1. Si el de dentro no se mueve, es un corte. En las ejecuciones no apareció; el caso es alcanzable por construcción.
- **B** no resuelve ningún encierro.

### 2.4 Cómo quedaría cada variante

**Ocupación, transitable, destino válido** (casilla con un caído):

| | Base | A | A′ | B |
|---|---|---|---|---|
| Ocupación | el caído | nadie | el caído | el caído |
| Transitable | no | sí | sí | no |
| Destino válido | no | sí | no | no |
| `occupant_at` | id del caído | `""` | id del caído | id del caído |
| `is_free` | `false` | `true` | `false` | `false` |
| `reachable` | no entra ni cruza | entra y cruza | cruza; la casilla no sale en el resultado | no entra ni cruza |
| `path_to(caído)` | `[]` | ruta | `[]` | `[]` |
| `path_to` a una casilla detrás | rodea | cruza o rodea | cruza o rodea | rodea |
| `place` | `false` | `true` | `false` | `false` |
| `place_next` | la salta | puede usarla | la salta | la salta |
| Regla de esquinas | el caído bloquea | no bloquea | no bloquea | el caído bloquea |

El coste no cambia en A′: cruzar un caído cuesta 1, como cualquier casilla. Con dos caídos en fila, la casilla de detrás sigue saliendo alcanzable con su coste normal; la segunda casilla de caído no sale como destino.

**Cambio mínimo de cada una** (sin imponer arquitectura):

| | Dónde | Qué | Qué no toca |
|---|---|---|---|
| **A** | `CombatSystem`; ViewModel y vista | Al caer: recordar la casilla y `_board.remove`. Al levantarse: regla de recolocación. En la vista: refrescar `cell` al revivir y decidir qué se dibuja | `CombatBoardState` (nada), planificador (nada) |
| **A′** | `CombatBoardState`, `CombatSystem` | Un conjunto de ids atravesables con `set_passable(id, bool)`. `_blocked_for` los ignora; `reachable` los cruza y los filtra del resultado; `path_to` los usa como intermedios. `Combat` lo pone al caer, lo quita al levantarse y lo copia en `get_board_snapshot` | Planificador, ViewModel, vista, colocación |
| **B** | `CombatMovementPlanner` | Un campo de distancias por casillas libres hasta «a alcance del objetivo»; el paso de aproximación lo usa en vez de la distancia en línea recta | Tablero, `Combat`, vista |

Así se mantiene `CombatBoardState` puro en A′: no pregunta quién está caído ni mira PV, `Combat` se lo dice.

### 2.5 Revivir con la casilla ocupada

Escena headless con `GameLoop`, `Combat` y el panel de la arena reales [E]. Mira cae en (12,7), lejos de su zona de aparición; se intenta que el protagonista ocupe (12,7); Mira vuelve a 5 PV.

| | Base | A | A′ | B |
|---|---|---|---|---|
| ¿Puede el protagonista ocupar (12,7)? | No | **Sí** | No | No |
| Al revivir, Mira queda en | (12,7) | **(11,6)**, libre más cercana | (12,7) | (12,7) |
| Su ficha se dibuja en | (12,7) | **(12,7), encima del protagonista** | (12,7) | (12,7) |
| Revive sin ninguna casilla libre en el tablero | (12,7) | **viva y sin casilla** (`(-1,-1)`) | (12,7) | (12,7) |
| Se libera una casilla y empieza otra ronda | (12,7) | **sigue sin casilla** | (12,7) | (12,7) |

Lo que esto obliga a decidir:

- **A′ y B no tienen el problema.** La casilla original siempre está libre para su dueño.
- **A necesita tres cosas, no una:**
  1. *Regla:* su casilla original si está libre; si no, la libre más cercana **de todo el tablero** (Chebyshev; empate por menor `y` y luego menor `x`, que es el desempate que ya usa `_nearest_free`). **No conviene el ejemplo de la spec («la libre más cercana de su zona»):** lo ejecuté y para una caída en (12,7) devuelve **(6,1)**, es decir, la teletransporta al otro lado del tablero. La regla de todo el tablero devuelve (11,6).
  2. *Reserva:* si no hay ninguna casilla, **no se levanta**: sigue a 0 PV y se reintenta. El «pendiente» de M-1A no basta tal cual, porque dejaría a alguien vivo y sin casilla; la comprobación tiene que ir antes de darle PV.
  3. *Vista:* hoy el ViewModel solo vuelve a pedir la casilla de fichas que no tienen ninguna (`_resolve_pending_cells`, :753). Sin tocarlo, el revivido se dibuja donde cayó, encima de quien esté ahí.

**¿Seguir dibujando al caído?** Con A′ y B, sí, sin cambios. Con A recomiendo una sola regla: **el caído se dibuja mientras su casilla esté vacía y se oculta mientras haya un vivo en ella.** Conserva el campo de batalla con cadáveres y elimina a la vez el solapamiento y el robo de clic. La alternativa más simple es ocultarlo siempre al caer, como al huido. [P] en ambos casos hace falta verlo en pantalla.

### 2.6 Neutralidad en tres niveles

**Nivel 1. Simulador con `none` e interruptores vacíos.** [E] Las tres variantes, comparadas con `/tmp/base` evento a evento (se excluyen tiempos e identificadores de combate y de petición):

| | A | A′ | B |
|---|---|---|---|
| `--scenario=all --n=50` (250 combates, 28.647 eventos) | idéntico | idéntico | idéntico |
| `chain_forest_lair --n=60` (60 ejecuciones, 17.491 eventos) | idéntico | idéntico | idéntico |

**Nivel 2. Movimiento del protagonista de M-1B.** [E] Este es el que el nivel 1 no ve, porque el jugador del banco con `none` no se mueve.

| El protagonista humano… | Hoy | A | A′ | B |
|---|:-:|:-:|:-:|:-:|
| puede terminar sobre un caído | no | **sí** | no | no |
| puede cruzar un caído | no | **sí** | **sí** | no |
| puede pasar en diagonal entre dos caídos ortogonales | no | **sí** | **sí** | no |

**Importante para la Parte 2: en A y en A′ este cambio no depende de ningún interruptor.** El movimiento del protagonista ya está activo en producción, así que se notaría en la partida real el día que se fusione, con `enforced_for` y `ai_movement_for` todavía vacíos. B no lo cambia.

**Nivel 3. Cambios deliberados**, y qué prueba actual rompe cada uno [E, las 33 pruebas en cada variante]:

| | Cambia a propósito | Pruebas actuales |
|---|---|---|
| **A** | Alcanzables, rutas, esquinas, destinos, colocación de refuerzos y compañeros, recolocación al revivir, qué se dibuja | **1 aserción** falla, la esperada: `iam1a_combat_test` «el caído conserva su casilla». Resto en verde |
| **A′** | Alcanzables (más allá de caídos), rutas, esquinas. No cambia destinos sobre caídos, colocación ni revivir | **Ninguna falla.** 33/33 |
| **B** | Solo el destino que elige el planificador cuando hay un camino por rodeo. No cambia el tablero | **1 aserción** falla, la esperada: `iam2a_test` «puede moverse pero ninguna casilla acorta la distancia → no_path» |

### 2.7 Hallazgo aparte: `Claude outputs/`

La carpeta `Claude outputs/` está en la raíz del repositorio y **versionada en git**, con 12 ficheros: `iam2b_arena_test`, `iam2b_combat_test` e `iam2b_test` (cada uno `.gd`, `.gd.uid` y `.tscn`) y tres `m2b_bloque*_parches.md`. Parece subida por error. No la he tocado ni ha afectado a las medidas, pero son copias de pruebas dentro de `res://`, que Godot importa y que aparecen en cualquier búsqueda del código. Convendría sacarla del repositorio aparte de esta fase.

---

## 3. R-2: aturdido y Defender

Un proceso de Godot nuevo por experimento, con `GameLoop` y `Combat` reales, el protagonista de referencia, Mira y un guerrero telmori. Los turnos de IA pasan por el `AIActionRequester` de producción. `staggered` se aplica igual que en `_apply_surprise`: `{"buff_type": "staggered", "expires_on": "use"}`.

### 3.1 Resultados [E]

**Protagonista**

| Experimento | Tras la acción | Siguiente turno |
|---|---|---|
| **1. Defender** | **Sigue aturdido.** La defensa se activa y el turno acaba | Empieza aturdido. Ataca → `staggered: true`, 0 de daño (60 → 60 PV), se gasta. El ataque posterior es normal (60 → 33) |
| **2a. Huir, con aguante** | En la solicitud: **aturdido**, huida pendiente | **La huida se resuelve con éxito estando aturdido** (`Escape SUCCESS`, combate acabado como `escaped`) |
| **2b. Huir, fallando** (umbral forzado) | En la solicitud: **aturdido**, huida pendiente | Empieza **aún aturdido**. Ataca → `staggered: true`, 60 → 60, se gasta. El siguiente es normal (60 → 38) |
| **3. Ataque normal** | `success: false, staggered: true`, 60 → 60, **se gasta** | Sin aturdir. Ataque normal: 60 → 38 |
| Extra: poción | **Sigue aturdido.** Cura (20 → 70 PV) y ni siquiera acaba el turno | — |
| Extra: moverse | `request_move` (4,3) → (5,3) **permitido**. Sigue aturdido | — |

**Compañero (Mira) y enemigo**: mismo resultado los dos.

| Su turno, estando aturdido | Mira | Enemigo | Siguiente vez |
|---|---|---|---|
| Ataque normal | Pierde el ataque, **se gasta** | Pierde el ataque, **se gasta** | Actúa con normalidad |
| **Defender por la reserva de IA** | **La defensa se cancela** (`staggered: true`) y **se gasta** | **La defensa se cancela** y **se gasta** | Actúa con normalidad |
| Sin reserva (`skipped`), movimiento de IA **apagado** | **No se gasta** (dos turnos seguidos) | **No se gasta** (dos turnos seguidos) | Pierde el primer ataque que llegue a hacer |
| Sin reserva (`skipped`), movimiento de IA **encendido** | **Se gasta** | **Se gasta** | Actúa con normalidad |

**Sorpresa real** (`telmori_day2_approach`, opción 0, `outcome_failure`, `surprise_favors = "enemies"`):
- Al empezar: protagonista aturdido, Mira aturdida, enemigo sin aturdir.
- El protagonista se mueve sin problema, aturdido.
- **Defiende en los turnos 1, 2 y 3 y sigue aturdido.** En el turno 4 ataca y pierde el ataque. En el 5 ataca con normalidad.
- **Qué ve el jugador:** nada hasta que ataca. Entonces, la línea `LOG_STAGGERED`: «… está tambaleándose y pierde el turno». [texto y ruta leídos en `CombatArenaViewModel._on_combat_action_completed` y `combat.csv`; P: verlo en pantalla]
- **Qué registra la telemetría:** el `action_result` del ataque perdido lleva `staggered: true`, `success: false`, `roll: null`. El Defender anterior **no deja ningún `action_result`**. En el primer combate de `forest_ambush` con `advance`: ronda 1 mueve y defiende (ningún evento de acción), ronda 2 `feint` con `staggered: true`, ronda 3 `feint` normal.

**Movimiento de IA e interacción con M-2:** el aturdimiento del protagonista no le impide moverse ni afecta a la IA. A la IA sí le afecta el suyo: `AIDecisionRunner._movement_step` (:93) **no mueve a un actor aturdido**. Es una asimetría más.

### 3.2 Por qué: la ruta de cada uno

| Actor y acción | Ruta | ¿Pasa por la comprobación de `staggered`? |
|---|---|:-:|
| Protagonista, habilidad o ataque | `combat_action_requested` → `CombatSystem._on_execute_combat_action` (:233) | Sí |
| Protagonista, Defender | `defend_requested` → `_on_defend_requested` (:370) → `end_player_turn_from_special_action` | **No** |
| Protagonista, Huir | `flee_requested` → `_on_flee_requested` (:383); se resuelve en `_on_player_turn_started` | **No** |
| Protagonista, poción | `Inventory.request_use_item` → `item_use_requested` | **No** |
| IA, cualquier acción, incluida la reserva | `AIActionRequester._send` → `combat_action_requested` → `_on_execute_combat_action` | Sí |
| IA, `skipped` | `combat_action_completed` directo → `_on_ai_turn_closed` (:428) | Solo con el movimiento de IA encendido |

### 3.3 Evidencia para la pregunta de diseño

A favor de **«siguiente oportunidad de actuar»**:
- El comentario de `GameLoop._apply_surprise` (:560): *el bando perjudicado «pierde su primer intento de acción»*.
- El texto que ve el jugador, `LOG_STAGGERED`: «pierde el turno».
- Compañeros y enemigos: defenderse estando aturdido se cancela y lo gasta.
- El añadido de M-2B en `_on_ai_turn_closed`: se decidió que un turno perdido también lo gastase.

A favor de **«siguiente acción ofensiva»**:
- El protagonista, hoy, se comporta parecido a esto: defender, huir y beber no lo gastan.
- El `skipped` de IA con el movimiento apagado tampoco lo gasta.

Matiz: el código actual **no implementa limpiamente ninguna de las dos**. Para la IA es «siguiente acción ejecutada» (incluye defender, que no es ofensivo) y para el protagonista es «siguiente acción que pase por la ruta de habilidades».

### 3.4 Opciones, sin implementar

| | Qué sería | A favor | En contra | En el banco |
|---|---|---|---|---|
| **a** | Dejarlo y documentarlo | Cero código | Queda una regla distinta para jugador y para IA, y una jugada dominante: defenderse con defensa completa mientras dura la sorpresa. El texto «pierde el turno» sería falso | Ningún cambio |
| **b** | Defender y Huir gastan el aturdimiento **y su efecto se cancela** (= siguiente oportunidad de actuar) | Misma regla para todos; coincide con el comentario, con el texto y con la IA | Más duro: un protagonista sorprendido y malherido pierde un turno antes de poder huir. Hay que decidir de paso el `skipped` de IA con movimiento apagado | Con `none`, ninguno previsible: el jugador del banco **no usó Defender ni Huir ni una vez** en las 310 ejecuciones del banco (dato medido; que la traza no cambie es inferencia). Con interruptores encendidos sí cambiaría: ese jugador defiende mientras espera |
| **c** | Siguiente acción **ofensiva**, para todos | También es coherente, y deja siempre una salida defensiva a quien fue sorprendido | Hay que **cambiar la IA**, que hoy lo gasta al defenderse, y revisar el añadido de M-2B. Permite llevar el aturdimiento «guardado» muchos turnos. Hay que reescribir `LOG_STAGGERED` | Puede cambiar el banco `none`: la IA sí usa defensa y recuperación |

---

## 4. Reproducibilidad

### 4.1 Qué se tocó, solo en `/tmp/work`

Cuatro copias de `/tmp/base`: `inst`, `A`, `Ap`, `B`. No se entrega ninguna.

| Copia | Ficheros modificados temporalmente | Qué representa |
|---|---|---|
| Las cuatro | `test/tools/combat_sim_runner.gd` | Sonda: en cada ronda, fase, acción y movimiento cuenta vivos sin casilla, vivos que comparten casilla y vivos sobre la última casilla de un caído; lo añade como `probe` a `runs.jsonl`. No cambia el combate |
| `inst` | nada más | Base. Reproduce los 14 y los 2 con la sonda puesta |
| `A` | `core/combat/combat_system.gd` | `_on_character_death`: guarda la casilla y `_board.remove`. `resource_changed` de `health` > 0: casilla original o `_nearest_free` sobre todo el tablero. Sin trabajo en la vista ni reserva, a propósito |
| `Ap` | `core/combat/combat_board_state.gd`, `core/combat/combat_system.gd` | Conjunto `_passable` + `set_passable`; `_blocked_for` los ignora; `reachable`/`path_to` sobre una búsqueda común que los cruza y los excluye como destino; `Combat` lo activa en `_on_character_death`, lo quita al recuperar PV y lo copia en `get_board_snapshot` |
| `B` | `core/combat/combat_movement_planner.gd` | BFS desde las casillas libres a alcance del objetivo, con la regla de esquinas. Si el origen tiene valor, el paso de aproximación elige la casilla alcanzable con menor distancia de ruta (desempate: distancia recta, coste, `y`, `x`); si no, la regla actual |

Además, escenas de prueba temporales en `test/` para revivir (cuatro copias) y para R-2 (`inst`), un script `-s` para los tableros T1–T5 y, para diagnosticar los dos cortes de B, un volcado del tablero en `_cut_combat`.

### 4.2 Comandos

`$D` es la copia; cada serie usó su propio `XDG_DATA_HOME`. Los resultados quedan en `user://logs/combat_sim/<label>/`.

```bash
# Pruebas (por cada test/ia*_test.tscn y las tres de integridad)
godot --headless --path $D --log-file <log> res://test/<nombre>.tscn

# Protocolo principal (60 combates). Repetido con hold
godot --headless --path $D res://test/tools/combat_sim_runner.tscn -- \
  --label=advance --movement-policy=advance \
  --enforce-range=player,enemy,companion --ai-movement=enemy,companion \
  --scenario=all --n=12 --seed-base=1000

# Cadena con interruptores. Repetido con hold
godot --headless --path $D res://test/tools/combat_sim_runner.tscn -- \
  --label=chain_adv --movement-policy=advance \
  --enforce-range=player,enemy,companion --ai-movement=enemy,companion \
  --scenario=chain_forest_lair --n=30 --seed-base=1000

# Muestra ampliada con otra semilla
godot --headless --path $D res://test/tools/combat_sim_runner.tscn -- \
  --label=big_adv --movement-policy=advance \
  --enforce-range=player,enemy,companion --ai-movement=enemy,companion \
  --scenario=all --n=25 --seed-base=5000

# Neutralidad nivel 1 (interruptores vacíos, política none)
godot --headless --path $D res://test/tools/combat_sim_runner.tscn -- \
  --label=none_all --scenario=all --n=50 --seed-base=1000
godot --headless --path $D res://test/tools/combat_sim_runner.tscn -- \
  --label=none_chain --scenario=chain_forest_lair --n=60 --seed-base=1000
```

La comparación del nivel 1 carga `runs.jsonl` y todos sus `log_files` de base y variante, descarta `probe`, los nombres de fichero, tiempos e identificadores de combate y de petición, y compara el resto por igualdad.

### 4.3 Resultados por serie (cortados)

| Serie | Base / `inst` | A | A′ | B |
|---|---|---|---|---|
| `advance` 5×12, s1000 | 14 (12·0·2·0·0) | 0 | 0 | 0 |
| `hold` 5×12, s1000 | 2 (1·0·1·0·0) | 0 | 0 | 0 |
| `chain_adv` 30, s1000 | 30 | 0 | 0 | 2 (índices 8 y 24, en `lair_alerted`) |
| `chain_hold` 30, s1000 | 1 | 0 | 0 | 0 |
| `big_adv` 5×25, s5000 | 32 (25·1·6·0·0) | 0 | 0 | 0 |
| `none_all` 5×50 | 0 | 0, idéntico | 0, idéntico | 0, idéntico |
| `none_chain` 60 | 0 | 0, idéntico | 0, idéntico | 0, idéntico |
| 33 pruebas | 33/33 | 32/33 (1 aserción) | 33/33 | 32/33 (1 aserción) |

Desglose entre paréntesis: `forest_ambush` · `lair_alerted` · `lair_stealth` · `weak_warriors_3` · `wolves_3`.

### 4.4 Lo que queda pendiente en el equipo de Fernando [P]

Nada de esto bloquea la decisión; es validación de la Parte 2:
- Ver en pantalla caídos, vivos sobre su casilla y el clic sobre una casilla con cadáver.
- Jugar con ratón un combate con caídos, por el cambio de movimiento del protagonista (nivel 2).
- Ver el registro de combate en una sorpresa real.
- Pasar las pruebas en Windows.

---

## 5. Recomendación

### R-1: A

Es la única de las tres que resuelve todos los encierros probados, deja 0 cortes en 215 combates con `advance` y 90 con `hold`, no cambia el banco `none` y no toca ni `CombatBoardState` ni el planificador. Con la regla de recolocación de §2.5, la comprobación de casilla antes de levantar a nadie y la regla de dibujo «oculto mientras haya un vivo encima».

**Qué se pierde con A:** la decisión de M-1A de que un cadáver sea terreno. Los caídos dejan de poder usarse para cerrar un paso, y el jugador podrá pisarlos desde el primer día. Y es la opción que **más trabajo de vista** trae; si se hiciese solo la parte de `Combat`, quedaría peor que hoy visualmente.

**Peor consecuencia de cada descartada:**
- **A′:** un enemigo cuerpo a cuerpo delante de un objetivo quieto rodeado de cadáveres, sin poder atacarle nunca (T3). Sería volver a abrir este mismo riesgo dentro de unos meses, con un caso más raro y más difícil de reproducir. Es, eso sí, la opción más limpia en contratos (33/33) y la mejor segunda elección si conservar los cadáveres como ocupación importa.
- **B:** el combate se corta hoy mismo en un escenario del criterio de cierre (2/30). No cumple §2.3 de la spec por sí sola.

No recomiendo abrir la opción C (A o A′ más B): con A no ha hecho falta.

### R-2: «siguiente oportunidad de actuar», opción b

Es lo que dicen el comentario del código, el texto que lee el jugador y lo que ya hacen compañero y enemigo. Deja una sola regla que se puede explicar en una frase. Incluiría en el mismo cambio que un `skipped` de IA lo gaste también con el movimiento apagado, y dejaría fuera moverse y beber una poción, que no acaban el turno.

**Qué se pierde con b:** la salida de emergencia. Ser sorprendido pasa a costar de verdad un turno, también si lo único que querías era huir.

**Peor consecuencia de cada descartada:**
- **a:** la sorpresa deja de ser una penalización para quien sepa pulsar Defender, y el juego le dice «pierde el turno» a alguien que no lo ha perdido.
- **c:** obliga a cambiar la IA, que hoy funciona, para imitar lo que en el protagonista parece un accidente de enrutado; y es la única que puede mover el banco `none`.

Esto es una regla de juego. Si la sensación que buscas es «sorprendido, pero siempre puedes cubrirte», c es una elección legítima.

---

## 6. Decisiones para Fernando y ChatGPT (spec §8)

1. **R-1:** ¿A, A′, B u otra? — *recomiendo A.*
2. **Si es A:**
   - Recolocación al revivir: ¿casilla original si está libre y, si no, la libre más cercana **de todo el tablero**; y sin casillas, no se levanta todavía? — *recomiendo sí.*
   - Dibujo del caído: ¿**visible con su casilla vacía y oculto con un vivo encima**, u oculto siempre como el huido? — *recomiendo lo primero.*
3. **R-2:** primero el significado: ¿«aturdido» es perder la **siguiente oportunidad de actuar** o la **siguiente acción ofensiva**? Después, a, b o c. — *recomiendo oportunidad de actuar y b.*
4. **¿La Parte 2 va en este chat o en uno nuevo?** — *recomiendo uno nuevo, subiendo antes este fichero a `docs/`: la Parte 2 no necesita nada que no esté aquí.*

---

## 7. Qué cubriría la Parte 2 (sin escribirla)

Suponiendo A + b; con otra decisión cambia la lista.

**Cambios**
- `CombatSystem`: liberar la casilla al caer; levantarse solo con casilla asignada, con la regla decidida.
- ViewModel y vista de la arena: refrescar la casilla de un revivido; ocultar al caído mientras haya un vivo en su casilla.
- `CombatSystem` / `GameLoop`: Defender y Huir por la misma comprobación de `staggered`; `skipped` de IA.

**Pruebas nuevas (`iam2r_*`)**
- Lógica: caer libera; cruzar y terminar; T1, T2, T3 y T5 llegan a alcance.
- Combate: revivir con la casilla libre, ocupada y con el tablero lleno; ningún par de vivos comparte casilla; ningún vivo sin casilla; caída del protagonista en último esfuerzo; refuerzo sobre casilla liberada.
- Aturdimiento: cada fila de las tablas de §3.1, antes y después.
- Arena: la ficha del revivido se mueve a su casilla nueva; el caído se oculta y reaparece; el clic va al vivo.
- Actualizar la aserción de `iam1a_combat_test` que afirma lo contrario.

**Compuerta**
1. Las 30 pruebas de IA, las 3 de integridad y las `iam2r_*` en verde.
2. Banco `none` con interruptores vacíos idéntico a M-2B, o con cada diferencia explicada.
3. `--scenario=all` y `chain_forest_lair`, con `advance` y `hold` e interruptores por argumento: **0 cortados**.
4. Validación de Fernando en partida real de lo marcado [P].
5. Documentación: nota de M-1A sobre los caídos, `athelia_referencia_sistemas.md`, `athelia_ui_architecture.md` e informe `docs/movimiento_m2r_informe.md`.

Parada antes de M-2C.
