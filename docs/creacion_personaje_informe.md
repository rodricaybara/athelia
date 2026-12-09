# Athelia — Spike 26 (Character Creation): informe de cierre

*2026-12-09. Fase 26d: integración, validación en partida y cierre documental. Spec vigente: `docs/creacion_personaje_spec.md` (puesta al día en esta fase; resumen de cambios en su §15). Informes previos: `docs/creacion_personaje_26a_informe.md`, `26b`, `26c`.*

**Estado:** código y documentación cerrados; **validación en partida ejecutada por Fernando el 2026-12-09: todo correcto; spike cerrado** (resultados abajo).

## Resultado del spike

La pantalla de creación explica las dos tiradas, la correspondencia fila → característica y qué derivados y skills dependen de cada atributo, sin cambiar reglas, fórmulas ni flujo. Cuatro fases: 26a (core y ViewModel), 26b (etapa 1, layout L1), 26c (nombre y resumen) y 26d (cierre). Tres cambios aditivos del contrato de §5, todos aprobados: `skill_name_keys`, `gear_name_keys` y `derived_groups`.

## Fase 0 de la 26d (código real de las tres fases)

| Comprobación | Resultado |
|---|---|
| `Color(...)`, `modulate`, `StyleBoxFlat.new()`, tamaños de fuente sueltos en View y componentes | Ninguno. `CCDie` usa `Color.TRANSPARENT` (constante del motor) y `CCAttributeCard` `modulate.a` con `UITokens.DISABLED_ALPHA`. El `.tscn` no tiene colores, fuentes, offsets ni mínimos fijos. |
| Accesos de la View o de los componentes a autoloads o a core | Ninguno. La View solo usa miembros públicos del ViewModel; ningún `_vm._x`. |
| Restos de `BtnRoll`, `CC_BTN_ROLL`, `CC_ROLL_TITLE`, `CC_SUMMARY_SKILLS`, `CC_SUMMARY_EQUIPMENT` | Ninguno (en escena, scripts, prueba ni CSV). `CC_SUMMARY_SKILLS_TITLE`/`_EQUIPMENT_TITLE` son las vigentes. |
| CSV (90 claves) frente a `tr()` | Sin claves duplicadas, sin celdas vacías en ES/EN, sin filas con columnas de más. Toda clave literal usada existe; las 20 que no aparecen como literal (`CC_DERIVED_*`, `CC_ATTR_*_SHORT/_DESC`, `CC_DERIVED_GROUP_*`) se componen con prefijo + id y existen para todos los atributos, derivados y grupos actuales. Sin claves huérfanas. |
| Razones de `changed` del ViewModel frente a los casos de la View | Las 12 razones emitidas tienen caso; ninguna cae en `_:`. |
| `class_name` | Solo `CCDie`, `CCAttributeCard`, `CCPipGlyph` y `CharacterCreationViewModel`; la View no declara el suyo (ya hay una clase global). |
| Indentación / parse | Sin mezcla de tabuladores y espacios. |
| Avisos nuevos del Depurador | No se pueden ver desde aquí: lo comprueba Fernando (V0). Del código, los únicos `push_warning`/`push_error` son de contrato (razón desconocida, config ausente, `NAME_PATTERN`). |

**Hallazgos (sin corrección de comportamiento):**

1. `get_attribute_info().skill_name_keys` no tenía prueba propia (solo la tenía `get_summary_data()`). **Corregido:** tres comprobaciones nuevas en `_test_attribute_info()` (una clave = `name_key` por cada skill de cada atributo, todas traducen con `tr(clave) != clave`, y CAR vacío). `ia26a`: 138 → **141 esperadas** (sin ejecutar aquí; las ejecuta Fernando en V0).
2. `request_back_to_menu()` pasa a `TRANSITIONING` sin comprobar que `GameLoop` acepta la transición (patrón que el Spike 24 corrigió en menú y Game Over). `CHARACTER_CREATION → MENU` es válida, así que no se ha visto fallar. Pendiente anotado, no tocado (sin cambios de comportamiento en esta fase).
3. Siete nodos con nombre único que el script no usa (`LeftBox`, `BottomPanel`, `InfoPanel`, `DerivedPanel`, `SummaryAttrPanel`, `SummaryIdentityPanel`, `SummaryKitPanel`): cosméticos, no se tocan sin abrir el editor.
4. Un `print` («Player creado») del ViewModel es anterior al rediseño.
5. Esc fuera del modal no hace nada (no hay «Esc = volver al menú»): comportamiento heredado, no es regresión.

Las copias `character_creation_screen-1.*` ya no existen en `ui/character_creation/`.

## Ficheros de la 26d

| Fichero | Cambio |
|---|---|
| `test/test_character_creation_viewmodel.gd` | +3 comprobaciones de `skill_name_keys` en `get_attribute_info()`. |
| `docs/creacion_personaje_spec.md` | Puesta al día con el código (§2 D9, §3, §4, §5, §6, §7, §8, §9, §11, §13) y nueva §15 con el resumen de cambios. |
| `docs/creacion_personaje_informe.md` | Este informe. |
| `docs/athelia_historial_spikes.md` | Párrafo del Spike 26 reescrito (uno solo, con enlace a los informes). |
| `docs/athelia_referencia_sistemas.md` | Estado actual de Character Creation editado en su sitio (API de lectura completa, formato del nombre, View). `AttributeResolver` y `AdventureStarter` ya estaban al día desde la 26a. |
| `docs/athelia_ui_architecture.md` | Fila de CharacterCreation: pantalla y componentes locales. |
| `docs/athelia_lecciones_tecnicas.md` | Solo lecciones nuevas (5). Las de claves de nombre de skill sin regla única y la de `class_name` global ya existente estaban desde la 26b y no se repiten. |
| `docs/estado_actual.md` | Tabla del Spike 26, recuento de pruebas (16), pendientes (incluye Stamina/Estamina y Vida/Salud en otras pantallas), «Sin validar» y retirada de Character Creation de «Fuera del hito». |
| `docs/athelia_estructura_carpetas.md` | Rutas nuevas (`character_creation.json`, `ia26a_test.tscn`) y comentarios al día. |
| `docs/README.md` | Solo la línea de pantallas migradas: el Design System no cambia (los tres componentes son locales). |

## Lista de validación en partida (spec §11 y §12)

Dos pasadas completas: **A** = español a 1152×648 (ventana); **B** = inglés a 1680×1050. El idioma se cambia en el menú principal antes de «Nueva partida». Marca cada casilla y anota lo raro.

| # | Comprobación | A | B |
|---|---|---|---|
| **V0** | Abre el editor una vez. `.\test\run_ia_tests.ps1`: 16 pruebas, «0 fallos» y «errores de script: 0» en todas; `ia26a` = 141 OK (si da 138, la prueba nueva no se aplicó). Las 5 advertencias y el error provocados de `ia26a` son esperados. Depurador → Errores vacío de avisos nuevos al terminar todo el recorrido. | | |
| **V1** | Nueva partida: la pantalla sale con la tirada ya hecha («Tirada 1 de 2»), 3 dados físicos y 3 resilientes, Fuerza en foco a la derecha, derivados en «Pendiente · …», «Continuar» deshabilitado pero legible, «Repetir tirada» con «queda 1». | | |
| **V2** | Layout: nada recortado ni solapado; tarjetas sin descripción en A y con ella en B; dados más pequeños en A; «Repetir tirada» solo a la izquierda en A, a la izquierda y en la barra inferior en B. | | |
| **V3** | Asignar los seis (dado → tarjeta): el dado pasa a hueco punteado «→ atributo», la tarjeta muestra el valor y «Pulsa para liberar»; progreso «X/6» y lista de pendientes correctos. | | |
| **V4** | Cruce de grupo: con un dado 3D6 seleccionado, CON/INT/SAB **sin asignar** se atenúan y pulsarlas da el aviso sin asignar nada; clic otra vez en el dado lo deselecciona; las tarjetas ya asignadas del otro grupo no se atenúan. | | |
| **V5** | Liberar y reasignar: libera una tarjeta (el valor vuelve a los dados) y ponlo en otra del mismo grupo; repite con dos dados de **igual valor** (si sale) y comprueba que el hueco y la liberación corresponden al valor correcto. | | |
| **V6** | Derivados: «Pendiente · atributos que faltan» baja al asignar; con 6/6 salen valores. Comprueba a mano: Vida máx. = CON×5; Estamina máx. = CON×2 + FUE×1,5; los valores no cambian al liberar y volver a asignar lo mismo. | | |
| **V7** | Foco/hover y Tab en cada atributo: FUE (derivados y skills de ataque), DES, CON (vida y estamina, sin skills), **INT (sin derivados, 3 skills: percepción, rastrear, buscar)**, SAB (iniciativa y 3 skills), **CAR («Sin efecto mecánico por ahora»)**. Nombres de skill traducidos, ninguno crudo (`SKILL_…`). Tab recorre dados y tarjetas; Enter/Espacio = clic. | | |
| **V8** | Repetir tirada: modal (foco inicial en Cancelar; Esc cancela y devuelve el foco; Tab alterna entre sus dos botones). Aceptar: seis resultados nuevos, asignaciones liberadas, «Tirada 2 de 2», botón de repetir deshabilitado en todas partes. No hay tercera tirada. Repite con 0 asignados, con asignación parcial y con 6/6 en otra partida. | | |
| **V9** | «Continuar» (6/6) → nombre. Casos: vacío (error), 21 letras (error de longitud), `Ana2` y `Ana_` (error de formato), `Ana  María` con dos espacios interiores (error), ` Ana María ` con espacios en los extremos (válido, se recorta), `Íñigo` y `Núria` (válidos). El error se ve bajo el panel. | | |
| **V10** | **Volver desde nombre:** «Volver a la asignación» conserva dados, asignaciones, derivados, «Tirada N de 2» y el estado de «Repetir tirada» (deshabilitado si ya se usó; en una partida sin repetir, sigue disponible y funciona); «Continuar» sigue habilitado; al volver a nombre, el texto escrito se conserva. | | |
| **V11** | Resumen: nombre, 6 atributos, derivados agrupados (Supervivencia: vida y estamina; Combate: 4) iguales que en la etapa 1, **8 habilidades** y **5 piezas de equipo** con nombre traducido, **50 de oro**. «Volver» va a nombre (no a asignación). | | |
| **V12** | Cambio de idioma con la pantalla abierta (solo si tienes la herramienta de depuración): etapa 1 y resumen se retraducen sin perder estado. Si no, basta con A (ES) y B (EN) completos. | | |
| **V13** | «Volver al menú» desde cada etapa: vuelve al menú; «Nueva partida» de nuevo da una pantalla limpia (tirada 1 de 2, sin asignaciones ni nombre anteriores). | | |
| **V14** | Confirmar: entra en la aventura igual que antes (escena de llegada al pueblo de Los Telmori, Mira en la party). Menú del jugador (P): nombre correcto, Vida y Estamina máximas = las del resumen; Loadout, Inventario (5 piezas equipadas) y árbol de habilidades (8) con datos. Oro 50 en la tienda. | | |
| **V15** | **Guardar y cargar:** guarda en un NPC savepoint (sheriff), vuelve al menú, «Cargar partida» y comprueba nombre, atributos (menú del jugador), Vida/Estamina máximas, 8 skills, equipo y oro idénticos a antes de guardar. | | |
| **V16** | Segunda creación sin cerrar el juego: Game Over (o menú) → «Nueva partida» → crear otro personaje distinto. Sin restos del anterior (nombre, atributos, equipo duplicado, party con Mira dos veces). | | |
| **V17** | Pruebas de IA en verde (parte de V0): runner completo, 16 pruebas, sin `[FAIL]`. Si alguna de IA falla, apunta cuál: la 26 no toca combate ni IA. | | |

## Criterios de aceptación (§12) → dónde se comprueban

Explicación de las dos tiradas y correspondencia fila → característica: V1, V2. Asignar/liberar/reasignar, no cruzar de grupo, una sola repetición: V3, V4, V5, V8. Derivados = resolver, «Pendiente» sin inventar: V6. Información de datos y sin efectos inventados (INT con skills, CAR vacío): V7. Resumen con kit, equipo y oro reales: V11. Creación y arranque idénticos: V14, V15, V16.

## Resultados de la validación

Ejecutada por Fernando (2026-12-09), sin fallos que corregir:

- **Etapa 1:** todo OK.
- **Nombre:** todo OK.
- **Resumen:** todo OK.
- **Menú y partida** (volver al menú, entrada en la aventura, guardar y cargar): todo OK.
- **Crear un segundo personaje sin cerrar el juego:** no se puede hacer en el flujo actual (el juego no permite volver a Character Creation en esa situación). No es un fallo de la pantalla ni una regresión; no hay cambio de código. Si en el futuro se quiere permitir (p. ej. tras Game Over), será una funcionalidad aparte.
- **Pruebas de IA:** `.\test\run_ia_tests.ps1`, 16 pruebas, 0 fallos y 0 errores de script; `ia26a` = 141 OK (las 3 comprobaciones nuevas de `skill_name_keys` aplicadas).

## Pendientes tras la 26d

Unificar «Stamina/Estamina» y «Vida/Salud» en el resto de pantallas; iconos de atributo y de habilidades y objetos del resumen (con tooltips); `request_back_to_menu()` sin recuperación si `GameLoop` rechaza la transición; siete nombres únicos sin uso en el `.tscn`. Todo recogido en `estado_actual.md`.
