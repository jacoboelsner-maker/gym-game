extends CoopTransport
## Direct IP connection using Godot's built-in ENet. Used for local testing
## (several game windows on one PC) and LAN play. No Steam needed.

const DEFAULT_PORT := 24680

var _peer: ENetMultiplayerPeer
var _code := ""


func get_transport_name() -> String:
	return "enet"


func host(max_clients: int, options: Dictionary) -> Error:
	var port: int = options.get("port", DEFAULT_PORT)
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, max_clients)
	if err != OK:
		last_error = "Could not open port %d (already in use?)" % port
		return err
	_code = "127.0.0.1:%d" % port
	peer_ready.emit.call_deferred(_peer)
	return OK


func join(target: String, _options: Dictionary) -> Error:
	var address := target
	var port := DEFAULT_PORT
	if target.contains(":"):
		address = target.get_slice(":", 0)
		port = int(target.get_slice(":", 1))
	if address.is_empty():
		address = "127.0.0.1"
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		last_error = "Could not start connecting to %s:%d" % [address, port]
		return err
	_code = "%s:%d" % [address, port]
	peer_ready.emit.call_deferred(_peer)
	return OK


func get_join_code() -> String:
	return _code


func close() -> void:
	if _peer:
		_peer.close()
	_peer = null
