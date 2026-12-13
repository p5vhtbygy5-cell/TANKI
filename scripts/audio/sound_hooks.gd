extends Node
## Stage 1 stub. Stage 5 plugs real audio into `play` without moving the call sites.

signal played(event_name: String)


func play(event_name: String) -> void:
	played.emit(event_name)
