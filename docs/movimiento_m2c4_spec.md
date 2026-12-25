# Athelia — M-2C.4: cierre de M-2C (especificación)

Fecha: 2026-12-25. Parte de `docs/movimiento_m2c_spec.md` (§9, compuerta de cierre), `docs/movimiento_m2c_medidas.md`, `docs/movimiento_m2c_a1_informe.md` y `docs/movimiento_m2c_a2_informe.md`. Estado de partida: `ai_movement_for: ["enemy", "companion"]` y `enforced_for: ["player"]`, validados en partida real; commits subidos a GitHub por Fernando.

## 1. Qué es M-2C.4 y qué no es

**Es** el cierre de M-2C: líneas base de producción, tabla de pruebas incompatibles, documentación al día e informe final.

**No es** desarrollo. **No se toca `core/`, `ui/` ni `data/`.** No se abre A3 ni A4. No se corrige ninguna observación pendiente (§6): se registra. El agente no hace `push`.

## 2. Decisiones adoptadas

| # | Decisión |
|---|---|
| D1 | M-2C se cierra con **A3 pospuesto** y A4 no previsto. Si Fernando quiere A3 más adelante, será una fase nueva con su propia spec |
| D2 | Las comprobaciones en partida que faltan (compañero con arma a distancia, Lanzar piedra, ausencia del aviso «todavía no limita») pasan a **pendiente de próximas partidas**; no bloquean el cierre |
| D3 | El `push` lo hace Fernando |

**Estado de producción que queda congelado al cerrar:** movimiento activo para el protagonista, los enemigos y los compañeros; alcance exigido solo al protagonista; A3 pospuesto; A4 no previsto. La línea base resultante es la **referencia para cualquier futura modificación del combate**, no una propuesta de equilibrio nueva.

## 3. Bloque 4a — Líneas base de producción

Con la configuración tal como está en `data/` (sin interruptores por línea de comandos), semilla base 1000, muestreo activado, árbol limpio, sin `--allow-dirty`, política `advance`, N=300:

| Etiqueta | Invocación |
|---|---|
| `m2c4_prod_advance_all` | `--scenario=all` (1500 combates) |
| `m2c4_prod_advance_chain` | `chain_forest_lair` (300 cadenas) |
| `m2c4_prod_advance_nopot` | `chain_forest_lair_nopot` (300 cadenas) |

Comprobaciones, en este orden:
1. **Reproduce E2 `advance` de M-2C.1b** (que era idéntica a E1b `advance`). Se compara con la herramienta de comparación pareada de M-2C.1b, combate a combate. Se distinguen dos tipos de diferencia:
   - **Mecánicas** (resultados, rondas, acciones, movimientos, daño y secuencia de eventos): **lo esperado es identidad.** Si aparece una, se lista sin interpretarla y **se para**; no se arregla dentro de M-2C.4. Pueden venir de A1/A2 o de un cambio de código posterior.
   - **De metadatos** (esperadas): `config_hash`, versión, commit, etiquetas de ejecución y cualquier campo que identifique los interruptores. No se exige identidad byte a byte de los ficheros completos.
2. **Las 10 primeras cadenas** (las de `chain_forest_lair --n=10` de A2): es la comprobación del «1 de 10». Es una lectura de la serie de 300, sin series nuevas, y el informe indica: las semillas de las diez cadenas; victorias y derrotas; su correspondencia con las diez primeras de E2 `advance`; y **la confirmación, leyendo el código, de que la serie N=10 usa exactamente el mismo esquema de semillas que la de N=300** (no basta con que ambas usen la base 1000: el generador no debe depender del tamaño de la serie ni del orden de ejecución). Si se confirma, no se repite N=10; si no, se informa y se para.
3. **E0 sigue reproduciéndose:** `--scenario=all`, N=300, interruptores vacíos **solo en esa ejecución** (sin modificar los ficheros de producción), política `none`, muestreo apagado. Esperado: 1437 victorias de 1500 (referencia de M-2C.0 y M-2R, que corresponde a `all`, no a las cadenas). Si no coincide, se para. No se repiten otras series históricas.

Resultado en `docs/movimiento_m2c_lineas_base.md`: tabla con etiqueta, commit, `config_hash`, victorias, rondas medias y comprobaciones. **No se borra ninguna línea base anterior** (M-1C, M-2R `none`, series de M-2C.1b). Las series son reanudables, y una con `git_dirty` o error de script no cuenta.

`hold` y `none` no se repiten: sus cifras siguen en M-2C.1b y M-2C.2a. Tampoco se hacen series N=500 ni se repiten las partidas manuales pendientes.

## 4. Bloque 4b — Documentación

**Fase 0 de documentos (antes de corregir nada, porque la documentación ya ha descrito mal el código otras veces):** abrir cada fichero y confirmar lo que dice hoy.

1. **Incoherencias señaladas en la spec de M-2C §9.7:** la línea de moral rota de `docs/movimiento_m2r_informe.md` §7; la cita de «pendiente Windows» en `docs/movimiento_m2r_continuaciones_informe.md` (Fernando ya lo confirmó en partida real antes de M-2C.1a y el 2026-12-19); las cifras de la cadena (cadenas frente a combates) donde aparezcan. Se corrigen solo las que la lectura confirme, con cambios mínimos y sin reescribir el histórico.
   **Documentación histórica:** una referencia antigua (por ejemplo, a caídos que ocupan casilla) puede ser correcta para la versión que describía. No se actualiza indiscriminadamente al comportamiento actual: solo se corrige lo que sea realmente una incoherencia.
2. **Tabla de pruebas incompatibles** (spec M-2C §9.5), en el informe final: nombre, interruptor, motivo y qué prueba cubre ese comportamiento con la configuración activa. Se compila de los informes de A1 (`movimiento_m2c_a1_informe.md`) y A2 (`movimiento_m2c_a2_informe.md`) y se verifica contra los ficheros. **Debe reflejar el estado actual**, no el anterior a A2: una prueba que ya apaga el interruptor dentro de sí misma consta como **compatible por aislamiento**, no como rota.
3. **Documentos generales** (sin hacerlos crecer):
   - `athelia_historial_spikes.md`: **un párrafo** para M-2C con enlace al informe.
   - `athelia_referencia_sistemas.md`: el estado actual del movimiento y el alcance, editado en su sitio.
   - `athelia_lecciones_tecnicas.md`: solo las lecciones nuevas. La caché `.godot` obsoleta se documenta como **problema del entorno de importación y validación**, no como defecto del combate. Las lecciones de M-2C.2a §2.3 describen **qué datos no permiten inferir** (el `defend` del jugador no genera `action_result`, el muestreo de IA se lee con el turno cerrado, E0 sin muestreo), sin presentar métricas deducidas como observaciones directas.
   - `estado_actual.md`: tabla y pendientes.

## 5. Informe final

`docs/movimiento_m2c_informe.md`: qué se hizo (M-2C.0 a A2), estado final de los interruptores, líneas base, tabla de incompatibles, decisiones y pendientes. Breve, con enlaces a los informes de cada paso.

## 6. Pendientes que quedan fuera de M-2C (se registran, no se corrigen)

- **A3** (`enforced_for` para enemigos y compañeros): pospuesto; requiere decisión expresa.
- **A4** (valores de `weapon_range` y `unarmed_range`): no previsto.
- **`no_targets`:** se registra la **ambigüedad del motivo** (¿«no hay objetivos válidos» o también «hay objetivos pero no recursos»?) sin afirmar que se deba a la falta de stamina.
- **Barrido:** la descripción dice «adyacentes»; el código solo comprueba el alcance del atacante. `max_targets: 2` explica por qué no afecta a cuatro. No se cambia la descripción ni la mecánica.
- **Emboscada:** perder el Defender por estar aturdido es coherente con las reglas actuales; es una cuestión de experiencia de juego que se puede valorar más adelante, no un fallo.
- **`iam2r_continuations`:** se registra la intermitencia conocida (70 ms frente a 80) **con sus condiciones de reproducción**. No se corrige la temporización en el cierre. No es una excepción abierta: si aparecen otros fallos o cambia el patrón del conocido, se investiga antes de dar por superada la batería.
- **Pendiente de ver en partida:** compañero con arma a distancia, Lanzar piedra, ausencia del aviso «todavía no limita».
- **Pasividad** de `hold` y `none` con alcance exigido: aceptada (Q1, P3).
- **Selección automática de objetivo** y **asimetría** con enemigos y compañeros: sin molestia; se revisan en A3 si se abre.
- **Sin datos** de las órdenes `protect` de Mira.

## 7. Compuerta de cierre

1. Árbol limpio y entorno verificados; batería sin fallos nuevos (39 escenas de IA y 3 de integridad). El intermitente conocido, si aparece, se repite solo y se anota con su patrón; cualquier otro fallo, o un cambio de patrón, se investiga antes de continuar.
2. Las tres comprobaciones de 4a resueltas: identidad **mecánica** con E2, lectura de las 10 primeras cadenas y E0 = 1437/1500.
3. Documentación al día y las incoherencias confirmadas, corregidas.
4. Informe `docs/movimiento_m2c_informe.md` y `docs/movimiento_m2c_lineas_base.md` escritos. Deben identificar expresamente: el **commit exacto** de código y datos de las líneas base; la **versión de Godot**; los **valores efectivos de los interruptores** además del `config_hash`; el resultado de la comparación mecánica con E2 y las excepciones de metadatos; y el **estado del árbol de trabajo antes y después** de las ejecuciones. Así se podrá distinguir en el futuro una regresión de una diferencia de configuración o de entorno.
5. Commits separados: documentación y, si lo hubiera, ficheros de series. Sin `push`.
6. Aprobación de Fernando. **Parada:** el siguiente paso solo se abre si Fernando lo pide.

## 8. Riesgos

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | La línea base de producción no reproduce E2 de M-2C.1b | Se para y se listan las diferencias; no se interpretan |
| R2 | `config_hash` distinto del de M-2C.1b | Esperado (los interruptores ahora vienen de `data/`); se compara por resultados, no por hash |
| R3 | Se corrigen incoherencias que ya estaban bien | Fase 0 de documentos: se abre cada fichero antes de editar |
| R4 | Series largas (1500 combates y 300 cadenas) | Reanudables; se informa del progreso |
| R5 | La documentación crece | Un párrafo por spike; estado actual editado en su sitio |
