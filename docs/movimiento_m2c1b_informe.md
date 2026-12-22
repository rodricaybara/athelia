# M-2C.1b — Informe de cierre: series de medición N=300

Fecha de cierre: 2026-12-22. Godot 4.8.stable.steam.6b1d9928d. Solo datos: sin interpretación y sin recomendaciones de qué encender (eso es M-2C.2, con parada de Fernando).

## 1. Alcance y commits

- Matriz de 39 series (E0 con una política; E1a, E1b, E2 y E3 con `none`, `advance` y `hold`; grupos `all`, `chain_forest_lair` y `chain_forest_lair_nopot`) más 24 series de armas y `kite` (4 héroes × `hold`/`advance`/`kite` × `wolves_3`/`forest_ambush`, reglas E3). N=300 en todas.
- Tocado: solo `test/` y `test/tools/`. Sin `core/`, sin `data/`, sin IA, sin eventos nuevos. Ninguna serie con `--allow-dirty`.
- Commits: primera tanda `71e772c`; series repetidas `877e08d` (4 `advance_all` y `W_hold_warrior_iron_sword_forest_ambush`); comparaciones y Fase A en `85d2eb4`. La columna `Commit` de `series.csv` da el de cada serie.
- Unidades: `all` son 1500 combates (5 escenarios × 300); `chain` y `nopot` son 300 cadenas; armas, 300 combates. Eventos del runner, sin `combat_start`.

## 2. Herramientas añadidas

- `test/tools/combat_compare.gd` y `combat_compare_cli.gd`: comparación emparejada B−A en puntos con error estándar emparejado, victoria→derrota, derrota→victoria y veredicto («no concluyente» por debajo de 7 puntos; 7 es referencia práctica, no prueba estadística). Escribe `compare.md/json`.
- Unidad de emparejado: clave `escenario#índice`; semilla `seed_base + índice`; en cadenas el paso k usa `run_seed + k*100000` y `runs.jsonl` guarda la del último paso jugado, que la herramienta deshace. Misma clave con distinta semilla no se empareja. Niveles de cadena: `run`, `first`, `second` (el segundo solo si el primero acabó igual).
- `test/iam2c1b_compare_test.gd/.tscn`: 48 OK.
- `test/run_m2c1b.ps1`: fases `Medir`, `Series`, `Armas`, `Comparar`, `Comprimir`; reanudable; escribe `_m2c1b\series.csv`, `bloqueantes.txt` y logs; reintenta solo si el código de salida es distinto de 0 o el resumen está incompleto.
- Arreglo en `test/tools/combat_report.gd` (existente): `_read_action` ignora un `action_result` con `action_id` nulo.

## 3. Fase A

| Punto | Resultado |
|---|---|
| A.1 Árbol limpio | Cumplido |
| A.2 Batería de tests | 0 fallos y 0 errores de script en toda la batería |
| A.2 Importación doble | Sin confirmar (salida no aportada) |
| A.3 Frente a la Fase A (`30241e0`) | 0 cambios: 50 combates por escenario y 60 cadenas |
| A.3 Mismo commit dos veces | 0 cambios en 250 combates; rondas medias idénticas |
| A.3 Orden de `conditions` | No medido |
| A.4 Muestreo activado/desactivado | 0 cambios en 250 combates; 244,8 s frente a 246,7 y 248,1 s |
| A.5 `none` en E2/E3 con n=10 | No ejecutado; lo cubren las series N=300 |
| A.6 `kite` informativo | Respondido con las series (apartado 6) |
| A.7 Unidad de emparejado | Documentada (apartado 2) |
| A.8 Tiempo y disco | Con N=50: `all` ≈260 s y 70 MB; `chain` ≈130 s y 34 MB. Real: matriz ≈442 min + 418 min de repetición; armas 106 min. Tamaño real en disco no medido |

## 4. Series

Cero combates cortados, cero `player_stuck`, cero violaciones y cero bloqueantes en las 63 series finales.

| Serie | Victorias `all` (de 1500) | `chain` (de 300) | `nopot` (de 300) | Rechazos `all`/`chain`/`nopot` |
|---|---|---|---|---|
| E0 | 1437 | 131 | 9 | 0 |
| E1a `none` | 1437 | 131 | 9 | 0 |
| E1a `advance` | 1437 | 138 | 15 | 0 |
| E1a `hold` | 1388 | 117 | 4 | 0 |
| E1b `none` | 1437 | 131 | 9 | 0 |
| E1b `advance` | 1429 | 141 | 12 | 0 |
| E1b `hold` | 1103 | 60 | 1 | 0 |
| E2 `none` | 1095 | 61 | 1 | 91 536 / 15 736 / 8 788 |
| E2 `advance` | 1429 | 141 | 12 | 0 |
| E2 `hold` | 1103 | 60 | 1 | 0 |
| E3 `none` | 763 | 3 | 0 | 75 404 / 10 948 / 7 764 |
| E3 `advance` | 1454 | 159 | 40 | 0 |
| E3 `hold` | 757 | 6 | 0 | 0 |

Referencia (Q8): E0 de esta misma tanda, no el 79 % ni el rango 75–90 %.

## 5. Comparaciones emparejadas frente a E0

### 5.1 Combates sueltos (% de victorias; dif. en puntos ±EE)

`weak_warriors_3` y `wolves_3`: 100 % → 100 % en todas las series. E0: `forest_ambush` 94,3 · `lair_alerted` 89,0 · `lair_stealth` 95,7.

| Serie | `forest_ambush` | `lair_alerted` | `lair_stealth` |
|---|---|---|---|
| E1a/E1b `none` | 94,3 (0) | 89,0 (0) | 95,7 (0) |
| E1a `advance` | 92,3 (−2,0 ±1,1) | 89,3 (+0,3 ±2,5) | 97,3 (+1,7 ±1,5) |
| E1a `hold` | 90,3 (−4,0 ±2,2) | 84,0 (−5,0 ±2,7) | 88,3 (−7,3 ±2,1) supera 7 |
| E1b/E2 `advance` | 93,7 (−0,7 ±1,2) | 87,3 (−1,7 ±2,6) | 95,3 (−0,3 ±1,7) |
| E1b/E2 `hold` | 66,3 (−28,0 ±3,0) supera | 50,0 (−39,0 ±3,4) supera | 51,3 (−44,3 ±3,2) supera |
| E2 `none` | 64,3 (−30,0 ±3,0) supera | 50,7 (−38,3 ±3,3) supera | 50,0 (−45,7 ±3,1) supera |
| E3 `advance` | 98,3 (+4,0 ±1,5) | 91,3 (+2,3 ±2,4) | 95,0 (−0,7 ±1,6) |
| E3 `hold` | 28,0 (−66,3 ±2,9) supera | 16,7 (−72,3 ±2,8) supera | 7,7 (−88,0 ±1,9) supera |
| E3 `none` | 27,3 (−67,0 ±2,9) supera | 18,0 (−71,0 ±2,8) supera | 9,0 (−86,7 ±2,0) supera |

E2 `advance` y `hold` son idénticas a E1b en resultados, rondas, movimientos y eventos.

### 5.2 Cadenas, nivel `run` (% de cadenas ganadas; dif. ±EE)

E0: `chain` 43,7 %, `nopot` 3,0 %.

| Serie | `chain` | `nopot` |
|---|---|---|
| E1a/E1b `none` | 43,7 (0) | 3,0 (0) |
| E1a `advance` | 46,0 (+2,3 ±3,5) | 5,0 (+2,0 ±1,5) |
| E1a `hold` | 39,0 (−4,7 ±4,0) | 1,3 (−1,7 ±1,2) |
| E1b/E2 `advance` | 47,0 (+3,3 ±3,6) | 4,0 (+1,0 ±1,5) |
| E1b/E2 `hold` | 20,0 (−23,7 ±3,6) supera | 0,3 (−2,7 ±1,0) |
| E2 `none` | 20,3 (−23,3 ±3,6) supera | 0,3 (−2,7 ±1,0) |
| E3 `advance` | 53,0 (+9,3 ±3,9) supera | 13,3 (+10,3 ±2,3) supera |
| E3 `hold` | 2,0 (−41,7 ±3,0) supera | 0,0 (−3,0 ±1,0) |
| E3 `none` | 1,0 (−42,7 ±2,9) supera | 0,0 (−3,0 ±1,0) |

Primer combate de la cadena (`first`): E1a `advance` 94,3 → 92,3; E1a `hold` → 90,3; E1b/E2 `hold` → 66,3; E2 `none` → 64,3; E3 `advance` → 98,3; E3 `hold`/`none` → 28,0 / 27,3. Segundo combate (`second`) condicionado al primero: en `compare.json`.

### 5.3 Rondas medias y primer ataque (`all`)

Orden: `forest_ambush` / `lair_alerted` / `lair_stealth` / `weak_warriors_3` / `wolves_3`.

| Serie | Rondas | Primer ataque |
|---|---|---|
| E0 y E1a `none` | 13,2 / 14,3 / 16,0 / 7,2 / 6,1 | jugador, ronda 1 |
| E1a `advance` | 13,1 / 13,9 / 16,7 / 7,7 / 6,6 | compañero, ronda 1 |
| E1a `hold` | 15,3 / 17,4 / 18,6 / 9,0 / 7,9 | compañero, ronda 1 |
| E1b/E2 `advance` | 13,3 / 14,4 / 16,5 / 7,6 / 6,6 | compañero, ronda 1 |
| E1b/E2 `hold` | 22,5 / 22,2 / 26,6 / 12,3 / 10,7 | compañero, ronda 1 |
| E2 `none` | 22,8 / 22,7 / 27,1 / 12,3 / 10,7 | jugador (`forest_ambush`), compañero (resto) |
| E3 `none` | 19,9 / 23,0 / 25,7 / 13,7 / 11,6 | jugador; enemigo; compañero (ronda 2); enemigo 281 + compañero 19; enemigo |
| E3 `advance` | 13,7 / 16,0 / 17,4 / 8,1 / 7,1 | enemigo; enemigo; jugador (ronda 2); enemigo 290 + jugador 10; enemigo |
| E3 `hold` | 19,7 / 21,3 / 22,2 / 13,7 / 11,6 | compañero (ronda 2); enemigo; compañero (ronda 2); enemigo 281 + compañero 19; enemigo |

Movimiento: el jugador no se mueve en E0, E1a `none` ni en ninguna `hold`; con `advance` se mueve entre 300 y 780 veces por escenario en E1b/E2 y entre 366 y 801 en E3. Los enemigos se mueven en todas las series con la bandera encendida. Reservas de aliados: 0 en todas; reservas de enemigos en E3: entre 300 y 1976.

## 6. Armas y `kite` (reglas E3, 300 combates, 0 cortados, 0 stuck)

El rango 2 (`enchanted_spear`) se puede comparar de forma controlada; los rangos 4 y 8 (`javelin`, `shortbow`) y `iron_sword` quedan condicionados por el reparto de posiciones del simulador.

| Héroe + arma | Escenario | `hold` | `advance` | `kite` |
|---|---|---|---|---|
| `warrior` + `iron_sword` | `wolves_3` | 300 | 300 | 300 |
| | `forest_ambush` | 33 | 286 (+84,3 ±2,2) | 219 (+62,0 ±3,1) |
| `warrior` + `enchanted_spear` | `wolves_3` | 300 | 300 | 300 |
| | `forest_ambush` | 71 | 286 (+71,7 ±2,8) | 189 (+39,3 ±3,9) |
| `herder_throw` + `javelin` | `wolves_3` | 300 | 300 | 300 |
| | `forest_ambush` | 126 | 240 (+38,0 ±3,5) | 170 (+14,7 ±3,9) |
| `hunter` + `shortbow` | `wolves_3` | 300 | 300 | 300 |
| | `forest_ambush` | 177 | 177 (0) | 156 (−7,0 ±2,9) |

Rondas, movimientos del jugador y métricas de `kite` (retira y ataca / retira sin atacar / daño tras retirada):

| Héroe + arma, escenario | Rondas `hold`/`advance`/`kite` | Mov. jugador | `kite` |
|---|---|---|---|
| `iron_sword`, `wolves_3` | 11,7 / 8,2 / 8,2 | 0 / 736 / 736 | 0 / 0 / 0 |
| `iron_sword`, `forest_ambush` | 20,4 / 16,7 / 18,7 | 0 / 334 / 1853 | 0 / 0 / 0 |
| `enchanted_spear`, `wolves_3` | — / — / 8,0 | — / — / 803 | 300 / 0 / 0 |
| `enchanted_spear`, `forest_ambush` | 22,2 / 16,6 / 21,1 | 0 / 300 / 3751 | 2903 / 0 / 7430 |
| `javelin`, `wolves_3` | — / — / 7,4 | — / — / 600 | 300 / 0 / 0 |
| `javelin`, `forest_ambush` | 14,8 / 14,5 / 15,9 | 0 / 300 / 2802 | 2083 / 0 / 7219 |
| `shortbow`, `wolves_3` | 7,2 / 7,2 / 7,2 | 0 / 0 / 600 | 600 / 0 / 0 |
| `shortbow`, `forest_ambush` | 14,2 / 14,2 / 16,8 | 0 / 0 / 2592 | 2494 / 0 / 8838 |

Hechos sin interpretar:
- `kite` con `iron_sword` tiene métricas de retirada a 0 en las dos series; en `wolves_3` sus rondas, movimientos y eventos coinciden con los de `advance`.
- `shortbow` en `forest_ambush`: `hold` y `advance` idénticas (177 victorias, 14,2 rondas, 0 movimientos). En `wolves_3`, `hold` y `advance` también coinciden.
- «Retira sin atacar» es 0 en las 8 series de `kite`.
- Daño tras retirada: 0 en los tres `wolves_3` con retiradas con ataque; 7219–8838 en `forest_ambush`.

## 7. Bloqueantes e incidentes

- **300 SCRIPT ERROR en las series `advance` y en `W_hold_warrior_iron_sword_forest_ambush`.** Causa: `CombatReport._read_action` (`combat_report.gd:205`) aplicaba `String(null)` a un `action_result` con `action_id: null` (aturdimiento de la emboscada de `forest_ambush`, ronda 1, `actor_id: player`, `staggered: true`, una vez por combate). Solo rompía la generación de `report.md/json`: `summary.json`, `runs.jsonl` y los logs de eventos estaban íntegros. Arreglo: retorno anticipado + test de regresión (+2 comprobaciones). Las 5 series se repitieron en `877e08d` sin bloqueantes.
- **Reintentos del script:** tras el fallo determinista se perdieron ≈1,7 h. Ahora solo se reintenta con código de salida ≠ 0 o resumen incompleto.
- **Emparejado de cadenas:** la primera versión no deshacía el desplazamiento de semilla del último paso; emparejaba 91–288 de 300 cadenas. Corregido (300/300) y las 24 comparaciones de cadena recalculadas. El test sintético ahora usa semillas realistas (+100000 por paso) y habría fallado con el código antiguo.
- **Visualización:** «victorias 1437/300» dividía por N por escenario; ahora muestra el total (1437/1500).
- **Q9:** con `none` en E2/E3 hay 0 cortados, 0 `player_stuck` y 0 violaciones; bajan las victorias (1095 y 763 de 1500) y suben los rechazos, con alternativa registrada.

## 8. Qué no se midió

Importación doble (A.2); orden de `conditions` (A.3); A.5 con n=10; tamaño real en disco; segundo combate de cadena tabulado solo en `compare.json`; N=500 (se decide en M-2C.2, Q6). Las comparaciones usan los 300 pares disponibles y el error estándar emparejado, sin intervalos de confianza formales.

## 9. Dónde están los datos

- Series: `%APPDATA%\Godot\app_userdata\Athelia_Desa\logs\combat_sim\<label>\` con `summary.json`, `runs.jsonl`, `report.md/json`, `sampling.jsonl`, `combat_*.jsonl`. Etiquetas `m2c1b_E{0,1a,1b,2,3}_{none,advance,hold}_{all,chain,nopot}` y `m2c1b_W_{hold,advance,kite}_<héroe>_<arma>_{wolves_3,forest_ambush}`. Series de la Fase A: `m2c1b_repro_a/b`, `m2c1b_samp_off/on`.
- Tablas y comparaciones: `…\combat_sim\_m2c1b\` (`series.csv`, `series_v1.csv`, `bloqueantes*.txt`, `logs\`, `comparaciones\<A>__vs__<B>\compare.md/json`, 52 carpetas); reproducibilidad frente a la Fase A en `…\_compare\`.
- Reproducir una serie: `.\test\run_m2c1b.ps1 -Godot $godot -Fase Series -Etapas E3 -Politicas advance -Grupos all`.
- Compresión: `-Fase Comprimir` comprime los `combat_*.jsonl` sin borrarlos. Tras ella no se puede volver a comparar sin descomprimir.
