extends Node
## Global signal bus for the NPC module (autoload name: NpcEvents).
## Other modules (physics chaos, UI, sound, networking) talk to NPCs through here
## so nobody needs a direct reference to a specific NPC.

## Something chaotic happened (dumbbell dropped, player ragdolled, explosion of chalk).
## NPCs close to it get knocked over, NPCs further away react with a bark.
signal chaos_happened(position: Vector3, strength: float, source: Node)
## Something loud happened (grunting, plate slamming). NPCs nearby get annoyed.
signal noise_made(position: Vector3, loudness: float, source: Node)

## Outgoing: hook UI speech bubbles, subtitles or sound effects to these.
signal npc_barked(npc: Node, text: String, kind: String)
signal npc_knocked_down(npc: Node, by: Node)
signal npc_got_up(npc: Node)
signal npc_state_changed(npc: Node, old_state: String, new_state: String)


func report_chaos(position: Vector3, strength: float = 1.0, source: Node = null) -> void:
	chaos_happened.emit(position, strength, source)


func report_noise(position: Vector3, loudness: float = 1.0, source: Node = null) -> void:
	noise_made.emit(position, loudness, source)
