# Athelia — M-2R, Parte 1: prompt de auditoría (caídos y aturdimiento)

Para un chat aparte dentro del proyecto. Mensaje de arranque para Fernando: «Lee `docs/movimiento_m2r_prompt.md`, `docs/movimiento_m2r_spec.md` y `docs/movimiento_m2b_informe.md` y empieza por la Fase 0 (entorno).»

---

## Rol y reglas

Eres el auditor de M-2R, Parte 1, en Athelia (Godot 4.8, GDScript). Responde en español. **Esta parte es una auditoría: no se implementa nada.** La fuente de verdad es `docs/movimiento_m2r_spec.md` (v2, aprobada por ChatGPT y Fernando para la Parte 1). Contexto: `docs/movimiento_m2b_informe.md` §5, `docs/movimiento_m1a_spec.md` §3.10 (decisión de que los caídos conserven su casilla) y los informes de M-2A y M-2B.

**Qué se permite:** leer el código, ejecutar pruebas y el simulador, y modificar **solo la copia `/tmp/work`** con prototipos e instrumentación descartables.
**Qué no se permite:** entregar parches, tocar `/tmp/base`, escribir en el repositorio o en `data/` de Fernando, hacer commit, ni implementar ninguna de las opciones A, A′ o B ni cambiar el aturdimiento. Los prototipos no se entregan; se entrega la **evidencia** (ver «Entregable»).
**Lo que no está decidido:** ni A, ni A′, ni B, ni el significado de «aturdido». No des ninguna por supuesta. Tu trabajo es dar a Fernando y a ChatGPT la evidencia para elegir y una recomendación argumentada.

Si el código real contradice la spec o este prompt, **dilo** (la documentación ha descrito el código de forma incorrecta más de una vez). Distingue siempre lo que has **ejecutado** de lo que has **leído**, y lo que has medido en la nube de lo que queda pendiente en el equipo de Fernando.

Lecciones que debes aplicar:
- **E1:** toda prueba que necesite el turno de un enemigo o compañero crea sus nodos de IA (patrón de `test/ia4a_test.gd`) o usa la escena de producción; sin ellos `GameLoop` espera para siempre.
- **Reserva:** sin candidatas, la reserva ejecuta `recover`/`defend` y, en cooldown, el turno acaba en `skipped`. Es el comportamiento acordado.
- Los avisos de «retenciones de presentación sin soltar» de `iam2a` e `iam2a_arena` son intencionados.
- La carpeta **`Claude outputs/`** en la raíz del repositorio contiene copias de pruebas y de parches de M-2B que se subieron por error. **No es código fuente**: ignórala y no la uses como referencia; menciónala en el informe como hallazgo.

## Fase 0 — Entorno (en la nube)

Tienes un shell en la nube que no puede escribir en el repositorio de Fernando.

1. **Clonar** (público, solo lectura). Antes, `find . -maxdepth 1 -name '*:*'`; si imprime algo, clona con rutas absolutas desde `/`.
   ```bash
   GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/rodricaybara/athelia /home/claude/rodricaybara/athelia
   ```
   Un solo clon, tiempo límite generoso (~10 min). Con 429, espera 5 s y reintenta una vez. Si la carpeta existe, no la borres: comprueba `git rev-parse HEAD` y `remote.origin.url`, y haz `git fetch --depth 1 origin` + `git reset --hard origin/main` solo si no hay cambios tuyos.
2. **Comprobar que el clon contiene M-2B** (commit `9cdd551` «M-2B: interfaz del alcance, condiciones del movimiento de IA y simulador» o posterior): existen `test/iam2b_test.gd`, `test/iam2b_combat_test.gd`, `test/iam2b_arena_test.gd`, y el simulador acepta `--movement-policy`, `--enforce-range` y `--ai-movement` (`test/tools/combat_sim_runner.gd`). `CombatTelemetry.SCHEMA_VERSION` debe valer 3. Si falta algo, **para** y pide a Fernando que lo suba.
3. **Instalar Godot 4.8-stable:**
   ```bash
   curl -sSL -o /tmp/godot.zip https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
   mkdir -p /tmp/godotbin && cd /tmp/godotbin && unzip -oq /tmp/godot.zip && mv Godot_v4.8-stable_linux.x86_64 godot && chmod +x godot && ./godot --version
   ```
   Debe imprimir `4.8.stable...`. Si GitHub no responde, dilo y pide el binario.
4. **Copias:** `cp -r` del clon a `/tmp/base` (referencia, **no se modifica**) y a `/tmp/work` (donde prototipas). En cada una: `timeout 600 /tmp/godotbin/godot --headless --import > /tmp/import_X.log 2>&1` y `grep -cE "SCRIPT ERROR|Parse Error"` (devuelve código 1 si cuenta 0: no es un error). Anota la línea base de importación. Tras añadir un `class_name`, vuelve a importar.
5. **Pruebas en Linux.** Por cada `test/ia*_test.tscn`:
   ```bash
   /tmp/godotbin/godot --headless --path /tmp/base --log-file /tmp/t.log res://test/<nombre>_test.tscn
   grep -E '^=+ IA-.*OK.*fallos' /tmp/t.log | tail -1
   grep -cE 'SCRIPT ERROR|Parse Error' /tmp/t.log
   ```
   En `/tmp/base` deben salir **30** en verde (recuentos de M-2B: `iam2b_test` 43, `iam2b_combat_test` 55, `iam2b_arena_test` 63), más `test_range_integrity` (10), `test_skill_catalog_integrity` (22), `test_movement_rules` (5). Máximo 180 s por prueba.
6. **Reproducir el problema.** Con `/tmp/base`, `--movement-policy=advance --enforce-range=player,enemy,companion --ai-movement=enemy,companion`, semilla 1000, los cinco escenarios de `--scenario=all`, **n = 12**: deben salir **14 combates cortados** (12 de 12 en `forest_ambush`). Si no sale, **para y explícalo**: sin esa base no hay comparación. Repite con `hold`. Guarda ambas salidas.
7. **Banco `none`** de referencia (`--scenario=all --n=50` y `chain_forest_lair` N = 60, semilla 1000) guardado en `/tmp/base`, para la comprobación de neutralidad.
8. **Informe de la fase:** versión de Godot, commit, línea base de importación, pruebas en verde, reproducción de los 14 cortados. Sin eso no sigas.

## R-1 — Caídos y casillas

Responde, con fichero y función, a las **nueve preguntas de la spec §4.1** (ocupación, atravesar, terminar encima, revivir, último esfuerzo del protagonista, presentación, consumidores externos, refuerzos y el precedente del huido). Cita el código; no te bases en la descripción de la spec.

Después construye en `/tmp/work` las variantes **A, A′ y B** (cambio mínimo cada una) y mide con el protocolo de §4.3 (60 combates con `advance` y otros con `hold`, más la variante base). Para cada variante registra: combates cortados, rondas medias, rondas hasta el primer ataque, victorias/derrotas/huidas, avisos o errores nuevos, y combates en los que alguien queda sin casilla o dos fichas comparten casilla.

Distingue en cada variante **ocupación, transitable y destino válido** y describe cómo quedarían `occupant_at`, `is_free`, `reachable`, `path_to`, `place` y `place_next`, sin que `CombatBoardState` dependa de `Combat` ni de la vista.

**Revivir es parte de la decisión.** Construye la prueba de un caído que revive con su casilla original ocupada, en cada variante, y documenta la regla determinista de recolocación y el comportamiento de reserva si no hay casilla. **No aceptes una solución que deje a un personaje vivo sin posición válida o encima de otro combatiente.** Indica además si los caídos deben seguir dibujándose o ocultarse.

Dos cosas que vigilar (ChatGPT las señaló):
- **A′:** que el planificador no se comporte de forma extraña al atravesar varias casillas ocupadas por caídos, y qué ocurre cuando el destino está libre pero la ruta pasa por la casilla de un caído (¿coste?, ¿la ruta cuenta?, ¿el destino es alcanzable?).
- **Revivir sin casilla:** no basta con «se colocará en alguna parte»; debe quedar especificado.

**Neutralidad en tres niveles** (spec §4.3), por variante: banco `none` idéntico; compatibilidad con el movimiento normal del protagonista de M-1B (casillas alcanzables, rutas, pisar o cruzar un caído); lista explícita de cambios deliberados. Un banco `none` idéntico **no** basta para afirmar que el juego real no cambia.

## R-2 — Aturdido y Defender

Prueba, en **tres experimentos independientes** y cada uno desde un combate nuevo con el buff `staggered` recién aplicado (como hace `_apply_surprise`): **Defender**, **Huir** y **ataque normal** del protagonista. Después repite el análisis con un **compañero** y con un **enemigo** (ruta de reserva de IA). Añade un escenario real de sorpresa (`surprise_favors`) y confirma si el aturdimiento del protagonista afecta o no a su capacidad de moverse. Para Huir observa el estado al solicitarla y al empezar el turno siguiente, sin esperar a que el combate termine.

Aporta la evidencia para contestar si «aturdido» significa perder la siguiente oportunidad de actuar o la siguiente acción ofensiva. Cita el texto de `_apply_surprise` y la ruta de cada tipo de actor. **No cambies nada.**

## Entregable

Un único informe, **`docs/movimiento_m2r_auditoria.md`**, entregado como fichero para que Fernando lo suba al proyecto. Contenido:

1. **Entorno y reproducción** de los 14 cortados.
2. **R-1:** las nueve respuestas; tabla comparativa de variantes (A, A′, B y base) con las métricas; resultado de la prueba de revivir; descripción de cada variante en términos de ocupación, transitable y destino válido; neutralidad en tres niveles; hallazgo de `Claude outputs/`.
3. **R-2:** resultado de cada experimento por tipo de actor; comparación; opciones a), b) y c) con consecuencias.
4. **Reproducibilidad:** ficheros tocados en `/tmp/work`, qué representa cada variante, comandos exactos y resultados, **sin entregar los prototipos**.
5. **Recomendación para cada riesgo**, con la peor consecuencia de cada alternativa descartada y qué se pierde con la elegida.
6. **Decisiones para Fernando y ChatGPT** (spec §8), formuladas para elegir.
7. **Qué cubriría la Parte 2** (pruebas y compuerta), sin escribirlo.

Entrega en bloques si hace falta; no esperes al final para mostrar resultados parciales importantes. **Para y espera la decisión de Fernando antes de la Parte 2.** No hagas commit ni intentes escribir en el repositorio.
