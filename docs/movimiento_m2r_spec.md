# Athelia — M-2R: resolución de los riesgos de M-2B antes de activar (especificación)

Fecha: 2026-12-17. Parte de `docs/movimiento_m2b_informe.md` §5 (cerrada y validada) y de la revisión de ChatGPT. **Versión 2, con las precisiones de la revisión de ChatGPT (estructura aprobada). No se ha tocado código ni datos.** Sigue apagado todo en producción: `enforced_for: []`, `ai_movement_for: []`.

## 1. Por qué existe esta fase

M-2B dejó dos riesgos abiertos que condicionan M-2C:

- **R-1. Caídos que bloquean el combate.** Los caídos conservan su casilla (M-1A §3.10) y el planificador solo da pasos que acortan la distancia en línea recta. Con alcance y movimiento de IA encendidos, una fila de caídos deja a ambos bandos sin moverse ni atacar hasta el tope de 60 rondas. Medido en M-2B (`advance`, 5 escenarios, n = 12, 60 combates): **14 cortados** (12 de 12 en `forest_ambush`); con un planificador que rodea, 1; con caídos que liberan su casilla, 0. Si no se resuelve, M-2C no puede medir equilibrio: medirá combates cortados.
- **R-2. Protagonista aturdido que usa Defender.** Defender y Huir salen por `defend_requested`/`flee_requested` y no pasan por `_on_execute_combat_action`, que es donde se gasta `staggered`. Hipótesis (por lectura): un protagonista sorprendido que empieza con Defender conserva el aturdimiento y pierde después su primer ataque real.

**No es un spike de funciones nuevas.** Es una auditoría con prototipos descartables, una decisión y, solo después de aprobarla, un cambio mínimo.

## 2. Criterio de cierre

1. R-1 y R-2 decididos con evidencia, y los cambios necesarios implementados y validados.
2. Con interruptores vacíos y política `none`, el banco sigue idéntico a M-2B (eventos, resultados, `scenario_hash`, `config_hash`, cabecera incluida salvo lo que la propia fase justifique y documente).
3. Con los interruptores encendidos **por argumento** (no en `data/`), los cinco escenarios de `--scenario=all` y `chain_forest_lair` terminan **sin combates cortados por el tope de rondas** con las políticas `advance` y `hold`.

Fuera de alcance: encender nada en producción (M-2C), equilibrio de armas, órdenes de Mira, huida con movimiento, un selector de objetivo que prefiera los que están a alcance, y acciones nuevas de rescate o resurrección.

## 3. Estructura en dos partes con parada

**Parte 1 — Auditoría (solo lectura: sin cambios permanentes ni parches; se permiten pruebas e instrumentación descartables en la copia de trabajo, fuera del repositorio).** Entrega un informe con evidencia y una recomendación. **Se para** y se espera la decisión de Fernando (con ChatGPT).
**Parte 2 — Implementación de lo decidido.** Spec breve añadida a este documento tras la decisión, con parches y pruebas como en M-2A/M-2B. No se empieza sin la aprobación.

## 4. Parte 1 — R-1: caídos y casillas

### 4.1 Preguntas que el informe debe responder con el código real
Con referencias a fichero y función; sin suposiciones.

1. **Ocupación.** ¿Qué consultas consideran ocupada la casilla de un caído? (`CombatBoardState.occupant_at/is_free/reachable/path_to/place_next`, `Combat.request_move`, `get_board_snapshot`, `get_opponent_ids`, planificador, `SimPlayer`, ViewModel y vista.)
2. **Atravesar.** ¿Puede alguien cruzar hoy una casilla de caído? (Esperado: no, M-1B.)
3. **Terminar encima.** ¿Puede alguien colocarse sobre ella (movimiento, refuerzos, compañeros que se unen)?
4. **Revivir.** Listar todos los caminos por los que un caído vuelve a estar en pie **dentro del mismo combate**: `_rescue_player_if_down` (¿antes o después del último movimiento?), `companion_revived`, curación de un caído desde la interfaz (el ViewModel ya trata `is_defeated` → falso), objetos, refuerzos. Para cada uno: ¿ocurre durante el combate o solo al terminar? ¿qué casilla tendría?
5. **Último esfuerzo del protagonista** (`_incapacitate_player`, `flag.player_downed`): ¿qué hace el combate mientras el protagonista está caído? ¿Sigue ocupando su casilla? ¿Alguien podría pisarla?
6. **Presentación.** Hoy el caído sigue dibujado y atenuado en su casilla (`is_defeated`); el huido se oculta. ¿Qué ocurriría si una ficha viva ocupa la casilla de un caído dibujado?
7. **Consumidores externos** de la casilla de un caído: telemetría, botín, resumen, `CombatResult`, pruebas existentes que lo asuman.
8. **Colocación de refuerzos.** Con casillas liberadas, ¿cambia dónde aparecen? ¿Cambia algún resultado del banco con interruptores apagados?
9. **Huidos como precedente.** `_apply_flee` ya libera la casilla; ¿qué hace la vista con la copia de `cell` de la ficha y por qué eso no da problemas con los huidos?

### 4.2 Opciones a evaluar

| Opción | Qué hace | Riesgos a comprobar |
|---|---|---|
| **A** | El caído libera su casilla (como el huido) | Revivir sin casilla; solapamiento visual; recolocación de refuerzos |
| **A′** | El caído **sigue ocupando** su casilla, pero es **atravesable**: nadie puede *terminar* sobre él, sí pasar por encima | `CombatBoardState` es puro y no sabe quién está caído: hay que pasarle ese conjunto; coste de ruta; qué ocurre si el destino útil está tapado por caídos |
| **B** | El planificador aprende a rodear obstáculos | Complejidad; un protagonista totalmente rodeado de caídos sigue bloqueado (1/60 medido) |
| C | A o A′, más B | Solo si ninguna basta; **no se evalúa ahora** |

**Tres conceptos que no se confunden.** Para A′ (y para describir A y B) se distinguen:
- **Ocupación:** quién tiene asignada la casilla.
- **Transitable:** si una ruta puede atravesarla.
- **Destino válido:** si un combatiente puede terminar su movimiento allí.

En A′ la casilla del caído estaría ocupada, sería transitable y no sería destino válido. `CombatBoardState` es lógica pura y **no puede depender de `Combat` ni de la vista**: el informe describe cómo quedarían `occupant_at`, `is_free`, `reachable`, `path_to` y `place` (y `place_next`) con esa distinción y cómo recibiría el tablero la información de quién está caído, sin imponer todavía una arquitectura.

**Recuperación de un caído (obligatoria en la decisión, no se aplaza).** Para A, y también para A′ y B, el informe responde: si el caído revive y su casilla original está libre, ¿la recupera?; si está ocupada, ¿qué **regla determinista de recolocación** se aplicaría (por ejemplo, la libre más cercana de su zona con el mismo desempate que `place_next`)?; y si no hay ninguna casilla válida, ¿cuál es el **comportamiento de reserva** (pendiente, como en M-1A)? Y si los caídos deben seguir dibujándose en su casilla original o ocultarse.

Reglas del análisis:
- Cada opción se describe con el **cambio mínimo** que exigiría (ficheros y funciones) y con lo que **no** toca.
- La decisión de M-1A («caídos conservan su casilla») se trata como decisión de diseño, no como error. Se anota qué consecuencias tiene cambiarla.
- No se asume que la recomendación de M-2B (A) sea la mejor: A′ y B se miden con el mismo procedimiento.

### 4.3 Procedimiento de medida (prototipos descartables en la copia de trabajo)
Los prototipos **no se entregan como parches** ni se aplican al repositorio. Se ejecutan en `/tmp/work` y se descartan, dejando la evidencia que pide el punto «Reproducibilidad» de esta misma sección.

- Mismo protocolo de M-2B: `--movement-policy=advance --enforce-range=player,enemy,companion --ai-movement=enemy,companion`, semilla 1000, los cinco escenarios de `--scenario=all`, **n = 12** (60 combates). Se repite con `hold`.
- Variantes: base (para reproducir los 14), A, A′, B.
- Métricas por variante: combates cortados por tope, rondas medias, rondas hasta el primer ataque, victorias/derrotas/huidas, errores o avisos nuevos, y **combates en los que algún actor queda sin casilla o dos fichas comparten casilla**.
- Prueba de revivir: un escenario construido a propósito en el que un caído revive con su casilla ocupada, para cada variante.
- **Neutralidad en tres niveles** (por variante), porque un banco `none` idéntico no garantiza que el juego real no cambie:
  1. **Simulador con `none` e interruptores vacíos:** banco de M-2B idéntico en resultados; si cambian posiciones o eventos, se documenta cuáles.
  2. **Compatibilidad con el movimiento del protagonista de M-1B** (que existe aunque el movimiento de IA esté apagado): casillas alcanzables, rutas y posibilidad de pisar o cruzar un caído antes y después; el protagonista humano debe poder seguir moviéndose sin sorpresas.
  3. **Cambios deliberados en la regla de ocupación:** lista explícita de qué cambia en el tablero (alcanzables, rutas, colocación de refuerzos, recuperación) y de qué cambio es intencionado.
- **Reproducibilidad.** Los prototipos no se conservan, pero el informe sí: qué ficheros se modificaron temporalmente, qué cambio concreto representa cada variante, qué comandos se ejecutaron (con sus argumentos exactos) y qué resultados salieron.

### 4.4 Entregables y criterio de recomendación
Tabla de las cuatro respuestas por opción (cortados, riesgos de revivir, solapamiento, coste de código), cambio mínimo propuesto y pruebas que lo cubrirían. Recomendación argumentada con la peor consecuencia de cada opción. Se pide a Fernando una decisión clara entre A, A′, B o «otra», no una lista abierta.

## 5. Parte 1 — R-2: aturdido y Defender

### 5.1 Qué probar (prueba propia y descartable, sin cambios permanentes en el código)
Se permiten una escena de prueba e instrumentación temporales **fuera del repositorio**; el código de producción no se modifica en la Parte 1.

Con el protagonista aturdido (`apply_buff staggered`, como hace `_apply_surprise`), en **tres experimentos independientes**, cada uno desde un combate nuevo y con el buff recién aplicado (Huir puede terminar el combate y Defender no, así que no pueden encadenarse en una secuencia):
1. **Defender:** ¿conserva `staggered` al acabar el turno? ¿La defensa se activa de todos modos? ¿Qué ocurre en el turno siguiente si ataca?
2. **Huir:** ¿conserva `staggered`? ¿Se resuelve el escape? (Se observa el estado en el momento de la solicitud y al empezar el siguiente turno, sin esperar a que el combate acabe.)
3. **Ataque normal:** ¿pierde ese ataque (`staggered: true` en el resultado) y se consume el buff?
4. Mismo experimento con un **compañero** y con un **enemigo** (por la ruta de reserva de IA) para confirmar que ellos sí gastan el aturdimiento al defenderse.
5. Escenario real de sorpresa (`surprise_favors`): qué ve el jugador y qué registra la telemetría.
6. Interacción con M-2: con el movimiento de IA encendido, ¿el aturdimiento del protagonista afecta a algo? (El protagonista **no** queda bloqueado para moverse por estar aturdido: confirmarlo.)

### 5.2 Entregable
Resultado de cada caso y comparación con el comportamiento de compañeros y enemigos. Listar las **opciones** sin implementarlas:
- **a)** Dejarlo como está y documentarlo («aturdido = pierdes el primer intento de acción; Defender y Huir no cuentan como intento»).
- **b)** Que Defender y Huir gasten el aturdimiento y se aplique su efecto (¿se cancela la defensa?).
- **c)** Otra (a proponer solo si el código lo sugiere).
Con recomendación y consecuencia en el banco. **No se corrige nada sin decisión de Fernando**: es una regla de juego, no un detalle de movimiento.

**Pregunta de diseño que la auditoría debe permitir contestar:** ¿«aturdido» significa que el personaje pierde su **siguiente oportunidad de actuar** (entonces Defender y Huir deberían gastarlo) o su **siguiente acción ofensiva** (entonces podría ser coherente que Defender no lo gaste)? El texto de `_apply_surprise` («pierde su primer intento de acción») y el comportamiento de compañeros y enemigos se citan como evidencia. No se decide en la auditoría.

## 6. Parte 2 — Implementación (se concreta tras la decisión)

Plantilla, sin comprometer opción:
- Cambio mínimo en `CombatBoardState`/`Combat`/planificador/vista según lo decidido; ficheros nuevos antes que parches.
- Pruebas nuevas en `iam2r_*` (lógica pura, combate con IA real, arena) que cubran: los 14 escenarios que se cortaban ahora terminan; revivir con la casilla ocupada; ningún par de fichas comparte casilla; dos bandos separados por una fila de caídos se acercan; el comportamiento de R-2 decidido.
- Si se decide tocar el aturdimiento: prueba de cada caso de §5.1 antes y después.
- Compuerta: las 30 pruebas de IA y las de integridad en verde; banco con `none` e interruptores vacíos idéntico a M-2B con la diferencia (si existe) completa y justificada; las ejecuciones con movimiento de §2.3 sin cortados.
- Informe `docs/movimiento_m2r_informe.md` y actualización de documentación (incluye la nota de M-1A sobre los caídos si cambia).
- **Para y espera validación antes de M-2C.**

## 7. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Liberar casillas altera banco o posiciones con interruptores apagados | Comprobación de neutralidad por variante; solo se adopta si el banco `none` es idéntico o la diferencia queda explicada |
| R2 | Un revivido se queda sin casilla | Prueba específica; la opción elegida define la regla de recolocación |
| R3 | Solapamiento visual de fichas | Se evalúa en la arena; A′ lo evita por construcción |
| R4 | El prototipo se confunde con código final | Los prototipos viven solo en `/tmp/work` y no se entregan |
| R5 | Cambiar una regla de M-1A sin documentarlo | La recomendación incluye el cambio de texto de M-1A y de `athelia_referencia_sistemas.md` |
| R6 | Convertir R-2 en un rediseño de la sorpresa | R-2 solo mide y propone; no se cambia nada sin decisión |
| R7 | Medir equilibrio antes de resolver bloqueos | M-2C no empieza hasta cerrar esta fase |

## 8. Decisiones que necesitamos de Fernando y ChatGPT (al cerrar la Parte 1)
1. R-1: A, A′, B u otra.
2. Si se elige A: regla de recolocación al revivir y si los caídos pasan a ocultarse.
3. R-2: primero el significado de «aturdido» (siguiente oportunidad de actuar o siguiente acción ofensiva); después a), b) o c).
4. Si la Parte 2 va en este mismo chat o en uno nuevo.
