# Athelia — M-2D.2: series con el desempate (informe)

Fecha: 2026-12-27. Spec: `docs/movimiento_m2d2_spec.md`. Implementación: commit `1f43e35`. Series ejecutadas en Linux (Godot 4.8.stable); no se activó nada en `data/`.

## 1. Conclusiones

- **La regla hace lo que dice.** Con ella no queda ningún turno P, toda intervención con un empatado alcanzable termina pudiendo atacarlo y la réplica del planificador no difiere nunca.
- **En la configuración actual del juego (E2) no tiene efecto apreciable:** victorias `chain` 0,0 (1,2) y `nopot` −0,7 (0,5); los ataques enemigos por turno no cambian.
- **No recupera la presión enemiga que se pierde al exigirles alcance.** En `all`, la distancia a E2 en ataques por turno pasa de −0,126 a −0,113; en `chain`, de −0,171 a −0,166; en `nopot`, de −0,210 a −0,200.
- **Con alcance exigido, favorece al jugador en las cadenas con pociones.** `chain`: PE+T − PE = +7,0 (3,5) puntos y E3+T − E3 = +16,3 (3,3). La primera cifra está justo en el umbral de 7 y con mucho error; la segunda lo supera con claridad. `nopot` no llega (+0,7 y +1,7).
- **Criterio fijado en la spec:** hay cambio de equilibrio en `chain`, así que activarla en una configuración con alcance enemigo es decisión tuya.

**Recomendación:** dejar la regla apagada. Hoy no cambia nada apreciable y, si más adelante se exige alcance a los enemigos, no corrige el problema que se buscaba y además facilita las cadenas.

## 2. Validez

- **Control E2 (cierra la reserva):** 2100 de 2100 registros de `runs.jsonl` idénticos a los de Windows (salvo `log_files`).
- **Referencias sin regla:** E2 es ese control; PE y E3 son las series de M-2D.1 en Linux, ya cotejadas entonces con Windows.
- **Nueve series con regla:** N=300, semilla base 1000, política `advance`, muestreo activado. 0 errores de script, 0 combates cortados, 0 combates sin cierre.
- **Cabeceras:** el código de las series estaba sin commit en la copia de Linux (`git_dirty` true); antes de probarlo en Windows comparé los 10 ficheros entregados con los tuyos y eran idénticos.
- **Comprobación cruzada:** victorias y ataques por turno de E2, PE y E3 reproducen los publicados en M-2D.0.
- **Traza (nueve series):** todos los controles a 0, 0 fallos de intervención, 0 turnos sin asignar.

## 3. Victorias

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| wolves_3 | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) |
| weak_warriors_3 | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) | 300/300 (100,0 %) |
| forest_ambush | 281/300 (93,7 %) | 281/300 (93,7 %) | 299/300 (99,7 %) | 300/300 (100,0 %) | 295/300 (98,3 %) | 295/300 (98,3 %) |
| lair_alerted | 262/300 (87,3 %) | 265/300 (88,3 %) | 274/300 (91,3 %) | 279/300 (93,0 %) | 274/300 (91,3 %) | 294/300 (98,0 %) |
| lair_stealth | 286/300 (95,3 %) | 286/300 (95,3 %) | 292/300 (97,3 %) | 288/300 (96,0 %) | 285/300 (95,0 %) | 279/300 (93,0 %) |
| all (5) | 1429/1500 (95,3 %) | 1432/1500 (95,5 %) | 1465/1500 (97,7 %) | 1467/1500 (97,8 %) | 1454/1500 (96,9 %) | 1468/1500 (97,9 %) |
| chain | 141/300 (47,0 %) | 141/300 (47,0 %) | 168/300 (56,0 %) | 189/300 (63,0 %) | 159/300 (53,0 %) | 208/300 (69,3 %) |
| nopot | 12/300 (4,0 %) | 10/300 (3,3 %) | 54/300 (18,0 %) | 56/300 (18,7 %) | 40/300 (13,3 %) | 45/300 (15,0 %) |

Diferencias en puntos, emparejadas por escenario e índice (error estándar entre paréntesis).

**Efecto de la regla e interacción**

| Grupo | E2+T − E2 | PE+T − PE | E3+T − E3 | I_PE | I_E3 |
|---|---|---|---|---|---|
| wolves_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| weak_warriors_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| forest_ambush | 0,0 (0,0) | +0,3 (0,3) | 0,0 (0,0) | +0,3 (0,3) | 0,0 (0,0) |
| lair_alerted | +1,0 (1,4) | +1,7 (2,2) | +6,7 (1,7) | +0,7 (2,4) | +5,7 (2,1) |
| lair_stealth | 0,0 (0,5) | −1,3 (1,3) | −2,0 (1,8) | −1,3 (1,4) | −2,0 (1,8) |
| all (5) | +0,2 (0,3) | +0,1 (0,5) | +0,9 (0,5) | −0,1 (0,6) | +0,7 (0,6) |
| chain | 0,0 (1,2) | +7,0 (3,5) | +16,3 (3,3) | +7,0 (3,6) | +16,3 (3,4) |
| nopot | −0,7 (0,5) | +0,7 (2,8) | +1,7 (2,7) | +1,3 (2,8) | +2,3 (2,7) |

**Efecto de exigir alcance, con y sin regla**

| Grupo | PE − E2 | PE+T − E2+T | E3 − E2 | E3+T − E2+T |
|---|---|---|---|---|
| wolves_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| weak_warriors_3 | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) | 0,0 (0,0) |
| forest_ambush | +6,0 (1,5) | +6,3 (1,4) | +4,7 (1,6) | +4,7 (1,6) |
| lair_alerted | +4,0 (2,5) | +4,7 (2,4) | +4,0 (2,4) | +9,7 (2,1) |
| lair_stealth | +2,0 (1,3) | +0,7 (1,5) | −0,3 (1,8) | −2,3 (1,9) |
| all (5) | +2,4 (0,6) | +2,3 (0,6) | +1,7 (0,7) | +2,4 (0,7) |
| chain | +9,0 (4,2) | +16,0 (3,9) | +6,0 (4,0) | +22,3 (3,9) |
| nopot | +14,0 (2,6) | +15,3 (2,5) | +9,3 (2,2) | +11,7 (2,4) |

## 4. Ataques enemigos por turno

Un turno es un actor en una ronda; ataque es un `action_result` de ataque con tirada. El error de las diferencias sale de un remuestreo emparejado por combate o cadena.

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| wolves_3 | 0,939 | 0,939 | 0,861 | 0,861 | 0,867 | 0,867 |
| weak_warriors_3 | 0,754 | 0,754 | 0,679 | 0,679 | 0,683 | 0,683 |
| forest_ambush | 0,949 | 0,949 | 0,770 | 0,773 | 0,773 | 0,773 |
| lair_alerted | 0,880 | 0,879 | 0,702 | 0,717 | 0,711 | 0,690 |
| lair_stealth | 0,766 | 0,767 | 0,716 | 0,737 | 0,731 | 0,749 |
| all (5) | 0,854 | 0,854 | 0,729 | 0,741 | 0,738 | 0,737 |
| chain | 0,916 | 0,917 | 0,745 | 0,751 | 0,753 | 0,732 |
| nopot | 0,933 | 0,934 | 0,723 | 0,735 | 0,731 | 0,723 |

| Grupo | E2+T − E2 | PE+T − PE | E3+T − E3 | I_PE | I_E3 |
|---|---|---|---|---|---|
| wolves_3 | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) |
| weak_warriors_3 | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) | 0,000 (0,000) |
| forest_ambush | 0,000 (0,000) | +0,003 (0,001) | 0,000 (0,000) | +0,003 (0,001) | 0,000 (0,000) |
| lair_alerted | −0,001 (0,001) | +0,014 (0,004) | −0,021 (0,003) | +0,016 (0,004) | −0,020 (0,004) |
| lair_stealth | +0,001 (0,001) | +0,022 (0,003) | +0,018 (0,003) | +0,020 (0,003) | +0,017 (0,003) |
| all (5) | 0,000 (0,000) | +0,012 (0,001) | −0,001 (0,002) | +0,013 (0,002) | −0,001 (0,002) |
| chain | +0,001 (0,001) | +0,007 (0,002) | −0,021 (0,002) | +0,006 (0,003) | −0,022 (0,002) |
| nopot | +0,001 (0,000) | +0,011 (0,002) | −0,008 (0,002) | +0,010 (0,002) | −0,009 (0,002) |

| Grupo | PE − E2 | PE+T − E2+T | E3 − E2 | E3+T − E2+T |
|---|---|---|---|---|
| wolves_3 | −0,078 (0,005) | −0,078 (0,005) | −0,072 (0,005) | −0,072 (0,005) |
| weak_warriors_3 | −0,075 (0,007) | −0,075 (0,007) | −0,070 (0,007) | −0,070 (0,007) |
| forest_ambush | −0,178 (0,003) | −0,176 (0,003) | −0,176 (0,003) | −0,176 (0,003) |
| lair_alerted | −0,178 (0,004) | −0,162 (0,003) | −0,169 (0,003) | −0,188 (0,003) |
| lair_stealth | −0,050 (0,003) | −0,030 (0,003) | −0,035 (0,004) | −0,018 (0,003) |
| all (5) | −0,126 (0,003) | −0,113 (0,003) | −0,117 (0,003) | −0,118 (0,003) |
| chain | −0,171 (0,002) | −0,166 (0,002) | −0,163 (0,002) | −0,185 (0,002) |
| nopot | −0,210 (0,002) | −0,200 (0,002) | −0,202 (0,002) | −0,212 (0,002) |

## 5. Reparto de turnos enemigos (%)

A: atacó. B: aturdido, huyendo o sin ofensiva. L: no había casilla de ataque alcanzable. P: la había y el planificador no le llevó. D: podía atacar tras moverse y eligió otra cosa.

| Grupo | Config. | A | B | L | P | D | Turnos |
|---|---|---|---|---|---|---|---|
| all | PE | 72,9 | 4,3 | 9,0 | 4,2 | 9,6 | 61526 |
| all | PE+T | 74,1 | 4,4 | 11,4 | 0,0 | 10,0 | 60736 |
| all | E3 | 73,8 | 4,1 | 8,6 | 3,4 | 10,1 | 67245 |
| all | E3+T | 73,7 | 4,2 | 11,8 | 0,0 | 10,3 | 66963 |
| chain | PE | 74,5 | 1,4 | 13,2 | 4,8 | 6,1 | 36643 |
| chain | PE+T | 75,1 | 1,7 | 17,2 | 0,0 | 6,0 | 35971 |
| chain | E3 | 75,3 | 1,4 | 12,8 | 4,1 | 6,4 | 38393 |
| chain | E3+T | 73,2 | 1,8 | 18,6 | 0,0 | 6,3 | 37222 |
| nopot | PE | 72,3 | 0,9 | 16,7 | 4,9 | 5,2 | 30173 |
| nopot | PE+T | 73,5 | 1,0 | 20,4 | 0,0 | 5,1 | 29520 |
| nopot | E3 | 73,1 | 0,9 | 15,9 | 4,3 | 5,8 | 31505 |
| nopot | E3+T | 72,3 | 1,1 | 21,1 | 0,0 | 5,5 | 31537 |

Los turnos P desaparecen, pero A sube poco (en `all`, PE: de 72,9 a 74,1 %) y L sube más (de 9,0 a 11,4 %). Son porcentajes de series cuyos combates divergen: no dicen en qué se convirtió cada turno P.

La regla cambió la elección en 1,1 % de los turnos enemigos de PE `all` (652 de 60 736). En la mayoría de los empates evaluados no cambia nada, porque el menor id ya era alcanzable o no lo era ninguno.

## 6. Daño, rondas y caídas

Parte del daño enemigo que recibe el protagonista (%):

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| all (5) | 48,3 | 48,2 | 39,6 | 43,4 | 43,0 | 49,3 |
| chain | 54,6 | 54,3 | 53,3 | 54,5 | 54,8 | 56,6 |
| nopot | 50,0 | 50,0 | 49,5 | 49,6 | 49,6 | 50,1 |

Daño al protagonista por combate o cadena:

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| wolves_3 | 8,0 | 8,0 | 3,8 | 3,8 | 3,6 | 3,6 |
| weak_warriors_3 | 7,1 | 7,1 | 2,7 | 2,7 | 3,1 | 3,1 |
| forest_ambush | 47,9 | 47,9 | 39,2 | 39,5 | 44,0 | 44,0 |
| lair_alerted | 49,8 | 48,8 | 31,6 | 37,8 | 31,6 | 46,5 |
| lair_stealth | 45,0 | 44,9 | 38,2 | 43,1 | 47,4 | 53,1 |
| all (5) | 31,5 | 31,3 | 23,1 | 25,4 | 25,9 | 30,0 |
| chain | 106,8 | 106,3 | 95,9 | 98,2 | 100,2 | 101,4 |
| nopot | 74,7 | 74,8 | 72,0 | 72,5 | 73,0 | 74,2 |

Daño a la compañera:

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| wolves_3 | 10,8 | 10,8 | 14,8 | 14,8 | 12,7 | 12,7 |
| weak_warriors_3 | 9,6 | 9,6 | 12,6 | 12,6 | 11,3 | 11,3 |
| forest_ambush | 48,1 | 48,1 | 40,1 | 39,5 | 39,6 | 39,6 |
| lair_alerted | 54,5 | 53,7 | 61,2 | 54,1 | 60,5 | 46,4 |
| lair_stealth | 45,6 | 46,1 | 47,0 | 44,4 | 47,9 | 44,4 |
| all (5) | 33,7 | 33,7 | 35,2 | 33,1 | 34,4 | 30,9 |
| chain | 88,9 | 89,4 | 84,0 | 81,9 | 82,7 | 77,6 |
| nopot | 74,6 | 74,6 | 73,3 | 73,7 | 74,2 | 73,9 |

Rondas:

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| wolves_3 | 6,6 | 6,6 | 6,6 | 6,6 | 7,1 | 7,1 |
| weak_warriors_3 | 7,6 | 7,6 | 7,6 | 7,6 | 8,1 | 8,1 |
| forest_ambush | 13,3 | 13,3 | 13,4 | 13,4 | 13,7 | 13,7 |
| lair_alerted | 14,4 | 14,3 | 15,7 | 14,7 | 16,0 | 15,5 |
| lair_stealth | 16,5 | 16,5 | 16,3 | 16,5 | 17,4 | 17,6 |
| all (5) | 11,7 | 11,7 | 11,9 | 11,8 | 12,5 | 12,4 |
| chain | 26,6 | 26,5 | 29,6 | 29,3 | 30,3 | 29,4 |
| nopot | 19,1 | 19,1 | 23,4 | 22,8 | 23,6 | 23,7 |

Combates en los que Mira termina caída (%, por combate; en cadenas cuenta cada combate jugado):

| Grupo | E2 | E2+T | PE | PE+T | E3 | E3+T |
|---|---|---|---|---|---|---|
| all | 7,2 | 7,3 | 8,0 | 4,5 | 7,5 | 3,2 |
| chain | 35,8 | 35,6 | 37,4 | 32,0 | 39,5 | 27,1 |
| nopot | 50,6 | 50,9 | 45,2 | 42,8 | 47,2 | 45,2 |

**Observado:** con alcance exigido y la regla puesta, Mira recibe menos daño y cae menos, y el protagonista recibe más daño. **Hipótesis, no demostrada:** los enemigos que antes perseguían a Mira sin llegar ahora van al protagonista, que aguanta mejor, y conservar a Mira ayuda en el segundo combate de la cadena.

## 7. Límites

- El protagonista lo lleva `SimPlayer`, no una persona.
- Una sola semilla base; los errores estándar son orientativos y hay muchas comparaciones.
- La regla solo se probó para `enemy`; `target_override` sigue sin llegar al planificador real.
