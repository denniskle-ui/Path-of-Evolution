class_name HouseTalk
extends Control
## Talking to the person of a house (data/interiors): the speech bubble and the windows behind it
## (trade, forge, books, kitchen ...). Used inside the houses and at the open market of the town.

signal left
## The talk leads to a tab of the game ("team", "hunt").
signal open_requested(tab: String)
signal extended
## The player wants to see the next stage.
signal preview

var entry: Dictionary
var _talk := TalkWindow.new()
var _shop: ShopWindow

## Where the tail of the bubble points to (in this control).
var target: Vector2:
	set(v):
		_talk.target = v


func setup(p_entry: Dictionary) -> void:
	entry = p_entry


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var kitchen := "cook"
	var actions: Array = entry.actions.filter(func(a): return a != kitchen or GameState.quests.is_done(kitchen))
	if entry.get("costs", []).size() > 0:
		actions = actions.filter(func(a): return a != "talk") + ["extend", "talk"]
	_talk.setup(entry.keeper, actions, entry.id)
	_talk.chosen.connect(_on_chosen)
	add_child(_talk)


## The part of the screen that the bubble leaves free.
func free_area() -> Rect2:
	return _talk.free_area()


## Where the head of the person belongs in the free area, next to the tail of the bubble.
func head_place() -> Vector2:
	var area := free_area()
	return area.position + (Vector2(area.size.x * 0.5, area.size.y * 0.4) if size.x > size.y * 1.3 else Vector2(area.size.x * 0.5, 30))


func _on_chosen(action: String) -> void:
	match action:
		"leave": left.emit()
		"team": _go("team")
		"travel": _go("hunt")
		"buy", "sell":
			var shop := ShopWindow.new()
			shop.setup(entry.keeper, GameState.house_stage(entry.id), action == "sell")
			_open_window(shop)
		"extended": extended.emit()
		"preview": preview.emit()
		"cook", "devices", "potions", "companions": _open_window(SupplyWindow.new().for_house(entry.id))
		"forge": _open_window(ForgeWindow.new().for_house(entry.id))
		"gems": _open_window(GemWindow.new())
		"book": _open_window(BookWindow.new())


func _go(tab: String) -> void:
	left.emit()
	open_requested.emit(tab)


func _open_window(window: ShopWindow) -> void:
	_talk.hide()
	_shop = window
	_shop.closed.connect(func():
		_shop.queue_free()
		_shop = null
		_talk.show())
	add_child(_shop)
