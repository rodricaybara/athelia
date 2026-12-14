# Prompt — Spike 28: habilidades de arma

Para abrir en un chat nuevo del proyecto, con acceso al código.

---

Vamos a implementar el **Spike 28 (habilidades de arma)**, primero de la creación de personaje bárbara. En el diseño y en el informe de Fase 0 aparece como **Spike 28**.

**Lee antes:** `00_indice.md`, `estado_actual.md`, `docs/creacion_personaje_diseno_barbaro.md`, `docs/profesiones_tablas_armas.md` y `docs/profesiones_fase0_informe.md` (§3 y §5). Si hay contradicción, manda el diseño, que es posterior al informe.

**Alcance:** solo este spike. No entran las técnicas nuevas (Spike 29), la creación por profesiones (Spike 30), unificar Esquivar/Esquiva ni cambios de armadura. Las características siguen afectando a la mejora como hoy.

## Antes de escribir código

1. Ejecuta los tests afectados y el banco `combat_sim_runner.gd`, y anota el resultado de partida.
2. Comprueba en el código lo que vayas a tocar.
3. Propón la **fórmula de daño única** con el código de derivados delante: daño del personaje + daño del arma. Punto de partida para el daño del arma (sin aprobar todavía): media del dado de RQA menos la media del puño, redondeando hacia arriba. `ranged_damage` no tiene hoy la constante 5 de `base_damage`. Enseña el daño antes y después de cada arma actual, y de un arco frente a una espada. **Espera mi aprobación.**

## Fases

Cada fase termina con sus pruebas en verde y validada por mí antes de la siguiente.

**28a. Progresión**
- Quitar la regla de los 3 fallos (`PITY_THRESHOLD`); sigue haciendo falta un acierto para optar a mejorar.
- Entrenar gratis solo en desarrollo. Libros, entrenador y narrativa siguen igual.
- *Acepta:* una habilidad con un acierto y cuatro fallos conserva la marca; una sin aciertos no la tiene; en una build exportada no aparece el entrenamiento libre.

**28b. Datos y tirada**
- Habilidades 1 mano, 2 manos y Proyectil: base 10, `mode` no `COMBAT`, materializadas, con textos (es/en) e icono. Pesos: DES, FUE y DES.
- El Ataque ligero tira la habilidad del arma equipada (sin arma, 1 mano). Si la entidad no la tiene, su propio valor (enemigos).
- Arma arrojadiza: tira `skill.general.throw`, que hace de fuente del porcentaje. No se consume (no hay munición).
- `player_new`: valores provisionales iguales a los de hoy. Mira: 1 mano igual a su Ataque ligero.
- *Acepta:* con espada tira 1 mano; con arco, Proyectil; un enemigo tira como antes; el banco da las mismas cifras.

**28c. Objetos y daño**
- `ItemDefinition`: habilidad del arma (`weapon_skill_id`), daño y dos manos, con lectura en su registry si la hay.
- Fórmula aprobada. Corregir la espada de hierro, que hoy no afecta al ataque básico.
- Dos manos quita el escudo (y equipar escudo quita el arma a dos manos). Validar todo antes de mover nada.
- Armas mínimas para probar: **gran hacha** (2 manos) y **jabalina** (arrojadiza).
- *Acepta:* cambiar de arma cambia porcentaje y daño; arco y arma a 2 manos nunca conviven con escudo; no se pierden objetos con el inventario lleno.

**28d. Dominio y técnicas existentes**
- Cada técnica exige su arma a 30; Lanzar piedra, Arrojar a 30. La no aprendida no tiene instancia ni valor.
- Solo utilizable con un arma de su habilidad (Lanzar piedra, con cualquiera). Loadout y HUD explican el motivo.
- Un acierto con técnica avisa también a la habilidad de arma; un fallo, no.
- *Acepta:* con el arma a 29 no se puede aprender y con 30 sí; en Output aparece el aviso de progresión del arma.

**28e. Ventana y ajustes**
- Las tres armas en «Armas y magia».
- Curtir y Forzar cerraduras al área Manipulación.
- Texto «Mejora el valor inicial de» y aviso en Esquivar de que no actúa en combate.
- No se migran partidas antiguas.

## Pruebas

Actualizar `test_skill_catalog_integrity` (pasa de 27 a 30 generales), `test_skill_grid_viewmodel`, `test_character_creation_viewmodel`, `save_system_test`, `ia0d_test` e `ia5a_test` según corresponda, y añadir pruebas sin interfaz para cada «Acepta». Una partida nueva guardada y cargada conserva arma y valores.

## Entrega

Informe en `docs/spike_28.md`, con lo cambiado, lo probado, lo no probado y las cifras del banco antes y después. Al cerrar, actualizar la documentación según las instrucciones del proyecto.
