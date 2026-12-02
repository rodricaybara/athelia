# Prompt de arranque — IA-5b (Fase 0)

Empezamos **IA-5b: equilibrio del escenario** de Athelia. IA-5a está cerrada (informe `docs/ia_combate_ia5a_informe.md`, `AI_VERSION` 0.5.1, `ia5a_test` 61 OK). La spec es `docs/ia_combate_ia5b_spec.md`; la general, `docs/ia_combate_ia5_spec.md`.

**Qué sabemos.** Con el equipo actual (armadura 12 para el protagonista y para Mira) los enemigos no amenazan: 100 % de victorias y 83–87 % de PV finales. Con armadura 0 / 1 / 2 / 3 / 4 las victorias del bosque son 32 / 51 / 78 / 96 / 100 %. Los reductores de daño de los enemigos se añadieron hace tiempo porque el jugador no sobrevivía; el equipo actual y sus valores no son definitivos ni de inicio.

**Hoy hacemos solo la Fase 0** (sin implementar): comprobar con búsquedas el código real (la documentación ha descrito el código mal más de una vez), localizar los reductores de daño de los enemigos, verificar la fórmula de armadura y las fuentes de `armor_rating` (también de Mira y de los enemigos), el equipo de inicio (`telmori.json`) y cómo funcionan la regeneración, la huida del jugador y `estimate_threat`. Después, una maqueta de 2-3 candidatas de equipamiento con números del banco (variantes ya medidas) y las decisiones de la spec (sección 3) para que las cierre yo.

**Reglas de siempre:** responder en español; parches «buscar → sustituir» con ancla de una sola línea; ficheros nuevos antes que los parches que los usan; PowerShell con `Join-Path (Get-Location)`; sin `Color(`; telemetría solo observa; indicar cómo validar y pedir `Select-String` del identificador nuevo.

**Te adjunto:** `data/adventures/telmori.json`, los `.tres` de armadura de `data/items/weapons/`, `data/formulas/derived_attributes.json`, los `.tres` de enemigos, Mira y jugador, `data/skills/enemy/*.tres`, `combat_system.gd`, `ai_scales.json`, `adventure_starter.gd` y los resultados de las búsquedas de la sección 9 de la spec.
