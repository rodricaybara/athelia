# P-1 — Spec: origen del 10 % de acierto de Mira con el arco (Fase 0)

**Versión:** 2 (Fase 0 aprobada por ChatGPT con tres precisiones, ya incorporadas; pendiente de lanzar)
**Fecha:** 2026-12-30
**Base:** `docs/movimiento_m2d4_informe.md` §6 y §7, `estado_actual.md` (pendientes de movimiento), `athelia_referencia_sistemas.md` (Spike 28)
**Autorización:** solo lectura. Ninguna modificación de código ni de datos, ninguna serie de combates. La fase termina con un informe y una parada.

## 1. Objetivo

Averiguar de dónde sale la probabilidad del ~10 % con la que Mira acierta con el arco, y clasificar la causa: dato, alta de la habilidad, cálculo o comportamiento previsto.

**No se decide aquí** si Mira debe usar arco, a qué nivel, ni si se le da la habilidad. Eso es una decisión de diseño de Fernando, que se toma con el informe delante.

## 2. Qué se sabe y qué no

| Origen | Afirmación | Estado |
|---|---|---|
| Partida real (M-2D.4, combate 2) | Mira con arco: 1 acierto en 10 disparos, con una probabilidad del 10 % en Output | **Observado** (Fernando, Windows) |
| `estado_actual.md` | «Mira no tiene `skill.weapon.projectile`: con arco tira al 10 %; origen sin investigar» | **Documentado**, sin comprobar en código |
| Referencia, Spike 28 | Con las tres habilidades de arma hay 32 generales y «todos los aliados las tienen» (materialización) | **Documentado**. Puede contradecir al punto anterior |
| Referencia, Spike 28 | «Sin valor en la habilidad del arma (enemigos) se usa el propio» (`Combat.get_roll_skill_id()`) | **Documentado**. Posible origen del 10 % |

Hipótesis a comprobar (ninguna está confirmada, no se presentan como hechos):

- **H1.** Mira no tiene valor en `skill.weapon.projectile` y el cálculo recurre al valor de la propia técnica, que sería 10.
- **H2.** Mira sí tiene la habilidad, pero con un valor bajo (valor inicial de materialización o dato de su definición).
- **H3.** La materialización no llega a Mira por el camino por el que entra en el grupo (aventura, `Party.join_party`, carga de partida).
- **H4.** La tirada usa otra habilidad distinta de la esperada para el disparo de Mira.

## 3. Fase 0 — qué hay que averiguar

Solo lectura del código, los datos y las pruebas. «Leído» es lo comprobado en el código; lo que se deduzca se marca como **deducido**. Para cada punto, citar fichero y línea.

### A. Qué tira Mira cuando dispara

- Qué skill id de combate elige Mira con el arco equipado (ataque ligero u otra técnica de proyectil) y qué arma es la que lleva (`data/adventures/`, su definición, `data/items/weapons/`).
- Recorrido de la probabilidad: `Combat.get_roll_skill_id()`, `SkillDefinition.get_roll_value()`, `roll_value_modifier`, `unarmed_weapon_skill_id` y `SkillRoller`. En cada paso, qué valor entra y cuál sale.
- Si existe un mínimo, un máximo o un valor por defecto que pueda producir un 10 % sin que haya ningún valor propio.
- **Probabilidad base y final por separado:** identificar el valor de habilidad usado como base, los modificadores aplicados (`roll_value_modifier`, `precision_up`, otros del ataque), y la probabilidad final que recibe `SkillRoller`, incluido cualquier límite aplicado después. No atribuir el 10 % a la habilidad si puede proceder de una combinación de valores o de un límite posterior.

### B. Qué valores tiene Mira

- `starting_skill_values` y kit `skills` de su definición.
- Valor de `skill.weapon.projectile`, `one_handed` y `two_handed` en cada camino de alta: partida nueva, carga de partida (`restore_skill_values`) y entrada en el grupo (`PartyManager._register_in_systems`, `SkillMaterializer.materialize`, `SkillSystem.ensure_skill_instance`).
- Orden real de las llamadas en la aventura (`AdventureStarter.apply`, `Party.join_party`, materialización) y si alguna deja a Mira sin la habilidad o con el valor mínimo.
- **Cuatro estados distintos de la habilidad**, que no son equivalentes para `SkillDefinition.get_roll_value()` ni para el recurso a la habilidad propia de `Combat.get_roll_skill_id()`: (1) la instancia no existe; (2) existe pero sin valor propio; (3) existe con valor 0; (4) existe con un valor bajo (por ejemplo 10). Mostrar qué representa cada uno en el código y cuál encuentra realmente Mira.
- **Qué hace cada alta cuando la habilidad ya existe** (`Party.join_party`, `SkillMaterializer.materialize`, `ensure_skill_instance`, `restore_skill_values`): crea la instancia si falta, conserva el valor existente, lo sobrescribe, o solo comprueba que esté registrada. Importa sobre todo si Mira se une al grupo después de haber sido materializada durante la aventura, o si un camino pisa el valor del otro.
- Contradicción de la documentación: ¿«todos los aliados las tienen» es cierto para Mira? Si no, en qué camino falla.

### C. Origen exacto del 10 %

- Con las respuestas de A y B, explicar la cifra: qué valor, de qué dato o de qué fórmula sale. Si no se puede reproducir por lectura, decirlo y proponer (sin ejecutar) la forma mínima de observarla.

### D. Alcance del hallazgo

- Qué otros combatientes pasan por el mismo camino: Piku u otros compañeros, el protagonista con arco, enemigos con arco o con armas de proyectil. Cuáles tiran con la habilidad del arma y cuáles con el valor propio.
- **Simulador:** qué arma lleva Mira en `combat_sim_runner` y con qué valores. ¿Las series de M-2D.4 representan a la Mira de la partida real, con su arco y su valor? Es la pregunta con más consecuencias para las líneas base.
- Si la IA estima la probabilidad con la misma fuente que la tirada real, o con otra distinta.

### E. Datos de apoyo

- Qué dice cada prueba existente (`test_spike28_armas`, `test_spike29`, `ia*`) sobre compañeros y armas de proyectil: qué cubren y qué no.
- Si hay alguna prueba que fije el valor de Mira con arco; si la hay, citarla.

### F. Opciones, sin elegir

Una tabla corta de las vías posibles para que Fernando decida, cada una con su coste y qué toca (datos o `core/`) y sin recomendación:

- dar valor a Mira en la habilidad de proyectil;
- cambiar el arma que lleva;
- corregir el alta, si resulta ser un defecto;
- dejar el comportamiento como está.

Para cada una, qué mediría la validación posterior.

## 4. Fuera de alcance

- Cambios de código o datos, y cualquier serie de combates.
- Decidir el nivel o el papel de Mira con el arco.
- C-04, D-03 y el resto de pendientes de integridad.
- Ejecutar Godot, ni siquiera las pruebas existentes (se leen, no se lanzan). Si hace falta un script de diagnóstico, se describe en el informe y no se ejecuta sin autorización.
- Crear o modificar pruebas, y cambiar el equipo o la habilidad de Mira, aunque se encuentre un defecto evidente.
- Modificar series, scripts del simulador o líneas base. Si el simulador no representa a la Mira real, las series de M-2D.4 siguen siendo válidas para lo que simulan; solo se limita lo que se puede concluir de ellas sobre Mira con arco en partida.

## 5. Informe

`docs/proyectil_p1_fase0_informe.md`, con:

1. Commit auditado y estado del árbol (`git status`, `HEAD` frente a `origin/main`).
2. Respuesta a cada bloque A–F, con fichero y línea.
3. **Conclusión**, una sola, con la evidencia que la sostiene: (a) dato ausente o bajo en la definición de Mira; (b) fallo del alta o de la materialización; (c) comportamiento previsto del cálculo (valor propio como recurso); (d) otra causa. Si hay más de una, ordenarlas.
4. Veredicto sobre H1–H4: confirmada, descartada o sin poder decidir.
5. Diferencias con los documentos (por ejemplo, «todos los aliados las tienen»).
6. Consecuencias para las series de M-2D.4, solo si el punto D las muestra.
7. La tabla del bloque F.

**Parada.** Al terminar el informe, el agente se detiene. No se abre ninguna fase de corrección sin una decisión de Fernando.
