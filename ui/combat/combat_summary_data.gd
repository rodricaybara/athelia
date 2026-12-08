class_name CombatSummaryData
extends RefCounted

## CombatSummaryData — Resumen de fin de combate (Spike 25d)
##
## Producido por CombatArenaViewModel y pintado por CombatSummaryView. Solo datos ya
## resueltos: se copian al cerrar el combate, cuando las entidades aún existen.

## "victory" / "defeat" / "escaped"
var outcome: String = ""
var rounds: int = 0
## [{name: String, detail: String, warning: bool}]
var party: Array[Dictionary] = []
var defeated: Array[String] = []
var fled: Array[String] = []
var standing: Array[String] = []
## [{name: String, skill_name: String, old_value: int, new_value: int}]
var improvements: Array[Dictionary] = []
## Pausa antes de mostrarlo, ya escalada, para que se vea el último golpe.
var reveal_delay: float = 0.0
