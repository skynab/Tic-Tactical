class_name Lang
extends RefCounted

# The game's languages. The English text in the code is itself the key: a
# translation is a file in lang/ (a standard .po) giving each English phrase in
# the other language, and a phrase with none is shown in English.
#
# Buttons, labels and dialogs look up plain text they're given by themselves.
# Anything put together from parts has to go through `t` first.

# Locale -> its own name for itself, as Settings lists them. Adding one takes
# its .po file as well, listed in project.godot under internationalization.
const LANGUAGES := {
	"en": "English",
	"ja": "日本語",
}

# `text` in the player's language, with `args` (a value, or an Array of them)
# put in its %s and %d. Names among the args are translated too.
#
# Other languages want the parts in another order, or not at all (an English
# plural's "s"), so a translation says {0}, {1}... for the args instead.
static func t(text: String, args: Variant = null) -> String:
	var out := String(TranslationServer.translate(text))
	if args == null:
		return out
	var parts: Array = (args if args is Array else [args]).map(func(part):
		return String(TranslationServer.translate(part)) if part is String and part != "" else part)
	return out % parts if out == text else out.format(parts)

# Several things in a row: "a, b, c".
static func list(parts: Array) -> String:
	return t(", ").join(parts.map(func(part): return t(str(part))))

# Switch to `locale`, or to the device's own language when it's "". True if
# that's a change.
static func use(locale: String) -> bool:
	if locale == "":
		locale = OS.get_locale_language()
	if not LANGUAGES.has(locale):
		locale = "en"
	var changed := TranslationServer.get_locale() != locale
	if changed:
		TranslationServer.set_locale(locale)
	return changed
