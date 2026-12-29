# Athelia — M-2C.4: líneas base de producción

Fecha: 2026-12-25. Paso 2 de `docs/movimiento_m2c4_spec.md`. **Estado: ejecutado en Linux; revisado con visto bueno para documentar.** No se ha modificado `core/`, `ui/`, `data/`, `test/` ni la IA.

> **Referencia vigente (2026-12-29):** las líneas base de producción son las de M-2D.4, `m2d4_prod_advance_{all,chain,nopot}` (commit `b67ec73`; `docs/movimiento_m2d4_informe.md` §8). Las de este documento (E2, `enforced_for: ["player"]`) se conservan como referencia histórica, para comparar y comprobar la reversibilidad.

## 1. Entorno y árbol

| Dato | Valor |
|---|---|
| Commit de código y datos | `91fa30ca7c3b1cd8fa9745b6428e84d15b8f23c9` (igual a `origin/main`) |
| `git_ai_path_commit` | `b4e49d8` |
| Godot | `4.8.stable.official.6b1d9928d`, Linux x86_64, headless |
| Árbol antes de las ejecuciones | limpio (`git status --porcelain` vacío), tras dos `--import` sin errores de script |
| Árbol después | limpio, mismo commit |
| `--allow-dirty` | no usado |
| Errores de script / `WARNING` en los cuatro logs | 0 / 0 |

Las series se ejecutaron en un clon de GitHub, no en la carpeta de Windows.

## 2. Series

Comunes: semilla base 1000, N = 300 por escenario, `ai_version` 0.6.0, orden `attack_weakest`, 0 cortados, 0 huidas como desenlace.

| Etiqueta | Escenario | Política / muestreo | Interruptores (argumentos) |
|---|---|---|---|
| `m2c4_prod_advance_all` | `all` | `advance` / activado | ninguno (vienen de `data/`) |
| `m2c4_prod_advance_chain` | `chain_forest_lair` | `advance` / activado | ninguno |
| `m2c4_prod_advance_nopot` | `chain_forest_lair_nopot` | `advance` / activado | ninguno |
| `m2c4_E0_none_all` | `all` | `none` / desactivado | `--enforce-range= --ai-movement=` |

Valores **efectivos**, leídos de `config.rules` en la cabecera de todos los logs de cada serie:

| Series | `enforced_for` | `ai_movement_for` | `config_hash` |
|---|---|---|---|
| Las tres `prod` | `["player"]` | `["companion","enemy"]` | `c9e979cb0899a7c5d507b1e6e601299de914d97e499cd405ec55cdfdb7255a08` |
| `E0` | `[]` | `[]` | `51961e0a7d3df4be09bc276e130416b4030b7ead89cb6b4930ad401c001b7190` |

### Resultados

| Serie | Victorias | Rondas medias | Combates |
|---|---|---|---|
| `all` | 1429 de 1500 combates | 11,68 por combate | 1500 |
| `chain` | 141 de 300 cadenas (47,0 %) | 26,62 por cadena | 581 |
| `nopot` | 12 de 300 cadenas (4,0 %) | 19,07 por cadena | 581 |
| `E0` | 1437 de 1500 combates | 11,34 por combate | 1500 |

`all` por escenario (victorias de 300 · rondas medias):

| Escenario | `prod` | `E0` |
|---|---|---|
| `forest_ambush` | 281 · 13,27 | 283 · 13,16 |
| `lair_alerted` | 262 · 14,44 | 267 · 14,27 |
| `lair_stealth` | 286 · 16,47 | 287 · 15,98 |
| `weak_warriors_3` | 300 · 7,64 | 300 · 7,15 |
| `wolves_3` | 300 · 6,58 | 300 · 6,14 |

## 3. Comprobaciones

### 3.1 Frente a E2 `advance` de M-2C.1b: idénticas

Dos herramientas sobre copias de las series de Fernando: `combat_compare_cli.gd` y un script de solo lectura fuera del repo, que compara `runs.jsonl`, cada `combat_*.jsonl` evento a evento y `sampling.jsonl`.

| Serie | Emparejadas | Combates | Eventos | Filas de muestreo | Diferencias mecánicas |
|---|---|---|---|---|---|
| `all` | 1500 / 1500 | 1500 | 196 037 | 1500 | **0** |
| `chain` | 300 / 300 | 581 | 98 499 | 581 | **0** |
| `nopot` | 300 / 300 | 581 | 74 380 | 581 | **0** |

`combat_compare`: 0 semillas distintas y 0 desenlaces cambiados en las tres.

Control del script: al sumar 1 al coste de un único `move` en una copia de E2, informó de 1 combate distinto y señaló el campo.

Diferencias de metadatos (excluidas de la comparación):

| Campo | E2 (M-2C.1b) | M-2C.4 |
|---|---|---|
| `git_commit` | `877e08d` | `91fa30c` |
| `godot_version` | `4.8-stable (steam)`, Windows | `4.8-stable (official)`, Linux |
| `run_label` | `m2c1b_E2_advance_*` | `m2c4_prod_advance_*` |
| `combat_id`, `elapsed_ms`, nombres de log | propios de cada ejecución | |
| Interruptores | por argumento | desde `data/`, mismos valores efectivos |

`config_hash` es **igual** en ambas. El riesgo R2 de la spec esperaba que difiriera, pero el hash se calcula sobre la configuración efectiva, y esta no ha cambiado.

### 3.2 Diez primeras cadenas de `chain_forest_lair`: coinciden

Leídas de la serie de 300, sin series nuevas. Iguales a las diez primeras de E2 `advance` en semillas, pasos, desenlace y rondas.

| Cadena | Semillas (paso 1, paso 2) | Desenlace | Rondas |
|---|---|---|---|
| 0 | 1000 | derrota | 17 |
| 1 | 1001, 101001 | derrota | 37 |
| 2 | 1002, 101002 | derrota | 29 |
| 3 | 1003, 101003 | derrota | 23 |
| 4 | 1004 | derrota | 14 |
| 5 | 1005 | derrota | 14 |
| 6 | 1006, 101006 | derrota | 27 |
| 7 | 1007, 101007 | victoria | 25 |
| 8 | 1008, 101008 | derrota | 24 |
| 9 | 1009 | derrota | 12 |

1 victoria y 9 derrotas, como la serie `--n=10` de A2. Esa serie usó el mismo esquema (la semilla no depende de `--n`), así que no se repite.

### 3.3 E0: 1437 de 1500, lo esperado

Además, coincide evento a evento con `m2c1b_E0_none_all` (commit `71e772c`): 1500 combates, 172 261 eventos, 0 diferencias, mismo `config_hash`.

## 4. Límites

- No se han ejecutado series en Windows. La identidad con las series generadas en Windows cubre estas configuraciones y semillas.
- `runs.jsonl`, `summary.json` y `report.md/json` de las cuatro series están en `Claude outputs\m2c4\m2c4_series_referencia.zip` (fuera de git). Los logs evento a evento solo están en el entorno Linux de la sesión, que es temporal.

## 5. Huellas de referencia

Semillas: `run_seed = 1000 + índice` (0–299); en una cadena, el paso k suma `k × 100000`. Las series se regeneran con el mismo commit, Godot y argumentos. SHA-256 de la copia conservada de `runs.jsonl` (incluye nombres de log con fecha, así que una regeneración no dará el mismo hash):

| Serie | SHA-256 de `runs.jsonl` |
|---|---|
| `m2c4_prod_advance_all` | `bc3e28ba2b0b3d06e2e93fca418f3ec91fd73c8329f710be9352f6398d02d75c` |
| `m2c4_prod_advance_chain` | `d6d8df0d51e93b9aeab7117d52ecf4a99b3caf1ae092b3916e3f673212ff9816` |
| `m2c4_prod_advance_nopot` | `fedb4a172e3cefc282f96594e9bc80576d59a707b5e203981146a52d34f7aaa6` |
| `m2c4_E0_none_all` | `9392a9dd092c80a84f6a10ff9e16488d948a4e003f58e51197eaed1181e63e1c` |
