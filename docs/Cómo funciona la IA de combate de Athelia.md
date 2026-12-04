# Cómo funciona la IA de combate de Athelia

Dec 3, 2026 · @Fernando

En cada turno, cada enemigo y la compañera puntúan todas las acciones que pueden hacer, aplican su personalidad y eligen con un poco de azar controlado, usando solo lo que un combatiente podría ver.

## Cómo decide un turno

Cada decisión sigue los mismos seis pasos, para enemigos y para la compañera.

1. **Opciones legales.** El motor de combate prepara la lista: cada habilidad que el combatiente puede pagar, que no está en espera y que no está bloqueada, combinada con cada objetivo válido. La IA nunca inventa una acción ni duplica las reglas.
2. **Una foto de la situación.** De sí mismo conoce todo con exactitud (vida, recursos, estados). De los demás solo ve lo observable: un tramo de salud (sano, herido, grave), un nivel de amenaza y los estados visibles. La foto está congelada: la IA no puede alterarla mientras decide.
3. **Puntuación.** Cada opción recibe una nota que suma seis consideraciones con el peso de su personalidad: daño esperado, coste en recursos, utilidad del efecto, vulnerabilidad del objetivo, amenaza del objetivo y riesgo propio. A eso se añaden tres empujones: preferencia de objetivo, orden recibida y bonus de supervivencia (cuando la vida baja de un umbral, defenderse, recuperarse o huir suben).
4. **Objetivo preferido.** Cada personalidad tiene una preferencia (el más débil, el más peligroso, el último que lo atacó, uno al azar o ninguna). Los empates se resuelven con el azar propio de la IA.
5. **Elección ponderada.** No siempre gana la mejor nota: entran en el sorteo todas las opciones que quedan dentro de un margen (la «flexibilidad») respecto a la mejor, y las más cercanas pesan más. Con flexibilidad cero siempre gana la mejor.
6. **Petición y recuperación.** La IA pide la acción. Si ya no era legal (por ejemplo, el objetivo cayó entre medias) vuelve a decidir, hasta dos reintentos. Si sigue fallando, hace una acción de reserva (defender o recuperar) y, si no hay ninguna, pasa el turno. Toda acción de IA termina siempre con exactamente un cierre de turno.

Dos reglas de honestidad: la IA solo usa información observable (por ejemplo, para saber si puede rematar a un rival usa el techo de su tramo de salud, no su vida real), y las acciones sin efecto (recuperar o defender cuando no cambian nada) se descartan antes de puntuar.

## Personalidades: los perfiles de comportamiento

Un perfil es un conjunto de datos, no código: pesos de las consideraciones, preferencia de objetivo, flexibilidad, umbral de supervivencia y configuración de moral. Cada tipo de personaje apunta a un perfil. Al cargarse se validan; si falta o está mal formado, se usa un perfil seguro (sin preferencia, sin huida, sin moral) y se avisa.

| Perfil | Quién lo usa | Objetivo preferido | Reacción al peligro |
| --- | --- | --- | --- |
| Bestia | Lobos | Al azar o el último que le atacó | Sin moral: lucha hasta el final |
| Bandido | Guerreros débiles y enemigo genérico | El más débil | Moral frágil: huye con facilidad |
| Soldado | Guerreros Telmori | El más peligroso | Moral firme en teoría; tras el ajuste final huye en cerca del 40 % de los combates |
| Cobarde | Nadie todavía | El más débil | Moral muy frágil (definido, sin asignar) |
| Compañero | Mira | Ninguna propia; la fija la orden | Sin moral ni huida; obedece órdenes |

No son cuatro niveles de inteligencia, sino cuatro maneras de afrontar el peligro.

## Las órdenes a la compañera

La compañera decide con el mismo evaluador que los enemigos. El jugador le da una orden general, que funciona como un empujón en la puntuación, nunca como una obligación: la orden **no elimina opciones** y su fuerza se multiplica por la obediencia de la compañera.

| Orden | Qué favorece | Qué se midió |
| --- | --- | --- |
| Libre | Nada | Referencia |
| Proteger | Atacar a quien último golpeó al protagonista | No protege: ese atacante cambia cada ronda; subirla empeora las victorias |
| Atacar al más débil | Remates y objetivos heridos | Funciona como esperado |
| Atacar al más peligroso | Objetivos con amenaza alta | La mejor: los soldados hacen un 44 % menos de daño |
| Defensiva | Defender y recuperar | Aceptable desde que defenderse dura dos turnos |
| Ahorrar | Penaliza lo caro en estamina | Ahorra estamina sin perder victorias |

Cómo se maneja:

- Cada compañero tiene una orden por defecto, elegida en la pantalla de grupo y guardada con la partida. Cada combate empieza con ella.
- En combate se cambia durante el turno del jugador, con un botón o un atajo. Cuenta la última selección. No se puede cambiar durante la resolución de otra acción ni en el turno enemigo.
- Si el protagonista cae, no hay fase de jugador y la compañera mantiene su última orden.
- Una orden puede no aplicarse (por ejemplo, proteger cuando nadie ha atacado al protagonista). Entonces no aporta nada y el registro lo indica.

## Moral y huida de los enemigos

La moral es individual (la antigua moral de grupo por vida se eliminó). Se calcula al empezar el turno de cada enemigo que tenga moral: parte de un valor base y resta penalizaciones.

- Muerte de un aliado, o del líder, que pesa más.
- Un golpe grande (a partir de una fracción de su vida máxima).
- El tramo de salud en que se encuentra (solo cuenta el más alto alcanzado).
- Estar en inferioridad numérica, que se recalcula sola e incluye a los refuerzos.

Cada suceso penaliza una sola vez, aunque la noticia llegue repetida. Hay tres estados, con histéresis para que no oscile en el umbral:

- **Firme:** comportamiento normal.
- **Vacilante:** más prudente, menos agresivo y más impredecible (sus decisiones se vuelven más aleatorias).
- **Roto:** definitivo en ese combate. Si puede huir, huye sin pasar por la puntuación; si no puede, sigue luchando con las reglas de vacilante.

Al huir, el enemigo sale del combate de forma inmediata, no vuelve a actuar y cuenta como inactivo para la victoria. En pantalla desaparece su ficha pero su hueco se conserva, y el registro cuenta las dudas y las huidas.

## Cómo acaba un combate y qué se informa

El desenlace lo decide un solo punto del motor, con prioridad: huida del protagonista, victoria, derrota.

- **Victoria:** no queda ningún enemigo activo (muertos o huidos).
- **Derrota:** el protagonista está caído y no queda ningún compañero en pie.
- **Último aliento:** si el protagonista cae pero un compañero sigue en pie, el combate continúa. Si el grupo gana, el protagonista se levanta con 1 punto de vida y se anota como rescatado.

Justo antes de cerrar, el motor publica un resultado completo: desenlace, rondas, si hubo rescate y el estado final de cada participante (en pie, incapacitado, muerto, huido; «rendido» está reservado para el futuro). Hoy solo lo consume el registro de pruebas: la narrativa todavía no reacciona a quién murió o huyó.

## Registro, reproducibilidad y banco de pruebas

**Registro.** Cada combate escribe un fichero con una línea por suceso: cabecera (versión de la IA, huella de la configuración, huella del escenario, semillas), cada decisión con el desglose de su puntuación, el resultado real de cada intento, los cambios de orden, los cambios de moral, las huidas y el resultado final. Permite distinguir si un fallo viene de los pesos o de la estimación del motor.

**Reproducibilidad.** La IA usa su propio generador de azar, independiente del de las reglas. Con la misma situación y el mismo estado del generador, la decisión es la misma. La versión de la IA se sube a mano cada vez que cambia lo que decide (hoy 0.6.0) y cada cambio queda anotado en un registro de versiones.

**Banco de pruebas.** Herramientas aparte, que el juego no conoce:

- Un jugador automático que elige acciones por una política de datos y bebe poción al bajar de cierta vida.
- Un ejecutor de series con una semilla distinta por combate, comparable entre series, que además encadena combates (emboscada y guarida) arrastrando la salud.
- Un informe que agrega cientos de combates: victorias, rondas, daño recibido y repartido, huidas por perfil, cambios de objetivo y uso de cada orden.

Cada fase de la IA se cerró además con pruebas automáticas y con partidas reales.

## Qué se midió y qué queda pendiente

La cadena de referencia (emboscada y guarida, 300 combates por serie, orden «atacar al más débil») da un 79,0 % de victorias en unas 12 rondas por combate. Con una poción por personaje el grupo gana el 82,3 % y sin pociones el 27,3 %: encadenados, los combates son mucho más duros que aislados.

| Indicador | Medido | Objetivo |
| --- | --- | --- |
| Victorias de la cadena | 79,0 % | 75–90 % |
| Cambio de objetivo | ≈ 49 % | ≤ 35 % |
| Remate posible del golpe pesado | ≈ 96 % | ≤ 50 % |
| Primera huida (parte del combate) | 79 % | ≤ 60 % |
| Huida de bandidos | 62,8 % | algo menos |
| Huida de soldados | 39,9 % | algo menos |

La primera huida llega tarde porque la moral solo baja por aliados muertos, que no se recuperan; hacen falta más sucesos, como la muerte de un líder. Con 300 combates por serie solo se distinguen diferencias de unos 7 puntos de victorias.

**Pendiente.** Asignar el perfil cobarde, el golpe de poder del jugador automático, la guarida sigilosa encadenada, una orden que de verdad proteja a un aliado, y afinar costes y valores provisionales. Se pospuso esa fase de ajuste (IA-6) porque el rediseño de la ventana de combate puede cambiar el sistema y obligar a reajustar o rediseñar la IA.
