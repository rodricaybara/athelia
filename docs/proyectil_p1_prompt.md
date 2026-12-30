# Prompt — P-1, Fase 0: origen del 10 % de acierto de Mira con el arco

Trabajas en Athelia (Godot 4.8, GDScript). Esta tarea es **solo de lectura**: no modifiques ningún fichero del repositorio, no ejecutes Godot (tampoco las pruebas existentes: se leen), no crees ni modifiques pruebas, no ejecutes series de combates ni hagas `commit` ni `push`.

## Qué hacer

1. Lee `docs/proyectil_p1_spec.md` completa. El alcance está en su §3 y los límites en su §4.
2. Comprueba el estado de partida: `git status`, el commit de `HEAD` y su relación con `origin/main`. Anótalos.
3. Responde a los bloques A–F de la spec **leyendo el código y los datos reales**. La documentación ha descrito el código de forma incorrecta más de una vez: no te fíes de ella ni de las hipótesis H1–H4 sin comprobarlas.
4. Para cada afirmación indica fichero y línea, y marca como **deducido** lo que no hayas comprobado leyendo.
5. Escribe `docs/proyectil_p1_fase0_informe.md` con la estructura del §5 de la spec.

## Precisiones

- Mira es la compañera `companion_mira`. Mira su definición, el JSON de aventura que la da de alta, el camino de `Party` y `SkillMaterializer`, y la carga de partida.
- No des por cierto que «Mira no tiene `skill.weapon.projectile`» ni que «todos los aliados las tienen»: ambas frases están en la documentación y pueden ser falsas. Di cuál es verdadera y en qué camino.
- Para el 10 %, intenta reproducir la cifra por lectura (valor de entrada, fórmula, mínimo o valor por defecto). Si no puedes, dilo y describe cómo observarla, sin ejecutarlo.
- En el bloque D, revisa con cuidado el simulador (`combat_sim_runner`): arma y valores que usa Mira. Si difieren de los de la partida real, dilo con las dos configuraciones lado a lado.
- Distingue siempre los cuatro estados de la habilidad (instancia ausente, sin valor propio, valor 0, valor bajo) y qué hace cada alta cuando la habilidad ya existe (crea, conserva, sobrescribe o solo comprueba).
- Separa la probabilidad base, los modificadores y la probabilidad final que recibe `SkillRoller`.
- No recomiendes una opción en el bloque F: descríbelas con su coste.
- Si encuentras otro defecto, anótalo en una lista aparte al final, sin investigarlo ni mezclarlo.
- Si una prueba existente contradice lo que lees, para e infórmalo.

## Qué entregar

El informe `docs/proyectil_p1_fase0_informe.md` y un resumen de cinco líneas en la respuesta, con la conclusión, el veredicto de H1–H4 y si las series de M-2D.4 representan a la Mira real. **Para aquí.**
