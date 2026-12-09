# Spike 27a — Prompt de arranque (Fase 0, solo lectura)

Pegar en un chat nuevo del proyecto.

```text
Spike 27a — Fase 0 de la ventana de habilidades (SOLO LECTURA, no modifiques nada).

Lee docs/habilidades_ventana_spec.md (spec vigente) y 00_indice.md. Comprueba en el código
real, con búsquedas, y no te fíes de la documentación:

1. Qué función da el valor definitivo de una habilidad (el que usa la tirada, narrativa y
   de combate): si incluye el bono de attribute_weights y cómo se calcula. Qué lee hoy
   SkillTreeScreen para mostrar el porcentaje.
2. Campos reales de SkillDefinition y SkillInstance (base_success_rate, category,
   subcategory, icono, has_progression, etc.) y su from_dict() y registry.
3. Si la tirada tiene suelo con valor 0 y si una habilidad al 0 % puede mejorar por uso.
4. Cómo se inicializan, guardan y cargan skill_values (jugador y Mira) y qué pasa con
   partidas guardadas anteriores si se añaden habilidades.
5. Inventario real de habilidades (.tres en data/skills y subcarpetas): id, categoría,
   subcategoría, valor inicial en player_new.tres, y cuáles se usan en tiradas narrativas
   (skill_id) de «Los Telmori». Señala solapes con el catálogo de 27 (Esquivar,
   Esconderse/Deslizarse, Buscar, Rastrear, lockpick, tanning).
6. Funciones de SkillTreeScreen y su ViewModel que la spec no menciona y habría que
   conservar o decidir (Entrenar, Comparar, selector de personaje, requisitos, costes).
7. Eventos disponibles para refrescar (skill_improved: qué datos lleva).
8. Receta real para añadir hoy una habilidad (ficheros y claves que hay que tocar), qué
   falla en silencio si falta algo (registry, CSV, categoría, subcategoría, kit del
   personaje) y si el escaneo de data/skills/ y la carga de valores permiten añadir una
   sin tocar código. Propón la mínima prueba de integridad de datos.
9. Dónde engancharía la materialización de habilidades generales (D1 de la spec): en la
   creación (_create_player_entity / AdventureStarter), al cargar (SaveSystem) y en el
   registro de Skills, y cómo mantener sincronizados skill_values y register_entity_skills()
   sin sobrescribir valores. Cómo afecta a companions (Mira).

Entrega docs/habilidades_27a_informe.md: hallazgos con fichero y línea, discrepancias con
la documentación y con la spec, riesgos y lista numerada de decisiones que debe tomar
Fernando antes de la 27b. Responde en español.
```
