# Athelia — M-2C: medición, equilibrio y activación del movimiento y del alcance (especificación)

Fecha: 2026-12-18. Parte de `docs/movimiento_m2_spec.md` §5, `docs/movimiento_m2_fase0.md` (v3), los informes de M-2A, M-2B y M-2R (`docs/movimiento_m2r_informe.md`, `docs/movimiento_m2r_continuaciones_informe.md`) y de la revisión de ChatGPT. **Versión 3: incorpora la revisión de ChatGPT (aprobación conceptual con ajustes), las comprobaciones sobre el simulador y los cuatro ajustes de su segunda revisión (`kite` sobre el objetivo elegido, series de armas con tres políticas, emparejado por unidad, fallo de la partida real previa). Aprobada como base de M-2C. El primer encargo es solo M-2C.0.** Hoy sigue apagado todo en producción: `enforced_for: []` y `ai_movement_for: []`.

## 1. Qué es M-2C y qué no es

M-2A construyó el movimiento de IA, M-2B la interfaz y el simulador, M-2R los caídos, el aturdimiento y las continuaciones de turno. **M-2C decide si todo eso se enciende en el juego real, con qué valores y en qué orden**, apoyándose en mediciones del simulador y en la validación de Fernando.

**Dentro:** medir, comparar, decidir y, con la aprobación de Fernando, **encender por datos** (`data/combat/range_rules.json`, `data/combat/movement_rules.json`) y ajustar por datos `weapon_range` y `unarmed_range`.
**Fuera (salvo decisión expresa):** la IA de decisión (`AI_VERSION` 0.6.0), perfiles, órdenes de Mira, planificador, selector automático de objetivos, fórmula del presupuesto de movimiento (D9), huida con movimiento (D11), línea de visión, zonas de control, objetos o habilidades nuevas.
**Fuera también:** revisar las órdenes de Mira. Si el movimiento hacia el enemigo más cercano choca con `protect`/`defensive`, se documenta como limitación de D3 y no se resuelve aquí. Los hallazgos residuales de `GameLoop` se vigilan, sin reabrir M-2R sin una reproducción nueva.
**Herramientas de prueba:** se permiten ampliaciones **solo del simulador y del informe de métricas** (`test/tools/`), con sus pruebas, y **nunca eventos nuevos del juego**. Primero se comprueba qué información dan ya los eventos y registros actuales; la instrumentación nueva es el último recurso.

## 2. Estado de partida y lagunas que M-2C cierra

Verificado en los informes:
- Compuertas anteriores: banco `none` idéntico evento a evento en M-2A, M-2B y M-2R (310 ejecuciones, 45.771 eventos); con movimiento encendido, 0 combates cortados con `advance` y `hold` tras M-2R.
- Línea base de la IA: cadena `chain_forest_lair` N = 300, **79,0 % de victorias** (rango acordado 75–90 %), `AI_VERSION` 0.6.0, semilla 1000. Error estándar de una tasa con N = 300 ≈ 2,5 puntos; de una diferencia entre series independientes ≈ 3,5 (referencia orientativa para series independientes; **no** mide la incertidumbre de la comparación emparejada).

**Aclaraciones comprobadas en el código del simulador (`9cdd551`):**
- **Conteo de la cadena.** `chain_forest_lair --n=60` son **60 cadenas** (un registro por cadena en `runs.jsonl`), cada una de hasta dos pasos (emboscada y guarida): 60 + 57 = **117 combates** (ficheros `.jsonl`). Los informes de M-2A y M-2B contaban combates; el de M-2R, cadenas. Los 17.374 eventos coinciden. Además, `--scenario=all` **excluye las cadenas** (son cinco escenarios: `wolves_3`, `weak_warriors_3`, `forest_ambush`, `lair_alerted`, `lair_stealth`). Desde ahora los informes dicen siempre «cadenas» o «combates» y qué cuentan.
- **Número de pruebas.** `run_ia_tests.ps1` ejecuta **34** escenas (con M-2R y continuaciones) y hay **3** de integridad (`test_range_integrity`, `test_skill_catalog_integrity`, `test_movement_rules`): **37** en total. El informe de entorno **enumera los nombres**, no solo el total.
- **`none` y `hold` no son equivalentes.** `none` «no sabe que hay tablero»: elige ataque con `_choose_skill` sin mirar el alcance y apunta a cualquier objetivo; con alcance exigido, `Combat` rechaza la acción (`OUT_OF_RANGE`), el simulador reintenta hasta `max_retries_per_turn` y cae al fallback (Defender). `hold` nunca se mueve, solo ataca a quien tiene a alcance y cuenta `waits`. Son **dos controles distintos**: «protagonista ciego al tablero» y «protagonista que espera deliberadamente». Con alcance exigido, `none` genera `action_result` rechazados que `hold` no.

**Lagunas** (no cubiertas por ningún informe):
1. Los bancos con movimiento de M-2R son anteriores al parche de continuaciones de `GameLoop`; ninguno sobre el árbol final.
2. Ninguna partida real tras ese parche.
3. Solo series de n = 12 con semilla por defecto; faltan N = 300.
4. «Atacar y retirarse» (D8) no es medible con `advance`/`hold`.
5. «Enemigo sobre un cadáver» no se ha visto a mano.
6. El ritmo de presentación con enemigos moviéndose no se ha visto en partida real.

## 3. Principios

1. **Primero medir, después encender.** Nada en `data/` hasta cerrar las mediciones y la decisión de Fernando.
2. **Reversible y por pasos.** Cada paso de activación es un cambio de datos que se deshace con `git restore`; cada paso introduce **una sola modificación relevante**.
3. **Detectar absurdos antes de equilibrar** (spec de IA §12.1).
4. **Bancos comparables.** Misma semilla y mismo binario. `CombatReport` agrupa por `scenario_hash` y **excluye las ejecuciones con `git_dirty`**: las series se ejecutan sobre un árbol **limpio y comprometido**. Una serie con árbol sucio no cuenta.
5. **Las reglas ya viajan en `config.rules`.** Series con reglas distintas tienen `config_hash` distinto (esperado); la política del jugador va en `version.movement_policy` y **no** en el hash.
6. **`kite` y las políticas son pruebas de estrés, no conducta normal de un jugador.** No se equilibra el sistema para impedir que una estrategia deliberadamente especializada sea eficaz.

## 4. Fases internas, con parada

| Fase | Contenido | Parada |
|---|---|---|
| **M-2C.0** | **Solo lectura y verificación.** Entorno, árbol final completo y limpio, referencias reproducidas, enumeración de pruebas, semántica de las políticas, héroes disponibles. **No se amplía el simulador ni el informe en esta fase.** | Informe breve |
| **M-2C.1a** | Herramientas: política `kite`, métricas nuevas en `CombatReport`, comparación emparejada; con sus pruebas | Pruebas en verde y revisión |
| **M-2C.1b** | Series de §5 | — |
| **M-2C.2** | Informe de medidas con recomendación y decisiones (§8) | **Decisión de Fernando y ChatGPT** |
| **M-2C.3** | Activación en datos, paso a paso, con validación manual (§7) | **Parada tras cada paso** |
| **M-2C.4** | Cierre: documentación, líneas base, informe | Validación final |

## 5. Mediciones

### 5.1 M-2C.0 — Entorno, árbol final y referencias
- Clon de `main`. El repositorio **debe contener M-2R** (`iam2r_stagger`, `iam2r_fall`, `iam2r_arena`, `iam2r_continuations`, `_turn_step_id` en `game_loop_system.gd`). Si falta, **se para y se pide a Fernando que lo suba** (a fecha de esta spec, la última revisión pública que he podido ver era M-2B).
- Godot 4.8-stable, `/tmp/base` y `/tmp/work`, importación, y las **34 escenas de IA y las 3 de integridad enumeradas por nombre**, todas en verde.
- **Árbol limpio y comprometido** comprobado (`git status`), porque las series con `git_dirty` no cuentan.
- **Serie de referencia** sobre el árbol final: banco `none` con interruptores vacíos (`--scenario=all --n=50` y `chain_forest_lair --n=60`, semilla 1000), idéntico a la compuerta de M-2R (45.771 eventos, 0 combates con diferencias), explicando 60 frente a 117 como en §2.
- **Documentar la semántica real de `none`, `advance` y `hold`** (§2) con una serie corta que muestre `OUT_OF_RANGE` y `waits`, y **qué héroes** de `creation_bank.json` (`warrior`, `warrior_2h`, `noble`, `hunter`, `herder`, `farmer`, `fisher`, `artist`, `maker`) llevan qué arma y alcance (profesión y `docs/profesiones_tablas_armas.md`). No se da por supuesto.
- **Partida real** en el equipo de Fernando tras el último parche de `GameLoop` (condición previa de A1a, §7); se anota aquí.

### 5.2 Matriz de series (M-2C.1b)
Todas con `--seed-base` fijo, **N = 300**, árbol limpio y un `--label` único. Los interruptores **solo por argumento** (`--enforce-range`, `--ai-movement`), nunca en `data/`. Escenarios: los cinco de `--scenario=all`, `chain_forest_lair` y `chain_forest_lair_nopot`.

| Etapa | `ai_movement_for` | `enforced_for` | Políticas | Qué responde |
|---|---|---|---|---|
| **E0** | vacío | vacío | **solo `none`** | Referencia sobre el árbol final (con interruptores apagados las políticas no cambian nada) |
| **E1a** | `enemy` | vacío | `none`, `advance`, `hold` | La IA enemiga se mueve y nadie exige alcance |
| **E1b** | `enemy,companion` | vacío | `none`, `advance`, `hold` | Añade el movimiento de los compañeros |
| **E2** | `enemy,companion` | `player` | `none`, `advance`, `hold` | Carga sobre el protagonista de tener que llegar |
| **E3** | `enemy,companion` | `player,enemy,companion` | `none`, `advance`, `hold` | Reglas completas |

Activar el alcance a un rol que no se mueve lo deja quieto: **no se mide E2/E3 con `ai_movement_for` vacío** salvo un control corto documentado. `none` y `hold` se informan **por separado** (§2).

### 5.3 Series de armas y política `kite` (D8)
Con E3 y héroes cuyo arma tenga alcance 1, 2, 4 y 8, **tal como los determine la Fase 0**, se ejecutan **`hold`, `advance` y `kite`** para cada héroe, con las mismas semillas. **No se usa `none`** (con alcance exigido no es conducta normal). El informe separa resultados **por héroe y arma**; no agrupa «alcance 1» frente a «alcance 8», porque difieren en profesión, habilidades y características. Se añade al simulador la política de prueba **`kite`** (decisión Q3), definida así:

1. Usa solo `Combat.get_offensive_ranges` filtrado por `attack_order` y el objetivo que ya elegiría el simulador; **no recibe acciones adicionales ni costes distintos**.
2. **Conserva el objetivo que ya ha seleccionado el simulador.** Cada turno, antes de actuar, evalúa las casillas alcanzables con su presupuesto (más la actual) y solo da por válidas aquellas desde las que **ese objetivo sigue a alcance de alguna acción ofensiva utilizable**. Entre ellas elige la que **maximiza la distancia Chebyshev a ese objetivo**; criterio secundario: mayor distancia mínima a los demás oponentes vivos; empate: menor coste, luego `y`, luego `x`. Si la casilla actual ya es válida y ninguna otra mejora la distancia, **se queda**. Determinista, sin RNG. No actúa como selector alternativo de objetivos.
3. Si ninguna casilla mantiene al objetivo a alcance, se comporta como `advance`.
4. **No predice los movimientos enemigos ni consulta resultados futuros.**
5. Se documenta como política de prueba, no como regla ni cambio de IA.

Métricas propias: turnos en que se aleja **y** ataca; turnos en que se aleja pero no puede atacar; daño recibido en esos turnos; combates ganados sin recibir daño.

### 5.4 Métricas y definiciones operativas
Sobre `runs.jsonl` y los `.jsonl` de combate, en `CombatReport` y su CLI (solo herramientas). Se comprueba primero qué dan los eventos actuales (`move`, `action_result` con `reserve`/`skipped`/`reason_code`, `decision`, `combat_start/end`).

| Métrica | Definición |
|---|---|
| Resultados | Victorias, derrotas, huidas y **combates cortados por tope**, por serie. Se dice siempre si cuenta cadenas o combates |
| Rondas | Media y distribución |
| **Rondas hasta el primer ataque** | Desde el inicio del combate hasta el primer `action_result` ofensivo, **indicando quién lo hace** (protagonista, compañero o enemigo) |
| **Turno sin alcanzar objetivo** | Turno de un actor con movimiento habilitado que, al terminar su oportunidad, **no tiene ningún objetivo válido a alcance de ninguna acción ofensiva utilizable**. Se anota el **motivo** cuando se pueda derivar: presupuesto insuficiente, camino bloqueado, sin objetivo, bloqueo por estado (aturdido/`BROKEN`) |
| **Turnos de reserva durante la aproximación** | `defend`/`recover` o `skipped` de un actor **sin oponente a alcance y con acciones ofensivas utilizables** (reserva por distancia). Se separan de la reserva por falta de acción ofensiva utilizable (recursos, cooldown, desarme) |
| Movimiento | Movimientos y celdas por bando y por combate (eventos `move`) |
| Defender en espera | `player.waits` y `player.moves` de `runs.jsonl` |
| Daño | Recibido por protagonista y compañeros **por ronda** y con la tasa de incapacitados (el total está sesgado por la supervivencia); melé frente a distancia |
| `kite` | Las de §5.3 |
| Invariantes del tablero | Combates con dos fichas en una casilla o con un actor vivo sin casilla |

### 5.5 Análisis estadístico (sin convertirlo en un estudio complejo)
El informe da, para cada comparación entre etapas o políticas:
- Tasas de victoria y **diferencia absoluta en puntos porcentuales**.
- **Comparación emparejada por semilla** cuando proceda: misma semilla de combate, mismo reparto inicial; se cuentan los combates que cambian de desenlace (victoria→derrota y derrota→victoria). Como las reglas distintas hacen divergir las tiradas, el emparejado solo se usa como **indicador** de cuántos combates cambian, no como contraste exacto.
- **Unidad de emparejado**: misma **semilla, escenario y posición dentro de la serie**, no el mismo número de registro en dos ficheros. En las cadenas se distingue cadena completa, primer combate y segundo combate; si un combate previo cambia de desenlace, **no se compara** el siguiente (ya no hay correspondencia).
- **Cambios repetidos**: si la diferencia agregada viene de pocos combates o de un patrón visible en muchos (mecanismo en las acciones), se dice.
- **7 puntos** como referencia práctica para no sacar conclusiones precipitadas, **no** como frontera estadística universal. Con N = 300 bajo ese margen se lee por el mecanismo (lección de IA-5c).
- La cadena pasa a **N = 500** solo si un resultado queda cerca de una decisión importante y la variabilidad impide interpretarlo; no para todos los escenarios.

### 5.6 Señales de alarma y criterios (Q1)
**Bloqueantes en cualquier serie:** combates cortados por tope > 0; errores de script o avisos nuevos; dos fichas en una casilla; un actor vivo sin casilla; combates que acaban sin ningún ataque; diferencia con la referencia en la serie apagada.
**A interpretar con los datos (sin aprobado automático):**
- Cadena con **E3 y `advance`** frente a la referencia del 79 % y al rango 75–90 %: se compara, no se aplica como corte.
- **No se impone un suelo de victorias a `hold`**: es una conducta deliberadamente pasiva. Sirve para medir **cuánto cuesta no acercarse**. Una brecha grande `advance`–`hold` **no es un defecto por sí misma**: refleja que el movimiento importa. Lo que se busca es que no resulte absurda ni deje situaciones sin alternativa razonable.
- Ninguna conclusión se apoya solo en una diferencia pequeña de porcentaje.
- Rondas hasta el primer ataque y reserva por distancia: combates excesivamente lentos.
- Con `kite`: si arco (8) o atacar y retirarse permiten ganar sin recibir daño, y si la lanza (2) queda eclipsada. **No se reduce el alcance del arco solo porque sea eficaz**: primero se mide si eclipsa y en qué condiciones.

## 6. M-2C.2 — Informe de medidas y decisiones
`docs/movimiento_m2c_medidas.md`: referencias, matriz por etapa/política/escenario, métricas de §5.4, análisis de §5.5, detección de absurdos, comparación de armas, **una recomendación** (qué activar, en qué orden y con qué valores de datos) y decisiones formuladas para elegir. Sin parches de juego. **Parada.**

## 7. M-2C.3 — Activación en datos
Solo si Fernando lo aprueba tras el informe. **Cada paso es un cambio de datos independiente**, con su validación manual y su parada. **Condición previa de A1a: una partida real, tras el último parche de `GameLoop`, de un combate normal con compañeros y una huida** (sin excepción).

| Paso | Cambio en `data/` | Validación manual de Fernando |
|---|---|---|
| **A1a** | `ai_movement_for: [enemy]` | Los enemigos se acercan antes de atacar; **ritmo** de la fase enemiga (tiempo por ficha, espera entre enemigos, continuidad, legibilidad, tiempo total con varios adversarios); sin avisos; **comprobaciones de cadáveres y de estados (abajo)** |
| **A1b** | `ai_movement_for: [enemy,companion]` | Mira y Piku se mueven; vigilar `protect`/`defensive` (no interpretan órdenes de posición, D3); efecto en la dificultad |
| **A2** | `enforced_for: [player]` | Botones apagados con motivo fuera de alcance; mensajes; línea «Movimiento» con ratón y teclado; Defender y Huir siempre disponibles; el aviso «todavía no limita» desaparece |
| **A3** | `enforced_for: [player,enemy,companion]` | Combate completo; escenarios grandes sin bloqueos |
| **A4** (opcional) | Ajustes de `weapon_range`/`unarmed_range` | Solo si las mediciones lo piden (Q4) |

**Si la partida real previa falla:** si aparecen errores, bloqueos o comportamientos incorrectos ligados al parche de continuaciones, **se detiene M-2C.3**; se documenta y se determina si es regresión del parche o cuestión del movimiento; no se activa `ai_movement_for` en producción hasta resolverlo; y no se aprovecha M-2C para corregir otros problemas de `GameLoop` sin una decisión nueva.
**Comprobaciones manuales de A1a (cadáveres):** un enemigo se desplaza sobre una casilla que ocupaba un cadáver; el cadáver queda oculto mientras haya una ficha viva encima; al salir, reaparece si sigue correspondiendo; la ficha viva conserva selección y respuesta al ratón.
**Comprobaciones de estados** (también en las series): enemigo `BROKEN` que **puede** huir; enemigo `BROKEN` que **no puede** huir; enemigo aturdido que no se mueve y gasta el aturdimiento; grupo aturdido en emboscada. Se distingue una **inmovilidad correcta** de un **bloqueo de turno**. M-2B decidió que un `BROKEN` no se mueve; no se reabre.
La lista de M-2B (`docs/movimiento_m2b_informe.md` §6) se amplía con estos puntos.

## 8. Decisiones (resueltas con ChatGPT; Fernando confirma)

| Q | Decisión |
|---|---|
| **Q1** Equilibrio | Bloqueantes técnicos obligatorios; la cadena E3+`advance` se compara con el 79 % y el rango 75–90 % sin corte automático; **sin suelo para `hold`**; ninguna conclusión por una diferencia pequeña |
| **Q2** Compañeros | **Se separan** de los enemigos (A1a y A1b; E1a y E1b) |
| **Q3** `kite` | **Aprobada**, como política de prueba (§5.3) |
| **Q4** Ajustes | Solo `weapon_range` y `unarmed_range`; nunca presupuesto de movimiento, fórmula, planificador, perfiles de IA ni selector de objetivos. Si no basta, se documenta para una fase posterior |
| **Q5** Ritmo | **Primero se observa** en la partida real de A1a y después se decide; se miran antes `CombatMovementTiming` y `presentation_hold_max_seconds` (presentación); sin ajuste de velocidad nuevo |
| **Q6** N | **300**; 500 solo para la cadena si un resultado queda cerca de una decisión |
| **Q7** Orden | A1a → A1b → A2 → A3 → A4 |

## 9. Compuerta de cierre de M-2C
1. Entorno y árbol final verificados (34 escenas + 3 de integridad, enumeradas); referencia `none` reproducida.
2. Series de §5.2 y §5.3 sobre árbol limpio, sin ninguna señal bloqueante.
3. Informe de medidas aprobado y decisiones tomadas.
4. Activación por pasos, cada uno validado por Fernando en partida real.
5. Con las reglas encendidas en datos, varias pruebas de M-2A/M-2B/M-2R fallan a propósito (M-2B informe §6). Se entrega una **tabla** con: nombre de la prueba, interruptor que provoca la incompatibilidad, motivo por el que deja de ser válida y qué otra prueba cubre ese comportamiento con la configuración activa. Se ejecutan con los interruptores como argumento; no se tocan sin aprobación.
6. Líneas base nuevas por etapa y política, **sin borrar** las de M-1C ni la de M-2R `none`.
7. Documentación al día (un párrafo por spike) y corrección de las incoherencias señaladas: línea de moral rota de `movimiento_m2r_informe.md` §7, cita de «pendiente Windows» en el informe de continuaciones y las cifras de la cadena (cadenas frente a combates).
8. Informe `docs/movimiento_m2c_informe.md`.

## 10. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Series con árbol sucio quedan fuera del informe | Principio 4; comprobación en M-2C.0 |
| R2 | Encender sin partida real tras el parche de continuaciones | Condición previa de A1a |
| R3 | Brechas extremas `advance`/`hold` | Se interpretan como coste de la pasividad, no como defecto, salvo absurdo o ausencia de alternativa |
| R4 | `none` y `hold` se confunden en el análisis | Se informan por separado; semántica documentada en M-2C.0 |
| R5 | Órdenes de Mira chocan con el movimiento | A1a y A1b separados; D3 limitación provisional |
| R6 | Pruebas existentes fallan con interruptores encendidos | §9.5 |
| R7 | `kite` demasiado bueno o interpretado como regla | Principio 6; no se equilibra para anularlo |
| R8 | Hallazgos de índices de `GameLoop` (doble avance, muerte en la ventana de espera) | Sin vía real hoy; M-2C no añade fuentes de daño; se vigilan avisos |
| R9 | Resolución estadística insuficiente | N = 300, lectura por mecanismo, 500 para la cadena si hace falta |
| R10 | Ritmo lento de la fase enemiga | Q5, partida real de A1a |
| R11 | Una inmovilidad correcta se confunde con un bloqueo | Comprobaciones de estados de §7 |
| R12 | Ampliar herramientas antes de verificar el árbol | M-2C.0 es de solo lectura |
