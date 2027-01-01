class_name SessionLink
extends RefCounted

# Links to an online game: the game's web address with the room code after a
# "#", like https://skynab.github.io/Tic-Tactical/#ABC234. Opening one joins
# that room.
#
# Also what the web build keeps between page loads, so reloading the page
# returns you to your seat. Everywhere but the web, the functions that touch
# the page do nothing.

# Where links point when made outside a browser, which has no address of its
# own to share.
const PAGE_URL := "https://skynab.github.io/Tic-Tactical/"

const CODE_LENGTH := 6
const CODE_CHARACTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

# sessionStorage, so it belongs to one tab: a second tab opened on the same
# link is another person, not the same one twice.
const STORAGE_KEY := "tictactical_session"

# The page calls this for as long as it's referenced.
static var _hash_callback: JavaScriptObject

static func on_web() -> bool:
	return OS.has_feature("web")

# ---------------------------------------------------------------------------
# Codes and links
# ---------------------------------------------------------------------------

# The room code in `text`, which can be a whole link, "#CODE" or just the
# code. "" if there isn't one.
static func code_in(text: String) -> String:
	var code := text.strip_edges()
	if code.contains("#"):
		code = code.get_slice("#", code.get_slice_count("#") - 1)
	code = code.to_upper()
	if code.length() != CODE_LENGTH:
		return ""
	for character in code:
		if not CODE_CHARACTERS.contains(character):
			return ""
	return code

static func link_to(code: String) -> String:
	return page() + "#" + code

# The game's own address.
static func page() -> String:
	return str(JavaScriptBridge.eval("location.href.split('#')[0]", true)) if on_web() else PAGE_URL

# ---------------------------------------------------------------------------
# The page
# ---------------------------------------------------------------------------

# The code in the page's address, or "".
static func page_code() -> String:
	if not on_web():
		return ""
	return code_in(str(JavaScriptBridge.eval("location.hash", true)))

# Put `code` in the page's address ("" takes it out), without a history entry.
static func set_page_code(code: String) -> void:
	if not on_web():
		return
	var hash_part := "" if code == "" else "#" + code
	JavaScriptBridge.eval("history.replaceState(null, '', location.pathname + location.search + %s)"
		% JSON.stringify(hash_part), true)

# Call `callback` when the address changes under a running game, as when
# someone pastes a link into the tab: the browser doesn't reload for a new "#".
static func on_page_code_changed(callback: Callable) -> void:
	if not on_web():
		return
	_hash_callback = JavaScriptBridge.create_callback(func(_args: Array): callback.call())
	JavaScriptBridge.get_interface("window").addEventListener("hashchange", _hash_callback)

# The machine the page came from, or "".
static func page_host() -> String:
	return str(JavaScriptBridge.eval("location.hostname", true)) if on_web() else ""

# ---------------------------------------------------------------------------
# Kept across a reload
# ---------------------------------------------------------------------------

static func save_session(session: Dictionary) -> void:
	if not on_web():
		return
	# Storage can be switched off, which only costs the return after a reload.
	JavaScriptBridge.eval("try { sessionStorage.setItem('%s', %s) } catch (e) {}"
		% [STORAGE_KEY, JSON.stringify(JSON.stringify(session))], true)

static func load_session() -> Dictionary:
	if not on_web():
		return {}
	var text: Variant = JavaScriptBridge.eval(
		"(() => { try { return sessionStorage.getItem('%s') || '' } catch (e) { return '' } })()" % STORAGE_KEY, true)
	if typeof(text) != TYPE_STRING or text == "":
		return {}
	var session: Variant = JSON.parse_string(text)
	return session if typeof(session) == TYPE_DICTIONARY else {}

static func clear_session() -> void:
	if on_web():
		JavaScriptBridge.eval("try { sessionStorage.removeItem('%s') } catch (e) {}" % STORAGE_KEY, true)
