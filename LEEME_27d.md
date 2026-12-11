# Spike 27d — cómo aplicar y validar (Windows / PowerShell)

Nada de esto se ha ejecutado en Godot: solo análisis sintáctico estático. Si algo falla, pega el primer error del Depurador.

## 1. Aplicar (carpeta del proyecto = `C:\Users\familia\Documents\athelia`)
Cierra Godot. Descomprime el zip sobre el proyecto (copia las rutas tal cual):
```powershell
Expand-Archive .\27d.zip -DestinationPath .\_27d_tmp -Force
Copy-Item .\_27d_tmp\27d\* . -Recurse -Force -Exclude docs   # ui, localization, test, core, tools
Copy-Item .\_27d_tmp\27d\docs\habilidades_27d_informe.md .\docs\ -Force
Copy-Item .\_27d_tmp\27d\docs\habilidades_27d_parches.md .\docs\ -Force
Remove-Item .\_27d_tmp -Recurse -Force
Remove-Item .\ui\skill_tree\skill_card.gd, .\ui\skill_tree\skill_card.gd.uid -ErrorAction SilentlyContinue
```
Orden de dependencias: `skill_detail_card.gd` es nuevo (declara `class_name`); el resto sustituye ficheros que ya existen. **Abre el editor una vez** y espera al reimportado antes de ejecutar nada.

## 2. Claves huérfanas de `translations.csv`
```powershell
.\tools\limpiar_claves_27d.ps1 -DryRun   # primero solo informa
.\tools\limpiar_claves_27d.ps1           # borra solo las que nadie cita
```

## 3. Pruebas
1. `test/test_skill_grid_viewmodel.tscn` y `test/test_skill_catalog_integrity.tscn` (esperado integridad 21 OK).
2. `.\test\run_ia_tests.ps1`.
3. Banco (toca core): `--scenario=all --n=50 --seed-base=1000`, comparar con 27b-2. Si se mueve, probablemente sea porque las mejoras de Mira tras combate ahora comparan con su propio valor (esperado).
4. Prueba de extensibilidad (no ejecutar la de integridad con sus datos): `.\tools\prueba_extensibilidad_27d.ps1 -Godot "<ruta a godot.exe>"`. Devuelve la lista de ficheros tocados y restaura el repo.

## 4. Manual
Abrir con `H` y desde el menú del jugador; Esc y X; ratón y teclado; entrenar al jugador y a Mira; destello; entrenar una a 0 %; guardar/cargar/reabrir; 1152×648 y 1680×1050 (**mira la altura de la tarjeta de detalle con «Otras habilidades» visible**); idioma en caliente; Depurador → Errores sin avisos nuevos. Auditoría rápida: `Select-String -Path ui\skill_tree\*.gd -Pattern 'Color\(' -CaseSensitive`.

## 5. Documentación
Aplica `docs/habilidades_27d_parches.md` (anclas únicas). Copia al repo `docs/`: `habilidades_ventana_spec.md` y los prompts `habilidades_27a_prompt.md` … `27d_prompt.md`.
