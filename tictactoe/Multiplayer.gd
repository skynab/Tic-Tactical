extends Node

# Multiplayer (WebSocket relay) singleton.
#
# Connects to a small relay server (see /relay_server) using Godot's built-in
# WebSocketPeer. The relay seats people in a "room" identified by a short
# code: the host who opened it, the guest who joined first, and observers.
# What the host or the guest sends goes to everyone else in the room.
#
# Why a relay (and not e.g. ENet)? Two players on residential internet
# connections almost always sit behind NAT, which makes raw UDP painful.
# WebSockets ride on top of HTTPS, so any free hosting tier (Fly.io,
# Railway, Render) handles TLS, NAT, and reverse proxying for us.
#
# This knows about connections and seats, not about the game: OnlinePlay.gd decides
# what the messages mean. If the connection drops, this reconnects by itself,
# and Main only sees `connection_lost`, then `joined` again.

# We have a place in the room: `role` says which. Again after a reconnect.
signal joined
# Who else is here changed: see `host_here`, `guest_seat` and `watching`.
signal presence_changed
# (Host only) Someone needs the whole game sent to them, with `send_to`.
signal sync_requested(id: int, for_role: String)
signal message_received(data: Variant, from_host: bool)
# The connection dropped, and we're trying to get it back.
signal connection_lost
# Out of the room (or never got in), and not going back.
signal ended(reason: String)

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

# URL of your deployed relay server. Use wss:// (TLS), which any host that
# terminates HTTPS for you provides (Fly.io, Render, Railway, etc.).
#
# The placeholder host below makes is_relay_configured() return false, which
# disables the Host/Join buttons until you point this at a real server.
const RELAY_URL := "wss://your-relay.example.com"

# Used instead for local testing: by a web build served from this machine, or
# by anything started with the TICTACTICAL_RELAY environment variable set.
const LOCAL_RELAY_URL := "ws://localhost:8080"
const RELAY_VARIABLE := "TICTACTICAL_RELAY"

# A free host that has gone to sleep can take half a minute to answer.
const CONNECT_TIMEOUT := 60.0
# Big enough for a snapshot of a large board late in the game.
const BUFFER_SIZE := 256 * 1024
# How often, and how many times, to try to get a dropped connection back.
const RETRY_SECONDS := 2.0
const MAX_RETRIES := 60
# How long to wait for a goodbye to be acknowledged.
const LEAVE_SECONDS := 2.0

# The relay closes with these when there's nothing to come back to.
const CLOSE_ROOM_ENDED := 4000
const CLOSE_REPLACED := 4001

const HOST := "host"
const GUEST := "guest"
const OBSERVER := "observer"

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

enum ConnState { IDLE, CONNECTING, IN_ROOM, RECONNECTING, LEAVING }

var state: int = ConnState.IDLE
var room_code := ""
# HOST, GUEST or OBSERVER, or "" outside a room.
var role := ""

# Who's in the room, as the relay last told us. The guest's seat is "empty",
# "here", or "away" while it's held for someone whose connection dropped.
var host_here := false
var guest_seat := "empty"
var watching := 0

# Proves to the relay that a seat is ours when we come back to it.
var _token := ""
# The host's copy of the game, kept so that reloading the page doesn't lose it.
var _saved_game: Variant = null

var _ws: WebSocketPeer = null
# What to ask for once the socket opens.
var _request: Dictionary = {}
var _retries := 0
var _timer := 0.0
# How much longer the socket has to open.
var _opening := 0.0
# Why we're leaving, for `ended`.
var _reason := ""
# A room to join as soon as we're out of this one.
var _next_code := ""

func _ready() -> void:
	# We only run _process while a socket is actually open. Idle is free.
	set_process(false)

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func relay_url() -> String:
	var override := OS.get_environment(RELAY_VARIABLE)
	if override != "":
		return override
	if SessionLink.page_host() in ["localhost", "127.0.0.1"]:
		return LOCAL_RELAY_URL
	return RELAY_URL

# Returns true once the relay URL has been pointed at a real server. Main.gd
# uses this to gate the Host/Join buttons.
func is_relay_configured() -> bool:
	return relay_url() != "" and not relay_url().contains("example.com")

# True from the moment we start connecting until `ended`.
func is_busy() -> bool:
	return state != ConnState.IDLE

func is_in_room() -> bool:
	return state == ConnState.IN_ROOM

# Open a new room.
func host() -> void:
	if state == ConnState.IDLE:
		_start({"type": "create"})

# Join a room by its code: as the guest if that seat is free, or else as an
# observer. After a page reload, back into the seat we had.
func join(code: String) -> void:
	if state == ConnState.IDLE:
		var session := SessionLink.load_session()
		if str(session.get("code", "")) == code:
			_token = str(session.get("token", ""))
			_saved_game = session.get("game", null)
			_start(_rejoin_request(code, str(session.get("role", ""))))
		else:
			_start({"type": "join", "code": code})
	elif code != room_code and code != str(_request.get("code", "")):
		_next_code = code
		leave()

# Give up our place in the room. When the host does, the room closes.
func leave() -> void:
	match state:
		ConnState.IDLE, ConnState.LEAVING:
			return
		ConnState.IN_ROOM:
			_send_envelope({"type": "leave"})
	if state == ConnState.RECONNECTING and _ws == null:
		_finish("You left the game.")
		return
	_reason = "You left the game."
	state = ConnState.LEAVING
	_timer = LEAVE_SECONDS
	_ws.close()

# Send a JSON-serializable game message (e.g. {"t": "click", "i": 4}) to
# everyone else. No-op when not in a room.
func send(data: Variant) -> void:
	if is_in_room():
		_send_envelope({"type": "msg", "data": data})

# (Host only) Answer a `sync_requested`.
func send_to(id: int, data: Variant) -> void:
	if is_in_room():
		_send_envelope({"type": "msg", "to": id, "data": data})

# (Host only) Keep `game` in case the page is reloaded.
func save_game(game: Variant) -> void:
	_saved_game = game
	_save_session()

# (Host only) The game from before the page was reloaded, or null. Only once.
func take_saved_game() -> Variant:
	var game: Variant = _saved_game
	_saved_game = null
	return game

# ---------------------------------------------------------------------------
# Internals
# ---------------------------------------------------------------------------

func _start(request: Dictionary) -> void:
	if not is_relay_configured():
		_finish("Online play isn't set up yet: this build has no relay server.")
		return
	_request = request
	state = ConnState.CONNECTING
	_retries = 0
	if not _open_socket():
		_finish("Couldn't connect to the server.")

func _open_socket() -> bool:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = BUFFER_SIZE
	_ws.outbound_buffer_size = BUFFER_SIZE
	if _ws.connect_to_url(relay_url()) != OK:
		_ws = null
		return false
	_opening = CONNECT_TIMEOUT
	set_process(true)
	return true

func _rejoin_request(code: String, old_role: String) -> Dictionary:
	# An observer stays one, rather than land in a seat that has come free.
	return {"type": "join", "code": code, "token": _token, "watch": old_role == OBSERVER}

func _send_envelope(envelope: Dictionary) -> void:
	if _ws != null:
		_ws.send_text(JSON.stringify(envelope))

func _save_session() -> void:
	SessionLink.save_session({"code": room_code, "token": _token, "role": role, "game": _saved_game})

func _process(delta: float) -> void:
	if _ws == null:
		# Between tries.
		_timer -= delta
		if state == ConnState.RECONNECTING and _timer <= 0.0 and not _open_socket():
			_retry()
		return
	var ws := _ws
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_opening -= delta
			if _opening <= 0.0:
				ws.close()
				_on_closed(-1, "")
				return
		WebSocketPeer.STATE_OPEN:
			if not _request.is_empty():
				_send_envelope(_request)
				_request = {}
			while _ws == ws and ws.get_available_packet_count() > 0:
				_handle_packet(ws.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			# Whatever came in just before it closed still counts.
			while _ws == ws and ws.get_available_packet_count() > 0:
				_handle_packet(ws.get_packet().get_string_from_utf8())
			if _ws == ws:
				_on_closed(ws.get_close_code(), ws.get_close_reason())
			return
	if state == ConnState.LEAVING:
		_timer -= delta
		if _timer <= 0.0:
			_finish(_reason)

func _on_closed(code: int, reason: String) -> void:
	_ws = null
	if state == ConnState.LEAVING:
		_finish(_reason)
	elif code == CLOSE_ROOM_ENDED or code == CLOSE_REPLACED:
		_finish(reason if reason != "" else "The game has ended.", code == CLOSE_ROOM_ENDED)
	elif state == ConnState.CONNECTING:
		# Our seat may still be there, so a reload can try again.
		_finish("Couldn't connect to the server.", false)
	else:
		_retry()

func _retry() -> void:
	_ws = null
	_retries += 1
	if _retries > MAX_RETRIES:
		_finish("Lost the connection.")
		return
	_request = _rejoin_request(room_code, role)
	_timer = RETRY_SECONDS
	if state != ConnState.RECONNECTING:
		state = ConnState.RECONNECTING
		connection_lost.emit()

func _handle_packet(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY or state == ConnState.LEAVING:
		return
	match str(parsed.get("type", "")):
		"joined":
			room_code = str(parsed.get("code", ""))
			role = str(parsed.get("role", OBSERVER))
			_token = str(parsed.get("token", ""))
			state = ConnState.IN_ROOM
			_retries = 0
			SessionLink.set_page_code(room_code)
			_save_session()
			joined.emit()
		"presence":
			host_here = bool(parsed.get("host", false))
			guest_seat = str(parsed.get("guest", "empty"))
			watching = int(parsed.get("watching", 0))
			presence_changed.emit()
		"sync":
			sync_requested.emit(int(parsed.get("id", 0)), str(parsed.get("role", OBSERVER)))
		"msg":
			message_received.emit(parsed.get("data"), str(parsed.get("from", "")) == HOST)
		"error":
			# Refused a place, there's nothing to stay connected for. Any other
			# error is about one message, which the game can do without.
			if state != ConnState.IN_ROOM:
				_ws.close()
				_finish(str(parsed.get("message", "The server refused.")))
			else:
				push_warning("Relay: %s" % str(parsed.get("message", "")))

# Back to being offline. `forget` drops our claim to the seat as well.
func _finish(reason: String, forget: bool = true) -> void:
	set_process(false)
	_ws = null
	_request = {}
	state = ConnState.IDLE
	room_code = ""
	role = ""
	host_here = false
	guest_seat = "empty"
	watching = 0
	_token = ""
	_saved_game = null
	if forget:
		SessionLink.clear_session()
		SessionLink.set_page_code("")
	ended.emit(reason)
	if _next_code != "":
		var code := _next_code
		_next_code = ""
		join(code)
