class_name Loc
extends RefCounted
## Localization. All player-visible text lives in data/i18n/*.json as entries
## { "id": key, "en": "...", "de": "..." } and is registered with Godot's TranslationServer.
##
## Key conventions:
## - UI and messages: "ui.*", "msg.*", "log.*", "help.*", "cond.*", "target.*", "stat.*"
## - Data names: "<category>.<id>" (e.g. "skills.slash"), descriptions "<category>.<id>.desc"
## Placeholders use names: "{name} reaches level {level}" -> Loc.t(key, {"name": ..., "level": ...}).
## New text: add a key to data/i18n (English + German), never a literal string in code.

const LANGUAGES: Array[Dictionary] = [
	{"code": "en", "label": "English"},
	{"code": "de", "label": "Deutsch"},
]
const DEFAULT_LANGUAGE := "en"

static var _loaded := false


## Registers all tables with the TranslationServer (once). Called lazily by t().
static func load_tables() -> void:
	if _loaded:
		return
	_loaded = true
	var per_lang := {}
	for lang in LANGUAGES:
		var tr_res := Translation.new()
		tr_res.locale = lang.code
		per_lang[lang.code] = tr_res
	for entry in DB.get_all("i18n"):
		for code in per_lang:
			if entry.has(code):
				per_lang[code].add_message(entry.id, entry[code])
	for code in per_lang:
		TranslationServer.add_translation(per_lang[code])
	if not is_supported(TranslationServer.get_locale()):
		TranslationServer.set_locale(DEFAULT_LANGUAGE)


static func is_supported(code: String) -> bool:
	return LANGUAGES.any(func(l): return l.code == code)


static func set_language(code: String) -> void:
	load_tables()
	TranslationServer.set_locale(code if is_supported(code) else DEFAULT_LANGUAGE)


static func language() -> String:
	load_tables()
	var loc := TranslationServer.get_locale()
	return loc if is_supported(loc) else DEFAULT_LANGUAGE


## Translated text for a key, with {placeholders} filled from args.
## A missing key comes back unchanged, so gaps are visible (and the tests catch them).
static func t(key: String, args: Dictionary = {}) -> String:
	load_tables()
	var text := String(TranslationServer.translate(key))
	return text.format(args) if not args.is_empty() else text


## Display name of a data entry, e.g. Loc.name_of("classes", "warrior").
static func name_of(category: String, id: String) -> String:
	if id == "":
		return ""
	if category == "items" and id.contains("+"):  # improved equipment: the quality behind the name
		var plain := t("items." + ItemForge.base_of(id))
		var q := ItemForge.quality(id)
		return t("ui.forge.name", {"item": plain, "quality": t("quality.%d" % q)}) if q > 0 else plain
	return t("%s.%s" % [category, id])


## Description of a data entry, "" if there is none.
static func desc_of(category: String, id: String) -> String:
	var key := "%s.%s.desc" % [category, ItemForge.base_of(id) if category == "items" else id]
	var text := t(key)
	return "" if text == key else text


## A UI message that is translated when shown: { "key", "args" }.
static func msg(key: String, args: Dictionary = {}) -> Dictionary:
	return {"key": key, "args": args}


static func format_msg(m: Dictionary) -> String:
	return t(m.get("key", ""), m.get("args", {}))
