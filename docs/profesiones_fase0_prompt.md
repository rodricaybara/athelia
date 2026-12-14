# Prompt — Fase 0: auditoría para armas, técnicas y profesiones

Vamos a hacer la **Fase 0** del diseño de `docs/creacion_personaje_diseno_barbaro.md`. Es solo una auditoría: **no modifiques código ni datos**. El único fichero que puedes crear es el informe.

## Antes de empezar

1. Lee `00_indice.md`, `estado_actual.md`, el documento de diseño y lo que toque de `athelia_referencia_sistemas.md`, `athelia_ui_architecture.md` y `athelia_lecciones_tecnicas.md`.
2. Comprueba que tienes acceso al código. Si no lo tienes, dímelo y para: el informe no puede salir solo de la documentación.

## Qué comprobar en el código real

1. **Porcentajes y progresión:** cómo se inicializan las habilidades, qué hace `base_success_rate`, si las nuevas bases (10) encajan, valores mínimos y cómo mejora una habilidad por uso.
2. **Combate:** qué porcentaje tira cada ataque y técnica; si una habilidad general (Arrojar) puede usarse para atacar; cómo mejorar el arma con un acierto de su técnica; cómo bloquear técnicas por dominio (30).
3. **Efectos de técnicas:** cuáles existen ya y qué mecánica nueva piden Finta, Estocada precisa, Tiro certero, Tiro rápido y Tiro incapacitante. Qué pasa con «Ataque a distancia».
4. **Armas y Loadout:** cómo se clasifican hoy los objetos y cómo vincular cada arma con 1 mano, 2 manos, Proyectil o Arrojar.
5. **Ventana de habilidades:** qué cambia para mostrar las habilidades de arma y las técnicas.
6. **Equipo inicial y economía:** cómo lo entrega hoy la aventura, moneda y escala de armadura.
7. **Creación de personaje:** pantallas, ViewModel y datos actuales, y qué se reutiliza. Verifica el texto «Acelera la mejora de» frente al efecto real de las características.
8. **Compatibilidad:** partidas guardadas, compañeros, enemigos (quedan como están) y tests existentes.

## Entregable

`docs/profesiones_fase0_informe.md` con:

- Tabla: **se reutiliza / se adapta / es nuevo**, con ficheros y funciones reales.
- Contradicciones entre el diseño, la documentación y el código.
- Plan de spikes, empezando por las habilidades de arma, luego las técnicas nuevas y después la creación por profesiones.
- Decisiones que necesitas de mí, numeradas y con recomendación.
