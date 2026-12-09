class_name OnlineLobbyClient
extends Node
## Typed HTTPRequest REST client for querying `server/lobby_directory.py`
## (`GET /api/rooms` and `GET /api/rooms/<room_code>`) and connecting via NetworkManager.

signal rooms_fetched(rooms: Array[Dictionary])
signal room_resolved(room: Dictionary)
signal request_failed(message: String)

enum PendingOp { NONE, FETCH_ROOMS, RESOLVE_CODE }

@export var request_timeout_sec: float = 4.0

var _http: HTTPRequest = null
var _pending_op: PendingOp = PendingOp.NONE
var _pending_code: String = ""


## Initializes the child HTTPRequest node with timeout and completion callback.
func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "DirectoryHTTP"
	_http.timeout = request_timeout_sec
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)


## Queries `GET <directory_url>/api/rooms` to list all live dedicated servers.
func fetch_rooms(directory_url: String) -> bool:
	if _http == null:
		return false
	_cancel_if_busy()
	var base: String = directory_url.strip_edges().trim_suffix("/")
	if base.is_empty():
		request_failed.emit("Directory URL is empty.")
		return false
	_pending_op = PendingOp.FETCH_ROOMS
	var err: Error = _http.request("%s/api/rooms" % base)
	if err != OK:
		_pending_op = PendingOp.NONE
		request_failed.emit("Failed to send directory request (err %d)." % err)
		return false
	return true


## Resolves a room code via `GET <directory_url>/api/rooms/<room_code>`.
func resolve_room_code(directory_url: String, room_code: String) -> bool:
	if _http == null:
		return false
	_cancel_if_busy()
	var base: String = directory_url.strip_edges().trim_suffix("/")
	var code: String = room_code.strip_edges().to_upper()
	if base.is_empty() or code.is_empty():
		request_failed.emit("Enter both a Directory URL and a Room Code (e.g. ARX-01).")
		return false
	_pending_op = PendingOp.RESOLVE_CODE
	_pending_code = code
	var err: Error = _http.request("%s/api/rooms/%s" % [base, code])
	if err != OK:
		_pending_op = PendingOp.NONE
		request_failed.emit("Failed to resolve room code '%s' (err %d)." % [code, err])
		return false
	return true


## Connects to a resolved online dedicated room dictionary through `NetworkManager.join_online`.
func connect_to_room(room: Dictionary, callsign: String) -> Error:
	var host: String = str(room.get("host", "127.0.0.1"))
	var port: int = int(room.get("port", NetworkManager.DEFAULT_PORT))
	var code: String = str(room.get("room_code", ""))
	NetworkManager.stop_browsing()
	return NetworkManager.join_online(host, port, callsign, code)


func _cancel_if_busy() -> void:
	if _http != null and _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_http.cancel_request()
	_pending_op = PendingOp.NONE


func _on_request_completed(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	var op: PendingOp = _pending_op
	_pending_op = PendingOp.NONE
	if result != HTTPRequest.RESULT_SUCCESS:
		request_failed.emit("Directory unreachable or timed out (check lobby_directory.py).")
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if response_code == 404:
		var err_msg: String = "Room code '%s' not found." % _pending_code
		if parsed is Dictionary and (parsed as Dictionary).has("error"):
			err_msg = str((parsed as Dictionary)["error"])
		request_failed.emit(err_msg)
		return
	if response_code < 200 or response_code >= 300 or not (parsed is Dictionary):
		request_failed.emit("Directory returned HTTP %d." % response_code)
		return

	var data: Dictionary = parsed as Dictionary
	if op == PendingOp.FETCH_ROOMS:
		var out: Array[Dictionary] = []
		var raw_list: Variant = data.get("rooms", [])
		if raw_list is Array:
			for entry: Variant in (raw_list as Array):
				if entry is Dictionary:
					out.append((entry as Dictionary).duplicate())
		rooms_fetched.emit(out)
	elif op == PendingOp.RESOLVE_CODE:
		room_resolved.emit(data)
