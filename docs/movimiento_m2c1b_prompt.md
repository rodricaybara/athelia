# Athelia — M-2C.1b: series de medición N=300 (prompt de implementación)

Lee primero `docs/movimiento_m2c_spec.md` (v3, §5.2–§5.6), `docs/movimiento_m2c0_informe.md` y `docs/movimiento_m2c1a_informe.md` (cerrado en `30241e0`, informe en `7e0675a`). Responde en español. Los conteos dicen siempre si cuentan **cadenas**, **combates** o **eventos**, y si incluyen o no `combat_start`.

## Alcance

M-2C.1b **ejecuta la matriz de medición y entrega los datos**; no interpreta ni recomienda (eso es M-2C.2, con parada para Fernando).

Se permite tocar solo `test/tools/` y `test/` (herramienta de comparación emparejada, con sus pruebas) y escribir `docs/movimiento_m2c1b_informe.md`. **No se modifica** `core/`, `data/`, interruptores en ficheros, pruebas existentes ni la IA. No se añaden eventos de juego. Los interruptores van **solo por argumento** (`--enforce-range`, `--ai-movement`). Trabaja en una copia fuera del repositorio (`/tmp/...`); sin commit ni push, salvo lo que Fernando indique.

## Decisiones ya tomadas (no se reabren)

- **Q8:** la referencia es **E0 de esta misma tanda** (interruptores apagados, N=300). El 79 % y el rango 75–90 % no son criterio. Cada etapa se compara con su E0 emparejado; 7 puntos es referencia práctica, no frontera estadística.
- **Q9:** `none` se mantiene en E2/E3 como control «protagonista ciego al tablero». Sus combates cortados por tope de rondas o por `player_stuck` son **resultado esperado**: se informan aparte y **no** cuentan como señal bloqueante. En `advance`, `hold` y `kite` un combate cortado **sí** es bloqueante.
- **Q6:** N=300. La cadena pasa a 500 solo si un resultado queda cerca de una decisión; esa decisión es de M-2C.2, no de aquí.
- `none` y `hold` se informan siempre por separado.

## Fase A — Comprobaciones previas (obligatorias; si alguna falla, parar y avisar)

1. **Árbol limpio y comprometido.** El HEAD debe incluir `docs/movimiento_m2c0_informe.md` ya comprometido (si no, el runner verá un fichero sin seguir y se negará a empezar). Anota el commit exacto. **No uses `--allow-dirty`** en ninguna serie de medición.
2. **Caché de Godot.** Importa dos veces seguidas (`--import`) y comprueba 0 `SCRIPT ERROR`. Ejecuta las 36 escenas de IA y las 3 de integridad: todas en verde antes de medir.
3. **Determinismo del propio commit.** Ejecuta **dos veces** E0 `--scenario=all --n=50` y `chain_forest_lair --n=60` (semilla 1000) con etiquetas distintas y compáralas **sin normalizar nada** salvo `elapsed_ms`, `combat_id` y `version`. El informe de M-2C.1a dice que 3/250 y 2/117 combates difieren solo por el orden de la lista `conditions` de las decisiones de IA; la auditoría de M-2C.0 comparó sin ordenar y dio 0. Resuelve la contradicción: ¿hay ruido entre dos ejecuciones del mismo commit? Documenta qué normalización necesita el comparador (si hace falta ordenar `conditions`, que quede explícito y probado).
4. **Muestreo no intrusivo a escala.** E0 `--scenario=all --n=50` con `--sampling=off` y con `--sampling=on`: eventos idénticos (misma normalización de 3). El test de 1a solo cubrió 2 combates.
5. **`none` en E2/E3 sobre los siete grupos de escenarios.** Serie corta (n=10) de `none` con `--enforce-range=player --ai-movement=enemy,companion` y con las reglas completas, para los cinco escenarios y las dos cadenas. Anota por escenario: terminados, cortados, `player_stuck`, rechazos medios. Es solo un sondeo; no entra en la matriz.
6. **Prueba de `kite` informativa.** `kite` con `warrior` + `enchanted_spear` (alcance 2) en un escenario donde haya diferencia con `advance`. `wolves_3` no sirve con alcance 1 (cae siempre a `advance`). Comprueba que `kite` se aleja y ataca alguna vez; si no, indica en qué escenarios sí.
7. **Cómo deriva el runner la semilla de cada combate** (por índice, por escenario, por cadena). Documéntalo: define la **unidad de emparejado** (misma semilla, escenario y posición dentro de la serie).
8. **Tiempo y disco.** Mide el coste de una serie N=50 de cada tipo (con y sin muestreo) y **extrapola el total** de la matriz y de las series de armas. Informa del tiempo estimado y del espacio en disco antes de lanzar. Si el total excede lo razonable para una sesión, divide el trabajo por etapas y avisa de los puntos de reanudación.

## Fase B — Herramienta de comparación emparejada

Pendiente de 1a. En `test/tools/` (ampliando `CombatReport` o con un fichero nuevo, y su CLI), con escena de prueba `test/iam2c1b_*_test.tscn` (patrón de `run_ia_tests.ps1`, añádela a la lista si hace falta):

1. Compara dos series (A frente a B) y da: tasas de victoria de cada una, **diferencia absoluta en puntos** y error estándar orientativo; combates emparejados que pasan de victoria a derrota y de derrota a victoria; combates sin correspondencia.
2. **Unidad de emparejado** de la Fase A.7. En las cadenas se distingue cadena completa, primer combate y segundo combate; **si el primer combate cambia de desenlace, el segundo no se compara**.
3. Se informa de si la diferencia agregada viene de pocos combates o de un patrón repetido (mecanismo visible en las acciones: movimientos, reservas, primer ataque).
4. Marca como **no concluyente** toda diferencia menor de 7 puntos y no la presenta como efecto.
5. Cubre con datos sintéticos conocidos: series idénticas, series con un desenlace cambiado, series con tamaños distintos, cadena con primer combate cambiado.

## Fase C — Matriz

Todas con `--seed-base` fijo (el mismo que E0), N=300, árbol limpio, etiqueta única de la forma `m2c1b_<etapa>_<politica>_<grupo>`. Tres invocaciones por etapa y política: `--scenario=all` (cinco escenarios), `chain_forest_lair` y `chain_forest_lair_nopot`. Con N=300 las cadenas son 300 cadenas, no 300 combates.

| Etapa | `--ai-movement` | `--enforce-range` | Políticas | Muestreo |
|---|---|---|---|---|
| E0 | (vacío) | (vacío) | `none` | **off** |
| E1a | `enemy` | (vacío) | `none`, `advance`, `hold` | on |
| E1b | `enemy,companion` | (vacío) | `none`, `advance`, `hold` | on |
| E2 | `enemy,companion` | `player` | `none`, `advance`, `hold` | on |
| E3 | `enemy,companion` | `player,enemy,companion` | `none`, `advance`, `hold` | on |

- Son 39 invocaciones (E0 con 1 política y 4 etapas con 3, por 3 grupos).
- Cada serie es **reanudable**: si ya existe su `summary.json` completo, no se repite.
- Una serie con `git_dirty`, con `git status` sucio o con error de script **no cuenta**: se descarta y se repite.
- No se mide E2/E3 con `ai_movement_for` vacío (activar alcance a un rol que no se mueve lo deja quieto).

### Series de armas y `kite` (spec §5.3)

Con E3 (reglas completas), políticas **`hold`, `advance` y `kite`** (no `none`), mismas semillas, por héroe y arma, sin agrupar por alcance:

| Alcance | Héroe | Arma |
|---|---|---|
| 1 | `warrior` | `iron_sword` |
| 2 | `warrior` | `enchanted_spear` (comparación controlada: mismo héroe) |
| 4 | `herder_throw` | javelina (condicionada: otra profesión y habilidades) |
| 8 | `hunter` | `shortbow` (condicionada) |

Escenarios: `wolves_3` y `forest_ambush`. N=300 por serie (4 héroes × 3 políticas × 2 escenarios = 24 series). El arma va en la etiqueta y en `config.weapon`. Las comparaciones 4 y 8 se informan como condicionadas, no como experimento aislado del alcance.

## Fase D — Comprobaciones automáticas por serie

Al terminar cada serie, calcula y registra en una tabla:

- **Bloqueantes** (§5.6; parada de esa etapa, se documentan y se sigue con las independientes): combates cortados por tope (salvo `none` con alcance exigido, ver Q9); errores de script o avisos nuevos; invariantes rotas (`shared_cell`, `no_cell`); combates sin ningún ataque; E0 que no se reproduce entre dos ejecuciones o no coincide con el E0 de la Fase A.
- **Métricas de §5.4** que ya calcula `CombatReport`: resultados, rondas, primer ataque y quién, movimientos y celdas por bando, `waits` y `moves` del protagonista, daño por ronda, melé frente a distancia, reservas, `SKIPPED` por `reason_code`; con muestreo, turnos sin objetivo con motivo y reserva por distancia.
- **Métricas propias de `kite`** (§5.3).

Si aparece un bloqueante, **no se corrige** `core/` ni la IA: se documenta con reproducción mínima (semilla, escenario, etapa, política) y se avisa.

## Fase E — Entrega

Informe `docs/movimiento_m2c1b_informe.md` en el texto de tu respuesta (no se escribe en el repositorio), con:

1. Commit, versión de Godot y resultado de las comprobaciones de la Fase A (en especial 3, 4, 5 y 6).
2. Descripción de la herramienta de comparación y de la unidad de emparejado.
3. Tabla de series ejecutadas: etiqueta, N, cadenas o combates y eventos totales (sin `combat_start`), resultados, cortados, `player_stuck`, tiempo.
4. **Tablas por etapa y política** (victorias, rondas medias, primer ataque, movimiento, reservas) y **comparaciones emparejadas** de cada etapa y política con su E0, con diferencia en puntos, combates que cambian y marca de «no concluyente».
5. Tablas de armas y `kite` por héroe.
6. Bloqueantes e incidencias, con su reproducción.
7. Lista de lo que no se pudo medir y por qué.
8. Dónde quedan los datos (etiquetas, `summary.json`, `sampling.jsonl`), el espacio ocupado y cómo reproducir cada serie. Comprime los `combat_*.jsonl` de las series ya resumidas en lugar de borrarlos.

**No incluyas recomendaciones de qué encender**: eso es M-2C.2. Termina con lo pendiente en Windows (si Fernando debe repetir algo) y para.
