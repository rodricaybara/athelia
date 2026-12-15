# Creación de personaje — diseño de la cultura bárbara

**Estado:** diseño de la primera versión acordado, con las decisiones posteriores a la Fase 0 (2026-12-13). Implementados los Spikes 28 (habilidades de arma), 29 (técnicas nuevas) y 30 (creación por profesiones: datos, pantallas, equipo y banco; informe `docs/spike_30.md`). Spike cerrado el 2026-12-15; el equilibrio de la aventura para las profesiones queda fuera, con las cifras de §30d como referencia.
**Base:** sistema de profesiones de RuneQuest Avanzado (RQA).
**Relacionados:** `profesiones_multiplicadores.md`, `profesiones_fase0_informe.md`, `spike_28_prompt.md`.

## Objetivo

- Algo jugable centrado en **una cultura, la bárbara**; ampliar a las demás si el juego funciona.
- Dejar las bases para añadir culturas. Principio propuesto: añadir una cultura = solo datos; las profesiones son de cada cultura.
- La aventura de Los Telmori es una prueba del motor; su personaje actual es de prueba y no condiciona este diseño.

## 1. Flujo del personaje

1. **Características:** tirada y asignación al principio, como ahora.
2. **Infancia** (hasta los 15): se entrena una sola habilidad básica de arma, la elegida. La iniciación marca la entrada como aprendiz en una profesión.
3. **Profesión** (15-21): mejora habilidades y enseña sus propias armas.
4. **A los 21** se es adulto: el jugador elige sus técnicas de combate iniciales y sale a correr aventuras.
5. **En la aventura:** un entrenador enseña las armas básicas que falten y después sus técnicas.

El origen familiar solo determina las experiencias de infancia disponibles; no bloquea profesiones. En las opciones «x o y» del manual, el jugador elige solo entre estilos de armas; el resto se fija en los datos. La magia queda fuera de la primera versión; el origen religioso da experiencias de conocimiento.

## 2. Cálculo de habilidades en la creación

**valor = base + (característica − 10) + infancia + profesión**

- Se calcula **una sola vez**; después la habilidad sube por el sistema normal de progresión. No se guarda el desglose.
- **Mínimo 1**, sin máximo (lo más alto ronda el 75).
- Al arma de la iniciación se le aplica después el **mínimo de 30**.

El modificador por característica no entra en las tiradas. Es una simplificación propia, no la fórmula del manual.

| Área | Característica |
|---|---|
| Agilidad, Manipulación, Sigilo | DES |
| Comunicación | CAR |
| Conocimiento | INT |
| Percepción | SAB |
| 1 mano, Proyectil | DES |
| 2 manos | FUE |

- **Curtir y Forzar cerraduras** pasan al área Manipulación (DES).
- La **mejora por uso** no cambia: sigue usando los `attribute_weights` de cada habilidad, donde más característica significa mejorar más despacio. El texto en pantalla pasa de «Acelera la mejora de» a **«Mejora el valor inicial de»**, según la tabla de arriba.

## 3. Armas y técnicas

Tres habilidades básicas de arma: **1 mano** (incluye puño y daga), **2 manos** y **Proyectil**. La Detención queda fuera de la primera versión.

El manual agrupa bajo «Arma Arrojadiza» todas las armas a distancia (tabla de la pág. 55) y hace dominar cada una por separado, salvo los arcos entre sí y las ballestas entre sí. Athelia las simplifica en dos habilidades:

| Habilidad | Armas |
|---|---|
| **Proyectil** (habilidad de arma) | Arco corto, arco compuesto, ballesta ligera, ballesta pesada, honda |
| **Arrojar** (habilidad general) | Jabalina y pilum, hacha arrojadiza, cuchillo, piedra |

### Valores

| Concepto | Valor |
|---|---|
| Base de 1 mano, 2 manos y Proyectil | 10 |
| Base de Arrojar | 25 (la del catálogo) |
| Iniciación, al arma elegida | +20 |
| Umbral para dominar y aprender técnicas | 30 (también Lanzar piedra con Arrojar) |
| Valor inicial de una técnica | el del arma − 10 |

El arma de la iniciación **nunca baja de 30**, tenga la característica que tenga. Todo personaje sale así con al menos un arma dominada.

**Usar y dominar:** cualquier arma tiene porcentaje y se usa con el ataque básico. Con 30 se **domina** y permite aprender sus técnicas. No es un estado aparte que haya que guardar. La profesión mejora sus armas, pero no garantiza el dominio.

### Armas en combate

- El **Ataque ligero** es el único ataque básico: porcentaje y daño salen del arma equipada (sin arma, puño: 1 mano).
- Una técnica solo se usa con un arma de su habilidad, y sin arma empuñada no vale ninguna. **Lanzar piedra**, con cualquiera.
- **Dos manos** es una propiedad de cada arma y quita el escudo: arcos y ballestas sí, honda no.
- No se cambia de arma en combate.
- Cada arma define su daño, su habilidad y si requiere dos manos; la fórmula de daño es la misma para todas. Los valores salen de las tablas de armas (pendientes).

### Técnicas

En combate, una técnica tira su propio porcentaje. La técnica **mejora con su propio uso**, y un acierto con ella puede mejorar también el arma.

| Habilidad | Técnicas | Estilo |
|---|---|---|
| 1 mano | Golpe sangrante, Ataque temerario, **Finta**, **Estocada precisa** | Habilidad y engaño |
| 2 manos | Ataque pesado, Golpe de poder, Barrido, Golpe aturdidor | Fuerza bruta |
| Proyectil | **Tiro certero**, **Tiro rápido**, **Tiro incapacitante** | Elegir el momento |
| Arrojar | Lanzar piedra | |

En negrita, las técnicas nuevas. «Ataque a distancia» desaparece: duplicaba el ataque básico.

| Técnica nueva | Porcentaje | Daño | Estamina / recarga | Efecto |
|---|---|---|---|---|
| Finta | el suyo | ×0,36 | 10 / 2 | +50 % de daño recibido (`vulnerable`, 2) |
| Estocada precisa | ×0,75 | ×1,8 | 15 / 2 | ignora 3 de armadura |
| Tiro certero | el suyo | ×1,8 | 20 / 2 | — |
| Tiro rápido | ×0,75 por disparo | ×1,2 por disparo | 20 / 2 | dos disparos |
| Tiro incapacitante | el suyo | ×0,96 | 15 / 3 | el enemigo hace un 50 % menos (`weakened`, 3) |

### Técnicas iniciales por profesión

| Profesión | A elegir | Lista |
|---|---|---|
| Guerrero | 3 | Todas las de sus armas dominadas |
| Noble | 2 | Finta, Estocada precisa, Ataque pesado, Golpe de poder, Tiro certero, Lanzar piedra |
| Cazador | 2 | Tiro certero, Tiro rápido, Tiro incapacitante, Golpe sangrante, Lanzar piedra |
| Pastor | 1 | Lanzar piedra, Tiro certero, Ataque temerario |
| Granjero | 1 | Golpe sangrante, Ataque pesado, Barrido |
| Pescador | 1 | Estocada precisa, Lanzar piedra, Golpe sangrante |
| Artista | 1 | Finta, Lanzar piedra, Ataque temerario |
| Fabricante | 1 | Golpe aturdidor, Golpe de poder, Ataque temerario |

- Solo se ofrecen las de armas dominadas, y ninguna se repite.
- Si quedan **menos opciones que técnicas a elegir**, la lista se completa con las del arma de la iniciación. Como esa arma siempre está dominada y tiene al menos tres técnicas, nunca faltan opciones.

Son listas de partida; se ajustan tras probar el juego.

## 4. Infancia: tres etapas, 21 experiencias

El jugador elige **una experiencia en cada etapa** (tres en total). Niñez e iniciación son comunes; el aprendizaje depende del origen (Subsistencia y medio natural; Oficios y comercio; Comunidad y guerra; Religión y conocimiento; Poder y administración). Más adelante se ampliará a 45. Cada experiencia da +10 a la primera habilidad y +5 a la segunda (cifras por ajustar); en la iniciación, +20 al arma y +5 a la otra.

**Niñez (5-8), común**

| Experiencia | Habilidades |
|---|---|
| Seguías huellas que los mayores no veían | Rastrear, Buscar |
| Trepabas donde nadie iba a buscarte | Trepar, Esconderse |
| Escuchabas a los ancianos junto al fuego | Escuchar, Hablar idioma propio |

**Aprendizaje (9-12), según el origen**

| Origen | Experiencia | Habilidades |
|---|---|---|
| Subsistencia y medio natural | Guardabas el rebaño de noche | Otear, Conocimiento Animal |
| | Recogías lo que daba la tierra | Conocimiento Vegetal, Buscar |
| | Revisabas las trampas antes del alba | Rastrear, Deslizarse en silencio |
| Oficios y comercio | Avivabas el fuego del taller | Fabricación, Inventar |
| | Llevabas la mercancía al mercado | Valorar objetos, Habla fluida |
| | Cargabas las barcas del río | Remar, Nadar |
| Comunidad y guerra | Cuidabas los caballos de los guerreros | Montar, Conocimiento Animal |
| | Peleabas con los mayores | Esquivar, Saltar |
| | Atendías a los heridos | Primeros auxilios, Conocimiento Humano |
| Religión y conocimiento | Aprendías los cantos del rito | Cantar, Conocimiento del Mundo |
| | Recogías hierbas para el chamán | Conocimiento Vegetal, Primeros auxilios |
| | Aprendías las estrellas y los caminos | Conocimiento del Mundo, Otear |
| Poder y administración | Asistías a los juicios del jefe | Oratoria, Conocimiento Humano |
| | Contabas el botín y el grano | Valorar objetos, Conocimiento del Mundo |
| | Llevabas recados entre clanes | Montar, Habla fluida |

**Iniciación (13-15), común: se elige el arma**

| Experiencia | Gana |
|---|---|
| Aguantaste en pie con hacha corta y escudo | 1 mano, Esquivar |
| Partiste el escudo de un veterano | 2 manos, Saltar |
| Tu primera pieza cayó sin llegar a verte | Proyectil, Deslizarse en silencio |

## 5. Profesiones (15-21)

El jugador elige libremente entre 8. Cada habilidad sube **multiplicador × 6** (los años por encima de 15). Los multiplicadores se dejan **fieles al manual** en la primera versión; son datos y se ajustan tras probarlo jugando. La tabla por habilidad, con las opciones «x o y» ya fijadas, está en `profesiones_multiplicadores.md`.

| Profesión | Suma de multiplicadores (generales + armas) |
|---|---|
| Cazador | 23 + 6 = 29 |
| Pastor | 23 + 5 = 28 |
| Pescador | 26 + 2 = 28 |
| Granjero | 25 + 2 = 27 |
| Guerrero | 19 + 6 = 25 |
| Noble | 19 + 6 = 25 |
| Fabricante | 24 + 1 = 25 |
| Artista | 23 + 1 = 24 |

Las sumas cuentan solo las habilidades que existen en Athelia.

### Armas por profesión

| Profesión | Arrojar | Armas y multiplicadores |
|---|---|---|
| Guerrero | x2 | Arma Arrojadiza x2, (1M x4 o 2M x4) |
| Noble | x1 | Arma Arrojadiza x2, (1M x4 o 2M x4) |
| Cazador | x2 | Arma Arrojadiza x4, 1M x2 |
| Pastor | x2 | Arma Arrojadiza x3, 1M x2 |
| Granjero | x2 | 1M x2 o 2M x2 |
| Pescador | x2 | Lanza 1M x2 |
| Artista | x2 | 1M x1 |
| Fabricante | x2 | 1M x1 |

**Arma Arrojadiza xN:** el jugador elige entre **Proyectil xN** y **Arrojar**, que suma xN al que ya da la profesión.

Intercambio asumido, a comprobar jugando: Arrojar sale más alto (un cazador llega a 61 frente a 34 con Proyectil, o 54 si se inició en él, sin contar el modificador), y Proyectil tiene más técnicas y alcance.

### Equipo y riqueza

La profesión da el equipo básico y la aventura solo lo propio de su historia (así no se duplica). Las **armas de combate** corresponden a lo que el personaje domine o haya elegido; cuchillos y herramientas se entregan siempre. Montura, barca y rebaño quedan como trasfondo.

| Profesión | Equipo principal | Riqueza (p.) |
|---|---|---|
| Artista | Instrumento, cuchillo, hacha pequeña | 30 |
| Cazador | Arma a distancia, hacha de mano, cuchillo, cepos | 120 |
| Fabricante | Herramientas, martillo, hacha de mano, cuchillo | 120 |
| Granjero | Armadura de cuero duro, hoz, hacha de mano, cuchillo | 120 |
| Guerrero | Arma, arma a distancia, escudo, casco, armadura, montura | 200 |
| Noble | Arma, arma a distancia, escudo, casco, cuirbouilli, montura | 500 (el manual da 1920) |
| Pastor | Cayado, arma a distancia, hacha de mano, cuchillo | 120 |
| Pescador | Arpón, cuchillo, barca y redes | 120 |

Armadura, provisional hasta ver las tablas: cuero duro 1, cuirbouilli 2.

## 6. Progresión, partidas y compañeros

- Se **elimina la regla de los 3 fallos**; para optar a mejorar sigue haciendo falta al menos un acierto.
- El **entrenamiento gratuito** queda solo en desarrollo.
- **No se migran** las partidas antiguas (son de prueba); el héroe de pruebas sí recibe valores de arma.
- **Mira:** 1 mano igual a su Ataque ligero actual; conserva sus técnicas.
- Los enemigos quedan como están.

## 7. Plan de implementación

1. **Spike 28 — Habilidades de arma:** las tres habilidades, objetos, dominio, progresión y ventana.
2. **Spike 29 — Técnicas nuevas:** antes que la creación, porque las tres de Proyectil son nuevas.
3. **Spike 30 — Creación por profesiones** (hecho): datos, pantallas, equipo y medida del equilibrio. Flujo real: Atributos → Nombre → Origen → Niñez → Aprendizaje (según el origen) → Iniciación → Profesión y armas → Técnicas → Resumen. La niñez es común a todos los orígenes. Volver atrás conserva lo válido y avisa de lo elegido antes. La pregunta abierta de guardar origen y profesión se resolvió con claves opcionales del guardado (`culture_id`, `origin_id`, `profession_id`). Medida: solo Guerrero y Noble pasan la cadena inicial de la aventura (44 % y 60 %).
4. **Después:** unificar Esquivar y Esquiva en un spike propio. Hasta entonces, la descripción de Esquivar avisa de que no actúa en combate.

## 8. Pendiente

- Rebalancear Finta y revisar el 75 % de Estocada precisa (`spike_29.md`).
- Armadura en los enemigos: sin ella, ignorarla no tiene efecto.

- Tablas de armas y armaduras (las aporta Fernando).
- Magia (fase posterior).
- Más técnicas para Arrojar (hoy solo Lanzar piedra).
- La tabla de padres bárbaros transcrita para Fabricante llega a 97: falta el tramo 98-00.
- Versión de Godot: `project.godot` es 4.8 y las instrucciones del proyecto dicen 4.7.2.
