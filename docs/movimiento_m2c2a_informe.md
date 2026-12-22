# Athelia — M-2C.2a: extracción de métricas de los datos existentes (informe)

Fecha: 2026-12-22. Aporta datos para la pregunta P1/P2 de `movimiento_m2c_medidas.md`. **No decide A3.** Sin series nuevas, sin cambios en `core/`, `data/`, IA ni telemetría, sin interruptores activados.

## 0. Resumen

- **Lectura de los datos: en el salto de E2 a E3 predomina la pérdida de turnos de ataque de los enemigos.** El movimiento por sí solo (E1b/E2) aporta poco frente a E0; la ganancia aparece al exigir alcance a enemigos y compañeros, y los enemigos pierden más que los compañeros. No es separable cuánto de esa pérdida es «la IA lo hace mal» y cuánto es la geometría que impone la regla.
- El protagonista **no actúa mejor** en E3: ataca menos por turno y por ronda que en E0 (frente a E2 apenas cambia). Lo que sí cambia es que recibe menos daño.
- No hizo falta ejecutar E0 con muestreo.
- Aparecieron dos límites de los datos que no se conocían (§2.3): la defensa del protagonista no genera evento, y las filas de muestreo de la IA se leen con el turno ya cerrado.

## 1. Commit, comprobaciones previas y pruebas

- Base: `40eb70a`. Series ejecutadas en `877e08d` (E0 y E3 `none` en `71e772c`), todas con `git.clean = true`.
- El trabajo se hizo sobre un clon de `40eb70a`. `git status` en Windows (Fernando): rama al día con `origin/main` y, como cambios, solo los ficheros de este encargo.
- Verificación contra M-2C.1b: las **victorias de las 24 series coinciden** (E0 1437/131/9, E1b `advance` 1429/141/12, E3 `advance` 1454/159/40, E3 `hold` 757/6/0, etc.; orden all/chain/nopot) y los **movimientos por bando coinciden con `report.json`** en todas.
- 20.364 combates leídos; 0 sin `combat_end`, 0 turnos duplicados, 0 líneas ilegibles, 0 violaciones de tablero.
- Pruebas: `test/iam2c2a_extract_test.tscn`, 32 OK. `combat_compare.gd` solo se refactorizó (`match_runs`), su prueba sigue en 48 OK.
- Batería en Linux (Godot 4.8): **38 escenas de IA** (37 previas y la nueva) y las **3 de integridad en verde**, 0 errores de script.
- Batería de IA en Windows: 37 de 38 en verde, 0 errores de script. Falló una comprobación de `iam2r_continuations` (31 OK, 1 fallo: `wait_presentation vuelve al soltar la retención`, 70 ms frente a un mínimo de 80). Es una medida de tiempo sobre código que este encargo no toca; causa probable, no verificada: el temporizador avanza por fotogramas y la medida usa el reloj real. Repetida sola, pasa (32 OK, 0 fallos). Las 3 de integridad no se ejecutaron en Windows.
- `run_m2c2a.ps1` en Windows: 24 series extraídas. Sus tablas coinciden con las de Linux salvo dos celdas que difieren en la última cifra por redondeo (81,3/81,2 y 14,13/14,12).

## 2. Cobertura y fuentes

### 2.1 Definiciones

Turno = `action_result` final (OK o SKIPPED) de un actor en una ronda; STALE y ERROR no cuentan. Categorías excluyentes, en este orden: huida, omitido por estado, ataca / se mueve y ataca, se mueve y no ataca, reserva por distancia, reserva sin ofensiva, otro (defensa o recuperación quieto pudiendo atacar, o sin exigencia de alcance). «Combates» = un log; en cadenas, un combate por paso.

### 2.2 Tabla de cobertura

| Métrica | Disponible | Fuente | Límite |
|---|---|---|---|
| A. Categorías de turno enemigo | Sí | eventos + muestreo | La reserva por distancia de los turnos `SKIPPED` se **deduce** (§2.3) |
| A. Motivo por el que un enemigo fuera de alcance no se mueve | **No disponible** | — | El muestreo de IA no conserva presupuesto ni ruta previos |
| B. Categorías, turnos previos y primer ataque | Sí | eventos; muestreo para las defensas del protagonista | E0 sin muestreo (no tiene defensas) |
| C. Daño por ronda, incapacitados, melé/distancia | Sí | eventos | **0 % de daño a distancia** en estas 24 series: la comparación no aplica (ningún ataque con etiqueta `ranged`) |
| D. Pares E3 `advance` / E0 | Sí | `combat_compare` + eventos | Los grupos por desenlace están condicionados al resultado |
| E. Cadenas | Sí | `runs.jsonl` | Cifras de series, no de pares |
| F1, F2, F4 | Sí | eventos, muestreo del protagonista, `series.csv` | — |
| F3 | Solo lectura de código | `sim_player.gd` | No se puede repartir los 1853 movimientos entre sus dos vías |

### 2.3 Qué cubre `sampling.jsonl` y sus límites

Existe en todas las series salvo E0. Por turno de un actor con movimiento habilitado: casilla, presupuesto, oponentes a alcance, acciones ofensivas utilizables, movimientos y motivo. Comprobado en datos y código:

1. **La defensa del protagonista no emite `action_result`.** Solo aparece la cancelada por aturdimiento. Sin corregirlo, en E1b `hold` faltaban ~22.000 turnos. Se reconstruyen como «fila de muestra sin resultado». `runs.jsonl` confirma el recuento en las series sin cadenas; en las cadenas su contador es menor que las filas y no se usó. En E0 no hay ninguna defensa.
2. **Las filas de la IA se leen con el turno ya cerrado** (`GameLoopSystem` está conectado antes a `combat_action_requested`). `budget_left` sale 0; `offensive` refleja el cooldown recién puesto (de ahí ~90 % de `no_offensive_action` en Mira); `moved` arrastra movimientos de turnos sin fila. De la IA solo se usan `in_range` y `offensive`, y solo en turnos sin ataque. Los motivos agregados y los contadores `reserve_distance` / `reserve_no_offense` de la IA **no deben citarse**; M-2C.1b y M-2C.2 no los citan.
3. **Turnos `SKIPPED no_candidates`** (solo con alcance exigido a la IA): no tienen fila. Todos tenían stamina suficiente (≥ 31,5; el ataque más caro cuesta 15), cero candidatas y solo `flee` descartada. Se cuentan como reserva por distancia **deducida** y se muestran en columna aparte.

**E0 sin muestreo:** no se le exige alcance a nadie, así que no puede haber reserva por distancia y los turnos se clasifican con los eventos (`decision.candidates`). Por eso no se pidió ejecutar E0 con `--sampling=on`.

## 3. Resultados

Las tablas completas, por serie y escenario, están en `_m2c2a\tablas.md` (§6).

### A. Oportunidades de actuar de los enemigos (grupo `all`, 1500 combates)

| Serie | Turnos/combate | % ataca (quieto + movido) | % mueve y no ataca | % reserva por distancia | % otro | % estado + huida | Ataques/combate | Ataques/ronda | Ataques/turno |
|---|---|---|---|---|---|---|---|---|---|
| E0 `none` | 38,12 | 85,7 | 0,0 | 0,0 | 9,7 | 4,5 | 32,68 | 2,882 | 0,857 |
| E1a `advance` | 39,65 | 85,8 | 1,7 | 0,0 | 8,2 | 4,4 | 34,00 | 2,931 | 0,857 |
| E1b = E2 `advance` | 40,30 | 85,5 | 1,6 | 0,0 | 8,6 | 4,4 | 34,44 | 2,948 | 0,854 |
| E1b `hold` | 69,71 | 87,4 | 1,5 | 0,0 | 8,9 | 2,1 | 60,93 | 3,226 | 0,874 |
| **E3 `advance`** | 44,83 | **73,8** | **7,2** | **5,3** | 9,6 | 4,1 | 33,07 | **2,656** | **0,738** |
| E3 `hold` | 72,40 | 77,1 | 8,4 | 4,0 | 9,0 | 1,5 | 55,85 | 3,151 | 0,771 |
| E3 `none` | 79,77 | 76,3 | 7,6 | 5,5 | 9,1 | 1,4 | 60,89 | 3,241 | 0,763 |

- Los ataques **por combate** apenas cambian (32,7 → 33,1) porque los combates duran más; por turno bajan un 14 % y por ronda un 8 %.
- De la reserva por distancia de E3 `advance` (5,3 % de los turnos), unos 2,2 puntos salen del muestreo y 3,2 se deducen de `SKIPPED` (la suma difiere por redondeo).

E3 `advance` por escenario frente a E0 (ataques por turno enemigo; reserva + mueve sin atacar):

| Escenario | E0 | E3 | Turnos enemigos sin llegar (E3) | Victorias netas E3 − E0 (de 300) |
|---|---|---|---|---|
| `forest_ambush` | 0,950 | 0,773 | 17,1 % | **+12** |
| `lair_alerted` | 0,879 | 0,711 | 18,4 % | **+7** |
| `lair_stealth` | 0,768 | 0,731 | 4,7 % | −2 |
| `weak_warriors_3` | 0,753 | 0,683 | 9,2 % | 0 (ya 100 %) |
| `wolves_3` | 0,946 | 0,867 | 7,8 % | 0 (ya 100 %) |

### B. Protagonista y compañeros (grupo `all`)

| Serie | Prota: ataques/turno · por ronda | Prota: se mueve y no ataca | 1.er ataque prota (ronda) | Comp: ataques/turno · por ronda | Comp: se mueve y no ataca | 1.er ataque comp (ronda) | Quién ataca primero |
|---|---|---|---|---|---|---|---|
| E0 `none` | 0,982 · 0,953 | 0 % | 1,20 | 0,978 · 0,936 | 0 % | 1,20 | prota 1200, enemigo 300 |
| E1a `advance` | 0,912 · 0,894 | 7,0 % | 2,00 | 0,978 · 0,936 | 0 % | 1,20 | comp 1200, enemigo 300 |
| E1b = E2 `advance` | 0,912 · 0,890 | 7,0 % | 2,00 | 0,978 · 0,930 | 0 % | 1,20 | comp 1200, enemigo 300 |
| E3 `advance` | 0,919 · 0,910 | 6,5 % | 2,00 | 0,909 · 0,854 | 6,8 % | 2,00 | enemigo 1190, prota 310 |

En `chain` y `nopot` el patrón es el mismo (tablas completas).

### C. Daño por ronda e incapacitados

| Serie (grupo) | Infligido/ronda: prota · comp · enemigos | Recibido/ronda: prota · comp | Incapacitados por 100 combates: prota · comp |
|---|---|---|---|
| E0 (`all`) | 9,05 · 16,11 · 5,66 | 2,83 · 2,83 | 4,2 · 6,6 |
| E2 (`all`) | 9,04 · 15,52 · 5,59 | 2,70 · 2,89 | 4,7 · 7,2 |
| E3 `advance` (`all`) | 9,00 · 14,13 · **4,85** | **2,08** · 2,76 | 3,1 · 7,5 |
| E0 (`chain`) | 9,39 · 13,24 · 7,66 | 4,23 · 3,42 | 29,0 · 38,3 |
| E3 `advance` (`chain`) | 9,39 · 11,49 · 6,03 | 3,31 · 2,73 | 23,7 · 39,5 |
| E0 (`nopot`) | 8,39 · 14,65 · 8,04 | 4,02 · 4,01 | 49,9 · 52,3 |
| E3 `advance` (`nopot`) | 8,53 · 13,23 · 6,24 | 3,10 · 3,15 | 43,7 · 47,2 |

El protagonista inflige lo mismo por ronda; los compañeros y los enemigos infligen menos. En `all`, el daño recibido por el protagonista cae un 27 % y el del compañero un 2 %: el reparto de golpes cambia a favor del protagonista.

### D. Pares E3 `advance` frente a E0

**Todos los pares (`all`, 1500), media por combate, E0 → E3:**

| Medida | Todos | derrota→victoria (57) | victoria→derrota (40) | victoria→victoria (1397) |
|---|---|---|---|---|
| Turnos enemigos sin ataque | 5,4 → 11,8 | 6,7 → 18,5 | 8,5 → 21,2 | 5,3 → 11,2 |
| Ataques enemigos | 32,7 → 33,1 | 67,5 → 49,1 | 50,8 → 69,8 | 30,6 → 31,2 |
| Ataques del protagonista | 10,8 → 11,3 | 12,9 → 14,7 | 14,1 → 16,6 | 10,6 → 11,0 |
| Daño recibido protagonista | 32,1 → 25,9 | 75,0 → 39,0 | 50,2 → 75,0 | 29,7 → 23,8 |
| **3 primeras rondas:** ataques por turno enemigo | 0,87 → 0,60 | 0,91 → 0,54 | 0,87 → 0,51 | 0,87 → 0,61 |
| 3 primeras rondas: daño de enemigos | 23,4 → 14,4 (−38 %) | 39,7 → 18,9 | 33,4 → 19,9 | 22,3 → 14,1 |
| 3 primeras rondas: daño de aliados | 75,3 → 57,4 (−24 %) | 53,8 → 56,8 | 72,4 → 46,9 | 76,4 → 57,7 |

**Respuesta a la pregunta:** ambas partes actúan menos al principio, y los enemigos pierden más. En los pares que pasan a victoria hay menos ataques enemigos **y** más daño de aliados; en los que pasan a derrota, lo contrario. Esos dos grupos están condicionados al desenlace (quien gana recibe menos ataques porque acaba antes), así que no prueban causa. La columna «Todos» y la ventana de 3 rondas son las menos sesgadas.

Cadenas, segundo combate (278 pares con el mismo desenlace en el primero; 70 pasan a victoria, 52 a derrota): ataques por turno enemigo en las 3 primeras rondas 0,93 → 0,49; daño temprano de enemigos 41,3 → 18,3; de aliados 76,7 → 58,7. Los pares por escenario están en las tablas.

### E. Cadenas: de dónde sale el +9,3

Δ = (p1B − p1A)·p2A + p1B·(p2B − p2A).

| Grupo | Serie | p1 E0 → B | p2 E0 → B | Δ | del 1.er combate | del 2.º |
|---|---|---|---|---|---|---|
| `chain` | E2 `advance` | 94,3 → 93,7 | 46,3 → 50,2 | +3,3 | −0,3 | +3,6 |
| `chain` | **E3 `advance`** | 94,3 → 98,3 | 46,3 → 53,9 | **+9,3** | +1,9 | **+7,5** |
| `nopot` | E2 `advance` | 94,3 → 93,7 | 3,2 → 4,3 | +1,0 | −0,0 | +1,0 |
| `nopot` | **E3 `advance`** | 94,3 → 98,3 | 3,2 → 13,6 | **+10,3** | +0,1 | **+10,2** |

### F. Hipótesis

1. **E1b `hold`: el protagonista se queda sin objetivo — CONFIRMADA.** En `all`, 78,6 % de sus turnos son quieto y sin nadie a alcance (motivo `blocked`: la política no mueve); solo llega a atacar en el 43,1 % de los combates, mientras el compañero ataca desde la ronda 1,2.
2. **E1a `advance` sin exigir alcance: gasta un turno moviéndose y pierde el primer ataque — CONFIRMADA.** Primer ataque en ronda 2,00 (E0: 1,20), 1,00 turnos previos, todos con movimiento; 10,37 ataques por combate (E0: 10,81). La causa es la política del simulador, que solo ataca a quien tiene a alcance aunque `Combat` no lo exija. Las victorias en `all` no cambian (1437).
3. **`kite` con `iron_sword` — NO CONCLUYENTE para los 1853.** La lectura de `_kite` confirma las 0 retiradas: con alcance 1 toda casilla válida está a distancia ≤ 1 del objetivo, que nunca puede aumentar, y el criterio secundario (distancia mínima a los demás) sí permite recolocarse. Pero `moves_made` también cuenta la vía de respaldo (`_advance` cuando no hay nadie a alcance), y la lectura no reparte los 1853 entre las dos.
4. **Combates sin ningún ataque — REFUTADA: 0** en las 24 series. 0 combates cortados. Rondas máximas observadas: 44 (E1b `hold` y E3 `none`, `all` / cadenas). Señal de §5.6 no tabulada antes y ya cubierta.

## 4. Qué lectura respaldan los datos

**Predomina la pérdida de turnos de ataque enemigos**, en el sentido siguiente:

1. **E1b = E2 (tablas y resultados idénticos):** exigir alcance solo al protagonista no cambia nada con `advance`, porque el simulador ya se restringe solo. Así, E2 → E3 aísla «exigir alcance a enemigos y compañeros».
2. Con todos moviéndose pero sin esa exigencia (E2), la ganancia sobre E0 es pequeña: `all` 1437 → 1429, `chain` +3,3, `nopot` +1,0.
3. De E2 a E3: `all` 1429 → 1454, `chain` 141 → 159, `nopot` 12 → 40 (+1,7, +6,0 y +9,3 puntos; `all` y `chain` quedan bajo la referencia de 7 puntos de la spec §5.5, así que se leen por el mecanismo). En `all`, los ataques por turno caen: enemigos 0,854 → 0,738 (−14 %), compañero 0,978 → 0,909 (−7 %), protagonista 0,912 → 0,919. El daño por ronda: enemigos −13 %, compañero −9 %, protagonista igual.
4. La ganancia se concentra donde los enemigos pierden turnos al principio (`forest_ambush`, `lair_alerted`); `lair_stealth`, sin esa pérdida temprana, no gana.

**Lo que no se separa:** la parte «efecto táctico» y la parte «la IA pierde turnos» no son independientes. Acercarse gastando un turno es consecuencia de la regla; quedarse quieto fuera de alcance (5,3 % de los turnos enemigos) puede ser aglomeración legítima alrededor de dos objetivos o un límite del planificador, y los datos no lo distinguen. E2 → E3 cambia a la vez enemigos y compañero, así que tampoco se separan entre sí. El protagonista no muestra un aprovechamiento propio del alcance: sus ataques por ronda quedan por debajo de E0 (0,953 → 0,910) y apenas suben frente a E2 (0,890).

## 5. Límites

- En la consola de PowerShell los acentos de `run_m2c2a.ps1` salen mal (`Extra├¡da`); las tablas en disco son correctas.
- E0 sin muestreo; muestreo de IA parcialmente inservible (§2.3).
- La reserva por distancia de `SKIPPED` es una deducción, no un dato registrado.
- `advance` es una política del simulador: pierde la ronda 1 moviéndose incluso cuando no se le exige (E1a/E1b). Un jugador real podría jugar de otra forma.
- La matriz usa el héroe por defecto y no registra ataques a distancia: nada de esto dice qué pasa con lanza, jabalina o arco.
- Grupos por desenlace de D sesgados por construcción. Sin contraste estadístico: el emparejado por semilla es un indicador (§5.5 de la spec).

## 6. Dónde están las tablas y cómo reproducirlas

```powershell
.\test\run_m2c2a.ps1 -Godot "C:\ruta\godot.windows.opt.tools.64.exe"
```

Salida en `%APPDATA%\Godot\app_userdata\Athelia_Desa\logs\combat_sim\_m2c2a\`: `tablas.md`, `metricas.json` y `cache\`. Solo lee las series (los `.zip` sin descomprimirlos). Las tablas de esta ejecución se entregan junto al informe como `movimiento_m2c2a_tablas.md`.

Herramientas: `test/tools/combat_extract.gd` (lógica pura), `combat_extract_tables.gd`, `combat_extract_cli.gd`; emparejado con `CombatCompare.match_runs`.

## 7. Pendiente en Windows

1. `git add` y `git commit` (sin push).
