class_name WebApp
extends Node

# The web page installed as an app, or just visited before: its service worker
# keeps the whole game, so it starts without a connection. The price is that it
# also starts the version it kept, and fetches a new one in the background.
#
# When there's a new one this switches to it, which reloads the page, but only if
# nobody has started playing. Otherwise, and mostly, that's as the next visit starts.

const LOOK := "navigator.serviceWorker && navigator.serviceWorker.getRegistration().then(r => r && r.update()).catch(() => {})"

var _touched := false

func _ready() -> void:
	if not SessionLink.on_web():
		return
	JavaScriptBridge.pwa_update_available.connect(_on_update)
	if JavaScriptBridge.pwa_needs_update():
		_on_update()
	# Browsers look for a new one in their own time, which can be never.
	JavaScriptBridge.eval(LOOK, true)

func _input(event: InputEvent) -> void:
	if event.is_pressed():
		_touched = true

func _on_update() -> void:
	if not _touched:
		JavaScriptBridge.pwa_update()
