# Prompt para el agente — I-1, Fase 0

Trabajas en Athelia (Godot 4.8, GDScript). Lee primero `docs/integridad_i1_spec.md` (versión 2) y, como contexto, el hallazgo **B-01** de la auditoría de Codex (revisión `bcf77e9`) y `docs/estado_actual.md`.

## Qué autoriza este prompt

**Solo la Fase 0 de la spec (§3): una auditoría de lectura.** Puedes leer y buscar en el código, los datos y las pruebas, y ejecutar comandos de **solo lectura** (`git status`, `git log`, `grep`, listados).

**No está autorizado:** modificar o crear ficheros (código, datos, pruebas o documentación); crear commits o hacer `push`; ejecutar Godot, la batería de pruebas o series de combates; escribir la prueba de reproducción (solo se diseña).

## Qué hacer

Comprueba el código real: ni la spec ni la auditoría de Codex son fuente de verdad (esta última es una lectura estática y las referencias de línea pueden haber cambiado). Contesta los **nueve puntos de §3** en ese orden. Presta especial atención a:

- **Qué se valida y qué no** en cada paso de una acción `SINGLE_ENEMY`, y **qué ocurre con cada recurso por separado** (estamina, foco, consumibles, cooldowns) si el objetivo se rechaza: en qué punto se consume o activa cada uno.
- **Excepciones legítimas**: acciones que admitan aliados o al propio actor, y si `_is_valid_target()` se usa también para objetivos de apoyo. No propongas endurecerlo sin saber qué rompería.
- **Vías de entrada reales** (interfaz, API pública de `Combat`, IA, simulador, órdenes, atajos de depuración): para cada una, si el bando ya se filtra antes de llegar al núcleo.
- **Resolución de área, Barrido y Lanzar piedra**: distingue (a) validación del objetivo seleccionado, (b) construcción de una lista independiente de afectados y (c) nueva comprobación del bando de cada impacto; y si algún impacto puede incluir aliados o al propio actor.

## Qué entregar

Un resumen por punto en tu respuesta (**sin escribir ficheros**), con:
- lo que **no coincide** con la spec o con la auditoría de Codex;
- qué es **observado en el código** y qué es **deducido**;
- una **conclusión clara**: (a) defecto de ejecución alcanzable desde el juego, (b) validación incompleta pero inalcanzable desde interfaz e IA, o (c) excepción de diseño; con la corrección mínima que propondrías, **sin implementarla**, y si tocaría `core/`;
- lo que queda pendiente de comprobar en Windows o en partida y, si procede, una petición expresa a Fernando.

**Para aquí.** No empieces ninguna corrección.

## Reglas

- Distingue «comprobado por lectura» de «pendiente de ejecutar».
- No presentes como observación directa lo deducido.
- No amplíes la fase a otros hallazgos de la auditoría (C-01 a C-05, D-01 a D-03).
