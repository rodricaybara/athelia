# Spike 27c — Prompt de arranque (ViewModel y rejilla de habilidades)

Pegar en un chat nuevo del proyecto.

```text
Spike 27c — ViewModel y rejilla de la ventana de habilidades (primera fase con UI).

Lee, por este orden: 00_indice.md, athelia_ui_architecture.md (contrato de pantalla y
fila SkillTree), README.md (Design System), docs/habilidades_ventana_spec.md (spec
vigente; manda sobre cualquier otro documento), docs/habilidades_27b_informe.md y
docs/habilidades_27b2_informe.md; de habilidades_27a_informe.md, §6 y §7.
Flujo: Fase 0 corta sobre lo que vas a tocar (comprueba el código real; la
documentación ha fallado antes) → maqueta de 3 layouts con datos simulados y ESPERA mi
elección → plan de implementación y ESPERA mi OK → implementación → validación →
informe docs/habilidades_27c_informe.md.

OBJETIVO
Ver las seis áreas generales a la vez, cada habilidad como icono con su porcentaje
debajo, y poder seleccionarla. El catálogo y los datos ya existen (27b); los valores de
Mira ya persisten (27b-2). Esta fase es sobre todo View y ViewModel; el core solo se
toca si la Fase 0 lo justifica y te lo comunico antes.

FASE 0 (informa de cada punto con fichero y línea)
1. SkillTreeScreen / SkillTreeViewModel actuales: estructura de nodos y razones de
   `changed`, y cómo conservar los contratos externos (open(entity_id), señal closed,
   Esc; los usan SceneOrchestrator.open_skill_tree y PlayerMenuScreen).
2. Qué habilidades ve hoy cada entidad (jugador y Mira) en la pantalla antigua, por
   subcategoría y con su estado (bloqueada, requires_unlock, etc.): ese conjunto de
   combate es el que irá al bloque «Armas y magia».
3. Cómo se leerá data/ui/skill_areas.json desde la UI sin duplicar el análisis que ya
   hace SkillMaterializer (si hace falta extraer un lector común, es un cambio de core
   pequeño: avísame antes).
4. Cómo hospedar la vista nueva sin perder funciones antes de la 27d (Entrenar,
   Comparar, filtros, detalle de combate): propuesta de partida = la rejilla pasa a ser
   la vista predeterminada de SkillTreeScreen y la lista antigua queda accesible con un
   conmutador provisional hasta la 27d. Si ves una opción mejor (p. ej. pantalla nueva
   con la antigua intacta), propónla.
5. Cómo refrescar en sitio con EventBus.skill_improved (el ViewModel actual ya lo
   escucha) sin repintar toda la pantalla.

ALCANCE
1. ViewModel con datos tipados para la rejilla: áreas en el orden del JSON, cada una con
   sus habilidades (id, name_key, valor = Characters.get_skill_value(), icono o null,
   bloqueada o no). El valor mostrado es el de la tirada (spec, principio 3); no lo
   recalcules. Todo con claves de localización (la View traduce). Una razón nueva de
   `changed` lleva su caso en la View en el mismo cambio.
2. Regla de qué se muestra (spec §5): todas las generales siempre; además toda
   habilidad que la entidad tenga y ningún bloque cite va a un último grupo, sin
   ocultarse (p. ej. tanning o lockpick una vez aprendidas). No se muestran habilidades
   de enemigos ni de compañero que no sean de dominio (decide con la Fase 0 punto 2).
3. Componente local SkillIconCell (icono + %), sin UISlot, sin acceso a autoloads, por
   setters. Estados: normal, hover, foco, seleccionada, atenuada (bloqueada) con tokens
   de UITokens, sin Color(...) ni tamaños sueltos. Icono provisional con siglas
   derivadas del nombre traducido; si el JSON trae `icon`, cárgalo y avisa con
   push_warning si la ruta no existe. Sin arte nuevo en esta fase.
4. Rejilla de seis bloques simultáneos, sin pestañas, con número variable de iconos por
   bloque (reparto y scroll de seguridad). Marco: Backdrop + Frame como el resto de
   pantallas (fracción 0,9, tope 1400×820). Mínimo 1152×648, referencia 1680×1050.
5. Sección «Armas y magia»: rellena ese bloque del JSON con las habilidades de combate
   de la Fase 0 punto 2 (materialize sigue en false). Las técnicas (coste, cooldown,
   efectos) no son dominio: aquí solo se ven como celda con %.
6. Selección y detalle MÍNIMO: al seleccionar, panel lateral con icono, nombre, % y
   descripción (de skills.csv). El detalle completo (probabilidades, «acelera la mejora
   de», Entrenar, motivo de «no entrenable») es la 27d. Se mantiene la cabecera actual
   con el selector de personaje y el cierre.
7. Tooltip con nombre completo y % al pasar el ratón; el foco de teclado muestra la
   misma información en el panel de detalle. Navegación con flechas entre iconos y
   entre bloques, foco inicial al abrir (grab_focus diferido) y foco visible.
8. Localización: claves nuevas SKILL_TREE_* en skill_tree.csv (ya registrado); los
   nombres de área ya existen en skills.csv. Cambio de idioma en caliente.
9. Prueba del ViewModel sin UI en test/ (agrupación por áreas, último grupo, regla de
   visibilidad, valores = Characters, jugador y Mira).

MAQUETA (antes de implementar)
Tres variantes que pueda ver (HTML autocontenido o capturas) con datos simulados: las
27 generales con valores variados más las habilidades de combate reales y casos límite
(un bloque con 12 iconos, 0 %, 100 %, nombres largos en inglés), a 1152×648 y
1680×1050: A) 3×2 con «Armas y magia» como franja inferior; B) 3×2 con selector
General / Armas y magia; C) una variante tuya. Recomienda una y justifica por cabida y
legibilidad del porcentaje.

DECISIONES QUE ME PEDIRÁS (numeradas, con recomendación)
- Layout elegido y fate del conmutador provisional.
- Nombres «Esquivar» (general) y «Esquiva» (técnica de combate): propón un cambio de
  texto en el CSV si procede (los ids no se tocan).
- Qué pasa con la tabla Comparar mientras exista la lista antigua (hoy muestra las 27
  habilidades NONE).

FUERA DE ALCANCE: detalle completo, botón Entrenar y la corrección de
_is_challenge_valid, destello por skill_improved, coste o límite de entrenar, arte
definitivo de iconos, cambios de reglas, `subcategory` de las 4 reutilizadas, datos de
player_new.tres/companion_mira.tres. No actualices athelia_ui_architecture.md hasta el
cierre de la 27d: deja la API y los contratos descritos en el informe.

VALIDACIÓN
- Abrir desde el menú del jugador y por el atajo; Esc cierra; la señal closed sigue
  funcionando; la vista antigua sigue operativa tras el conmutador.
- Los valores del jugador y de Mira coinciden con el volcado de
  test/tools/skill_values_dump.gd; un 0 % se ve igual que el resto y se puede
  seleccionar.
- Se ven las 27 generales y las de combate esperadas; una habilidad de aventura
  aprendida aparece en el último grupo.
- Cambio de idioma con la pantalla abierta; 1152×648 y 1680×1050 sin recortes;
  teclado completo (flechas, Enter/Espacio para seleccionar).
- Tras subir una habilidad (lista antigua → Entrenar), la rejilla muestra el nuevo valor
  sin perder la selección.
- Depurador → Errores y Output sin avisos nuevos; test_skill_catalog_integrity en verde
  (amplía si añades campos al JSON); banco de combate sin cambios (no debería moverse).

FORMATO: GDScript funcional; parches «buscar → sustituir» con ancla única (Windows/
PowerShell); ficheros nuevos (sobre todo los que declaran class_name) antes que los
parches que los usan; sin class_name en una View que no lo tenía. Si algo obliga a
cambiar un contrato no aprobado en la spec, avísame ANTES de implementar. Decisiones mías
pendientes, numeradas en el informe. Responde en español.
```
