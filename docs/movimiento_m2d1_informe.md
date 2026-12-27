# Athelia — M-2D.1: oportunidades ofensivas de los enemigos (informe)

Fecha: 2026-12-27. Spec: `docs/movimiento_m2d1_spec.md`. Solo medición: no se modificó `core/`, `ui/`, `data/` ni la IA, y no se activó ningún interruptor en producción.

## 1. Conclusión

- **El umbral de §10 de la spec se alcanza.** P/(A+P+D) es 5,9 % en `nopot` de PE y 5,2 % en `nopot` de E3. En `all` queda por debajo (4,8 % y 3,9 %). Corresponde investigar alternativas; no implica cambiar la IA.
- **Todos los turnos P son empates de distancia** (10 997 de 10 997, sumando las seis series). La compañera y el protagonista están a la misma distancia, el planificador elige a la compañera por el orden de los ids, no llega a ella con su presupuesto y sí podía llegar al protagonista.
- **La mayor parte de los turnos que el alcance deja sin ataque no son del planificador.** Entre L y P, P es del 21 % al 32 %; el resto (L) no tenía ninguna casilla legal alcanzable ese turno contra ningún oponente.
- **No se sabe cuánto de la subida de victorias se debe a P.** La medición es turno a turno; no dice cómo habría seguido el combate.

PE: alcance exigido al protagonista y a los enemigos. E3: además a la compañera.

## 2. Series y validez

- PE y E3, escenarios `all`, `chain` y `nopot`, N=300, semilla base 1000, política `advance`, `--ai-movement=enemy,companion`, muestreo y traza activados.
- **Ejecutadas en Linux** (Godot 4.8 estable oficial), no en Windows. Commit temporal local `f6fa3f4` sobre `50fb4c1`, con los ficheros de la traza iguales a los de tu `d32a245`. Las cabeceras de los logs llevan ese commit temporal.
- Las seis terminaron con código 0 y sin errores de script.
- **Coincidencia con las series de Windows:** los 4200 registros de `runs.jsonl` son iguales a los de `m2d0_player_enemy_*` y `m2c1b_E3_advance_*` en todos los campos salvo `log_files`. No se compararon los eventos de los logs de Windows.
- **Identidad traza apagada/encendida** (10 semillas por escenario): eventos y `runs.jsonl` iguales salvo `run_label`, `combat_id`, `elapsed_ms` y `log_files`, que también cambian entre dos ejecuciones sin traza.
- **Invariantes:** las categorías suman los turnos abiertos; 0 X; 0 eventos sin asociar; `P_ruta` = `P_casilla` = 0; ningún A ni F sin G; la réplica del planificador coincide con el movimiento observado siempre que se compara; ningún D sin explicación.

## 3. Reparto de los turnos enemigos

A: atacó. B: aturdido o huyendo. L: no había casilla de ataque alcanzable. P: la había y el planificador no le llevó. D: podía atacar al terminar de moverse y eligió otra cosa.

| Serie | Turnos | A | B | L | P | D | X |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PE all | 61526 | 44843 (72,9 %) | 2668 (4,3 %) | 5533 (9,0 %) | 2555 (4,2 %) | 5927 (9,6 %) | 0 |
| PE chain | 36643 | 27284 (74,5 %) | 529 (1,4 %) | 4855 (13,2 %) | 1741 (4,8 %) | 2234 (6,1 %) | 0 |
| PE nopot | 30173 | 21824 (72,3 %) | 277 (0,9 %) | 5026 (16,7 %) | 1470 (4,9 %) | 1576 (5,2 %) | 0 |
| E3 all | 67245 | 49605 (73,8 %) | 2743 (4,1 %) | 5815 (8,6 %) | 2291 (3,4 %) | 6791 (10,1 %) | 0 |
| E3 chain | 38393 | 28917 (75,3 %) | 540 (1,4 %) | 4897 (12,8 %) | 1585 (4,1 %) | 2454 (6,4 %) | 0 |
| E3 nopot | 31505 | 23031 (73,1 %) | 272 (0,9 %) | 5015 (15,9 %) | 1355 (4,3 %) | 1832 (5,8 %) | 0 |

## 4. Indicadores (§6 de la spec)

| Serie | P/(A+P+D) | D/(A+D) | Sin ataque: B | L | P | D | P/(L+P) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PE all | **4,8 %** | 11,7 % | 16,0 % | 33,2 % | 15,3 % | 35,5 % | 31,6 % |
| PE chain | **5,6 %** | 7,6 % | 5,7 % | 51,9 % | 18,6 % | 23,9 % | 26,4 % |
| PE nopot | **5,9 %** | 6,7 % | 3,3 % | 60,2 % | 17,6 % | 18,9 % | 22,6 % |
| E3 all | **3,9 %** | 12,0 % | 15,5 % | 33,0 % | 13,0 % | 38,5 % | 28,3 % |
| E3 chain | **4,8 %** | 7,8 % | 5,7 % | 51,7 % | 16,7 % | 25,9 % | 24,5 % |
| E3 nopot | **5,2 %** | 7,4 % | 3,2 % | 59,2 % | 16,0 % | 21,6 % | 21,3 % |

## 5. Por escenario (grupo `all`)

| Serie | Escenario | Turnos | A | B | L | P | D | P/(A+P+D) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PE | forest_ambush | 13969 | 77,0 % | 1,0 % | 17,9 % | 0,4 % | 3,7 % | 0,5 % |
| PE | lair_alerted | 21285 | 70,2 % | 2,9 % | 10,2 % | 9,0 % | 7,6 % | 10,4 % |
| PE | lair_stealth | 18639 | 71,6 % | 9,9 % | 1,4 % | 3,1 % | 14,1 % | 3,5 % |
| PE | weak_warriors_3 | 4249 | 67,9 % | 1,9 % | 7,1 % | 0,0 % | 23,2 % | 0,0 % |
| PE | wolves_3 | 3384 | 86,1 % | 0,0 % | 8,9 % | 0,0 % | 5,1 % | 0,0 % |
| E3 | forest_ambush | 14561 | 77,3 % | 1,2 % | 17,1 % | 0,0 % | 4,4 % | 0,0 % |
| E3 | lair_alerted | 22898 | 71,1 % | 2,5 % | 10,4 % | 7,7 % | 8,2 % | 8,9 % |
| E3 | lair_stealth | 21308 | 73,1 % | 9,0 % | 1,6 % | 2,5 % | 13,9 % | 2,7 % |
| E3 | weak_warriors_3 | 4630 | 68,3 % | 1,6 % | 6,5 % | 0,0 % | 23,6 % | 0,0 % |
| E3 | wolves_3 | 3848 | 86,7 % | 0,0 % | 7,8 % | 0,0 % | 5,5 % | 0,0 % |

P se concentra en `lair_alerted` (8,9 % y 10,4 %) y, menos, en `lair_stealth`. `chain` y `nopot` incluyen `lair_alerted`.

## 6. Detalle

| Serie | B: aturdido | B: huida | L: L3 | de ellos, sin moverse (`no_path`) | de ellos, en ronda 1 | D: defender | D: recuperar | D: se movió | P: se movió |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PE all | 1199 | 1469 | 5533 | 1861 | 2698 | 4993 | 934 | 403 | 737 |
| PE chain | 0 | 529 | 4855 | 2020 | 2094 | 1552 | 682 | 111 | 627 |
| PE nopot | 0 | 277 | 5026 | 2152 | 2098 | 993 | 583 | 112 | 597 |
| E3 all | 1200 | 1543 | 5815 | 1906 | 2700 | 5606 | 1185 | 343 | 606 |
| E3 chain | 0 | 540 | 4897 | 1949 | 2080 | 1659 | 795 | 114 | 599 |
| E3 nopot | 0 | 272 | 5015 | 2054 | 2083 | 1133 | 699 | 103 | 577 |

### P: objetivo único con empate

- En los 10 997 turnos P: distancia Chebyshev igual a los dos oponentes, objetivo del planificador `companion_mira`, atacable solo `player`.
- En todos, la compañera tenía una ruta hasta una casilla de ataque, pero más larga que el presupuesto del turno.
- Comprobado con un recorrido escrito aparte en Python: ve al protagonista alcanzable y a la compañera no, en cada turno P.
- Se deduce de la lectura del planificador que el desempate es «menor id»; los datos son coherentes con ello.

### L: sin oportunidad en ese turno

- Todos son L3: con presupuesto ilimitado habría ruta. No hay L1 (oponentes rodeados) ni L2 (sin ruta).
- En parte (ver `no_path`) el enemigo ni se mueve, porque ninguna casilla alcanzable acorta la distancia Chebyshev. Un rodeo de varios turnos podría ayudar; esta traza no lo mide.

### D: no atacó pudiendo

- Siempre defender o recuperar, con un candidato de ataque disponible y sin rechazos.
- No es por sí mismo un fallo del evaluador. No hay traza sin alcance exigido (E2), así que no se puede decir si el alcance cambia D.

## 7. Qué se puede investigar (no implementado ni autorizado)

El cambio más pequeño que cubre lo observado: **ante un empate de distancia, preferir el oponente para el que haya casilla de ataque alcanzable**, y dejar el id como último desempate.

- Por construcción, en cada estado P registrado existía esa casilla contra el protagonista.
- Desplazaría ataques de la compañera al protagonista, así que puede cambiar las victorias en cualquier sentido.
- Una regla más amplia (cualquier oponente alcanzable, aunque no empate) no tiene ningún caso adicional en estos datos.
- Habría que medirlo con un interruptor solo para series, como los anteriores.

## 8. Límites

- «Oportunidad» es legalidad en ese turno, no conveniencia táctica.
- Todos los alcances efectivos son 1; no dice nada sobre armas a distancia.
- Vale para estos escenarios y la política `advance`, con un solo compañero y sus ids actuales. Sin partida real.
- Sin prueba estadística ni errores estándar.
- Los porcentajes son de turnos; series distintas tienen distinto número de turnos.

## 9. Desviaciones respecto a la spec

- `--turn-trace=on` se rechaza sin alcance y movimiento de enemigos.
- Motivo X añadido: `sin_casilla` (no apareció).
- La réplica del planificador solo se compara sin aturdimiento ni moral rota.
- El control de identidad se hizo con pocas semillas; la comparación con las series de referencia a N=300 se hizo con la traza activada y solo sobre `runs.jsonl`.
- El análisis de empates de §6 no estaba en la spec.

## 10. Reproducción

`m2d1_agregar.py <carpeta combat_sim>` da los recuentos y `m2d1_detalle_p.py <carpeta combat_sim>` el detalle de P. Los dos leen `turns.jsonl` de las carpetas `m2d1_{PE,E3}_advance_{all,chain,nopot}`.
