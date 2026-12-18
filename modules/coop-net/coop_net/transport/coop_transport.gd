class_name CoopTransport
extends RefCounted
## Base "interface" for how players find and connect to each other.
## CoopNet never talks to ENet or Steam directly, only to a CoopTransport.
## To add a backend: extend this class and override every method below.

## Emitted when the MultiplayerPeer is ready to hand to Godot's multiplayer API.
## (ENet: right away. Steam: after the lobby is created or joined.)
signal peer_ready(peer: MultiplayerPeer)
## Emitted when hosting/joining fails asynchronously.
signal failed(reason: String)

## Human-readable reason for the last error returned by host() or join().
var last_error := ""


func get_transport_name() -> String:
	return "base"


## Start hosting. max_clients = how many OTHER players may connect.
func host(_max_clients: int, _options: Dictionary) -> Error:
	last_error = "not implemented"
	return ERR_UNAVAILABLE


## Join a host. target is a join code: "ip:port" for ENet, a lobby id for Steam.
func join(_target: String, _options: Dictionary) -> Error:
	last_error = "not implemented"
	return ERR_UNAVAILABLE


## Code other players type (or receive via invite) to join this host.
func get_join_code() -> String:
	return ""


## Called every frame by CoopNet (Steam needs this to pump callbacks).
func poll() -> void:
	pass


func close() -> void:
	pass
