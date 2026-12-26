class_name CardSorter
extends StaticBody3D
## The card sorter (Tools "sorter"): a desk-top machine in the shape of a
## bank's two-pocket note counter, in beige-box plastic with a green
## readout. It's fixed on the work table by the shipping corner
## (INSTALL_TABLE) and takes the table over: the machine at the back, its
## two pockets on the ledge at its feet, the sell chute's shipping box at
## its side, and room in front for an open binder.
##
## Its one rule, printed on its front: the first copy you don't have goes to
## TO FILE, everything else goes to TO SELL. Click it with cards in hand and
## the whole hand goes into the feed tray on top. It reads them one at a
## time (cards_per_second()): each card shows face on in the reading window
## and then flicks down into one of two pockets, trays just like the Sorting
## Tray, named for what you do with them next: To File (`needed_tray`: a
## card the collection still needs, and not already in the pocket) and To
## Sell (`surplus_tray`: everything else). Each pocket's lit strip counts
## its cards. With empty hands, click a pocket to take a hand of cards off
## its stack; with the Sorting Tray in hand, click To Sell to tip its stack
## onto the tray. Nothing is ever filed for you.
##
## It explains itself on its own casing and readout: no prompt is shown
## for it (the user's call).
##
## It stops, its readout and lamp blinking amber, when the next card has
## nowhere to go: STOP_FILE_FULL or STOP_SELL_FULL (POCKET cards each).
## Nothing else stops it.
##
## Its upgrades, each a part you can see:
## - Sell Chute ("surplus_chute"): duplicates are sold through Sales.sell
##   down a slide into the shipping box set at its side (dock_pose()) while
##   that box has room, and only then go to the pocket.
## - Pack Feeder ("pack_feeder"): a slitter bar on the feed tray. Click the
##   machine with a sealed pack or a whole booster box in hand and it opens
##   them itself (feed_packs), a pack at a time as the tray runs empty. A
##   card worth a "Score!" from one of its packs holds in the window for
##   HIT_HOLD seconds (hit_read), so a big pull is still seen.
## - Mk II ("sorter_mk2"): twice as fast, and To File is kept as one stack
##   in shelf order: by set, then by collector number, the lowest on top.
##   waiting_sets() says whose cards are in it (the shelf marks them).
##
## Its origin is the middle of the table top; the machine's front faces
## local +z, toward the door.

## Sells a duplicate down the chute: copy `id`, for `cents`.
signal card_sold(id: int, cents: int)
## A card worth showing off came out of a pack it opened: copy `id`.
signal hit_read(id: int)

## The work table it's fixed on (StoreBuilder.TABLE_CENTERS), and its turn:
## front toward the door on the right-hand wall.
const INSTALL_TABLE := 3
const INSTALL_YAW := PI / 2
## The case: outside size and its centre on the table (x, z). It stands on
## a plinth that runs out in front of it as the pockets' ledge.
const BODY := Vector3(0.6, 0.44, 0.26)
const BODY_AT := Vector2(0.08, -0.3)
const PLINTH := 0.02
const LEDGE := 0.1
## The feed tray on top: inside size (y: its walls), wall thickness, and how
## far it tips toward you. A sealed booster box fits in it.
const FEED := Vector3(0.2, 0.09, 0.18)
const FEED_WALL := 0.006
const FEED_TILT := deg_to_rad(18.0)
## The pockets' centres (x, z), To File then To Sell (the chute's side):
## upright trays on the ledge.
const NEEDED_AT := Vector2(0.22, -0.125)
const SURPLUS_AT := Vector2(-0.06, -0.125)
## The lit strip over each pocket: its middle's height, its size, and how
## tall its letters are (read from the table's edge).
const STRIP_Y := 0.165
const STRIP := Vector2(0.23, 0.05)
const POCKET_LABEL_HEIGHT := 0.024
## The reading window's middle height.
const WINDOW_Y := 0.275
## What's lit over each pocket, and what the readout says at a stop: what's
## full, then what to do about it.
const FILE_NAME := "TO FILE"
const SELL_NAME := "TO SELL"
const STOP_FILE_FULL := "TO FILE FULL\nTAKE STACK"
const STOP_SELL_FULL := "TO SELL FULL\nEMPTY IT"
## Where the chute's shipping box stands (x, z), and how near a box must
## be put down to snap into place there.
const DOCK_AT := Vector2(-0.475, -0.3)
const DOCK_SNAP := 0.3
## Cards a pocket holds before the machine stops, and sealed packs the feed
## tray holds (a booster box's worth).
const POCKET := 100
const PACK_ROOM := PackContents.BOX_PACKS
## How fast it reads cards, and the Mk II's speed-up (to tune in playtests).
## Close to dropping cards on the Sorting Tray by hand (ten a second), so
## the machine never looks slower than the hands it replaces.
const CARDS_PER_SECOND := 8.0
const MK2_SPEEDUP := 2.0
## How long a card worth a "Score!" from a pack holds in the window.
const HIT_HOLD := 1.0
## A card on its way through takes this long over each leg (tray to case,
## window to pocket), and at most this many are in the air at once.
const FLY_SECONDS := 0.14
const MAX_FLYERS := 12
## A card in the feed tray adds this much to the stack there; a sealed
## pack, this much.
const CARD_STACK := 0.0004
const PACK_STACK := 0.002
const PLASTIC := Color(0.83, 0.79, 0.69)
const PLASTIC_DARK := Color(0.66, 0.62, 0.53)
const READOUT := Color(0.35, 1.0, 0.45)
const READOUT_STOPPED := Color(1.0, 0.68, 0.18)
const FILE_LIGHT := Color(0.96, 0.78, 0.33)
const SELL_LIGHT := Color(0.94, 0.94, 0.92)
const BLINK := 0.5
## Fewest seconds between two sale chimes from the chute, and between two
## packs heard tearing inside it.
const CHIME_GAP := 0.8

## Cards fed in and not yet read, the next one first.
var queue: Array[int] = []
## Sealed packs in the feed tray (their set codes), the next one first.
var packs: Array[String] = []
var needed_tray: SortingTray
var surplus_tray: SortingTray
## Whether the collection still needs copy `id` (Hands.collection_needs).
var needs: Callable = func(_id: int) -> bool: return false
## Rolls what its packs hold (Main: the same as the hands' packs).
var pack_rng := RandomNumberGenerator.new()
## Why it's stopped ("" while it can go on): the readout's message.
var stop_reason := ""

var _clock := 0.0
var _blink := 0.0
var _hold := 0.0
var _last_chime := -INF
var _last_rip := -INF
var _flyers := 0
## Copies that came out of packs it opened and haven't been read yet.
var _from_packs := {}
var _readout: Label3D
var _feed: Node3D
var _hopper_stack: MeshInstance3D
var _pack_stack: MeshInstance3D
var _slitter: Node3D
var _window_card: MeshInstance3D
var _chute: Node3D
var _mk2_badge: Label3D
var _file_label: Label3D
var _sell_label: Label3D
var _lamp: StandardMaterial3D
var _lamp_state := -1
var _flyer_material: StandardMaterial3D
var _plastic: StandardMaterial3D
var _dark: StandardMaterial3D


func _init() -> void:
	name = "CardSorter"


## The sorter in `pile`, if there is one.
static func find(pile: Node) -> CardSorter:
	if pile == null:
		return null
	for child in pile.get_children():
		if child is CardSorter and not child.is_queued_for_deletion():
			return child
	return null


## Builds a sorter and fixes it on its table in `pile`. Returns it.
static func install(pile: Node3D) -> CardSorter:
	var sorter := CardSorter.new()
	sorter.build()
	pile.add_child(sorter)
	sorter.global_transform = install_pose()
	return sorter


## Where it stands: the middle of its table's top, turned to the door.
static func install_pose() -> Transform3D:
	var store := preload("res://scripts/store/store_builder.gd")
	var table: Vector2 = store.TABLE_CENTERS[INSTALL_TABLE]
	return Transform3D(Basis(Vector3.UP, INSTALL_YAW), Vector3(table.x, store.TABLE_SIZE.y, table.y))


func build() -> void:
	collision_layer = Binder.PHYSICS_LAYER
	collision_mask = 0
	_plastic = _material(PLASTIC, 0.55)
	_dark = _material(PLASTIC_DARK, 0.6)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BODY.x, BODY.y + FEED.y, BODY.z)
	shape.shape = box
	shape.position = Vector3(BODY_AT.x, box.size.y / 2, BODY_AT.y)
	add_child(shape)
	_build_body()
	_build_feed()
	_build_front()
	needed_tray = _pocket("NeededPocket", NEEDED_AT)
	surplus_tray = _pocket("SurplusPocket", SURPLUS_AT)
	_build_chute()
	refresh()


## Shows the upgrades owned (the chute, the slitter, the Mk II badge).
func refresh() -> void:
	_chute.visible = has_chute()
	_slitter.visible = has_feeder()
	_mk2_badge.visible = is_mk2()
	_refresh_feed()
	_show_readout()


func has_chute() -> bool:
	return Progression.has_tool("surplus_chute")


func has_feeder() -> bool:
	return Progression.has_tool("pack_feeder")


func is_mk2() -> bool:
	return Progression.has_tool("sorter_mk2")


func cards_per_second() -> float:
	return CARDS_PER_SECOND * (MK2_SPEEDUP if is_mk2() else 1.0)


## Cards go into the feed tray, after those already waiting.
func feed(ids: Array[int]) -> void:
	queue.append_array(ids)
	_refresh_feed()
	_show_readout()


## How many more sealed packs the feed tray takes (none without the Pack
## Feeder).
func pack_room() -> int:
	return maxi(PACK_ROOM - packs.size(), 0) if has_feeder() else 0


## `count` sealed packs of set `code` go into the feed tray, to be opened
## after the cards and packs already waiting. Returns whether they fitted
## (all or none go in).
func feed_packs(code: String, count := 1) -> bool:
	if count <= 0 or count > pack_room():
		return false
	for i in count:
		packs.append(code)
	_refresh_feed()
	_show_readout()
	return true


## Slits the next sealed pack open: its cards (new copies, PackContents)
## join the queue. Returns them.
func open_next_pack() -> Array[int]:
	var ids: Array[int] = []
	if packs.is_empty():
		return ids
	var code: String = packs.pop_front()
	ids.assign(Collection.add_all(PackContents.draw(code, pack_rng)))
	Achievements.cards_found(ids)
	for id in ids:
		_from_packs[id] = true
	queue.append_array(ids)
	var now := Time.get_ticks_msec() / 1000.0
	if is_inside_tree() and now - _last_rip >= CHIME_GAP:
		_last_rip = now
		FeedbackSounds.play(get_parent(), global_position, FeedbackSounds.Kind.PACK_RIP)
	_refresh_feed()
	return ids


## Where a fed card or pack drops in (global): just over the feed tray.
func hopper_pose() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.RIGHT, -PI / 2),
		Vector3(BODY_AT.x, BODY.y + FEED.y + 0.03, BODY_AT.y))


## Where the chute's shipping box stands (global), and the box there now, if
## an open one is (null if not, or without the chute).
func dock_pose() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(DOCK_AT.x, 0, DOCK_AT.y))


func docked_box() -> ShippingBox:
	if not has_chute() or get_parent() == null:
		return null
	var dock := dock_pose().origin
	for child in get_parent().get_children():
		if child is ShippingBox and not child.sealed and not child.is_queued_for_deletion() \
				and absf(child.global_position.y - dock.y) < 0.05 \
				and Vector2(child.global_position.x - dock.x, child.global_position.z - dock.z).length() < 0.12:
			return child
	return null


## Whether a box put down at global point `at` snaps into the dock.
func snaps_to_dock(at: Vector3) -> bool:
	var dock := dock_pose().origin
	return has_chute() and absf(at.y - dock.y) < 0.05 and Vector2(at.x - dock.x, at.z - dock.z).length() < DOCK_SNAP


## Whether copy `id` goes to To File: still needed, and no copy of its card
## is in the pocket already.
func goes_to_needed(id: int) -> bool:
	if not needs.call(id):
		return false
	var card := Collection.card_id(id)
	for other in needed_tray.cards:
		if Collection.card_id(other) == card:
			return false
	return true


## Why copy `id` can't be read now ("" if it can).
func blocker(id: int) -> String:
	if goes_to_needed(id):
		return STOP_FILE_FULL if needed_tray.cards.size() >= POCKET else ""
	if docked_box() != null and docked_box().has_room():
		return ""
	return STOP_SELL_FULL if surplus_tray.cards.size() >= POCKET else ""


## The sets with cards waiting in To File (their codes as keys), for the
## shelf to mark: the Mk II's doing.
func waiting_sets() -> Dictionary:
	var codes := {}
	if is_mk2():
		for id in needed_tray.cards:
			codes[Collection.card(id).set_code] = true
	return codes


## Reads the next card into its pocket (or down the chute), opening the
## next sealed pack first if the tray's out of cards. Returns whether one
## was read; if not, stop_reason says why.
func sort_next() -> bool:
	if queue.is_empty():
		open_next_pack()
	if queue.is_empty():
		_show_readout()
		return false
	var id: int = queue[0]
	stop_reason = blocker(id)
	if stop_reason != "":
		_show_readout()
		return false
	queue.pop_front()
	CardView.apply(_window_card.material_override, id)
	_window_card.visible = true
	_fly(_feed_point(), Vector3(BODY_AT.x, BODY.y, BODY_AT.y), 0.0)
	if _from_packs.erase(id) and Hud.value_tier(Prices.sale_cents(Collection.card(id))) > 0:
		_hold = HIT_HOLD
		hit_read.emit(id)
	var window := Vector3(BODY_AT.x, WINDOW_Y - PileWorld.CARD_SIZE.y / 2, _front() + 0.012)
	if goes_to_needed(id):
		var cards: Array[int] = needed_tray.cards.duplicate()
		var at := cards.size()
		if is_mk2():
			# Kept in shelf order with the last card at the bottom, so the
			# first set's lowest number is on top.
			at = 0
			while at < cards.size() and _comes_after(cards[at], id):
				at += 1
		cards.insert(at, id)
		needed_tray.set_cards(cards)
		_fly(window, _pocket_point(NEEDED_AT), _hold)
	else:
		var box := docked_box()
		if box != null and box.has_room():
			var cents := Sales.sell(id)
			box.add_card(id)
			card_sold.emit(id, cents)
			_fly(window, to_local(box.global_position) + Vector3(0, 0.12, 0), _hold)
			var now := Time.get_ticks_msec() / 1000.0
			if now - _last_chime >= CHIME_GAP:
				_last_chime = now
				FeedbackSounds.play(get_parent(), box.global_position, FeedbackSounds.Kind.CARD_SOLD)
		else:
			surplus_tray.add(id)
			_fly(window, _pocket_point(SURPLUS_AT), _hold)
	_refresh_feed()
	_show_readout()
	return true


## Whether copy `a` belongs under copy `b` in the Mk II's To File stack: a
## later set on the shelf, or a higher number in the same set.
static func _comes_after(a: int, b: int) -> bool:
	var first := Collection.card(a)
	var second := Collection.card(b)
	if first.set_code != second.set_code:
		return _shelf_rank(first.set_code) > _shelf_rank(second.set_code)
	return first.collector_number > second.collector_number


static func _shelf_rank(code: String) -> int:
	return CardDatabase.sets_in_shelf_order().find(CardDatabase.get_set(code))


## The To File stack, top card first, as it comes into hand (Mk II: in
## shelf order), or only its top `count` cards.
func take_needed(count := -1) -> Array[int]:
	return _take(needed_tray, count)


## The To Sell stack, the same way, or only its front `count` cards.
func take_surplus(count := -1) -> Array[int]:
	return _take(surplus_tray, count)


func _take(tray: SortingTray, count := -1) -> Array[int]:
	var ids := tray.take(count)
	_show_readout()
	return ids


func _process(delta: float) -> void:
	_blink += delta
	if stop_reason != "":
		var lit := fmod(_blink, 2 * BLINK) < BLINK
		_readout.modulate = READOUT_STOPPED if lit else READOUT_STOPPED.darkened(0.7)
		_set_lamp(2 if lit else 0)
		# It starts again once what stopped it is out of the way.
		if not queue.is_empty() and blocker(queue[0]) == "":
			stop_reason = ""
			_show_readout()
		return
	if queue.is_empty() and packs.is_empty():
		_clock = 0.0
		_hold = 0.0
		_set_lamp(0)
		return
	_set_lamp(1)
	if _hold > 0.0:
		_hold -= delta # A big pull stays in the window a moment.
		return
	_clock += delta
	var step := 1.0 / cards_per_second()
	while _clock >= step and stop_reason == "" and _hold <= 0.0 and not (queue.is_empty() and packs.is_empty()):
		_clock -= step
		sort_next()


func _show_readout() -> void:
	if _readout == null:
		return
	if _file_label != null and needed_tray != null:
		_file_label.text = "%s  %03d" % [FILE_NAME, needed_tray.cards.size()]
		_sell_label.text = "%s  %03d" % [SELL_NAME, surplus_tray.cards.size()]
	if stop_reason != "":
		_readout.text = stop_reason
		return
	_readout.modulate = READOUT
	if not packs.is_empty():
		_readout.text = "SORTING  %03d\n%02d %s" % [queue.size(), packs.size(), "PACK" if packs.size() == 1 else "PACKS"]
	elif not queue.is_empty():
		_readout.text = "SORTING  %03d" % queue.size()
	else:
		# Cards waiting to be filed are the news once it's done.
		var waiting := needed_tray.cards.size() if needed_tray != null else 0
		_readout.text = "READY" if waiting == 0 else "DONE\n%03d %s" % [waiting, FILE_NAME]
		_window_card.visible = false


## The lamp: 0 off, 1 green (running), 2 amber (it needs you).
func _set_lamp(state: int) -> void:
	if state == _lamp_state or _lamp == null:
		return
	_lamp_state = state
	var colour: Color = [Color(0.16, 0.18, 0.16), READOUT, READOUT_STOPPED][state]
	_lamp.albedo_color = colour
	_lamp.emission_enabled = state > 0
	_lamp.emission = colour
	_lamp.emission_energy_multiplier = 0.9


func _refresh_feed() -> void:
	var room := FEED.y - 0.015
	var pack_height := minf(packs.size() * PACK_STACK, room)
	var height := minf(queue.size() * CARD_STACK, room - pack_height)
	_pack_stack.visible = not packs.is_empty()
	_pack_stack.scale.y = maxf(pack_height, 0.0001)
	_pack_stack.position.y = FEED_WALL + pack_height / 2
	_hopper_stack.visible = not queue.is_empty()
	_hopper_stack.scale.y = maxf(height, 0.0001)
	_hopper_stack.position.y = FEED_WALL + pack_height + height / 2


## The case's front face (local z).
static func _front() -> float:
	return BODY_AT.y + BODY.z / 2


## The top of the stack in the feed tray, and the top of the pocket at
## `at`: where a card in the air sets out from and lands (local).
func _feed_point() -> Vector3:
	return _feed.position + _feed.basis * Vector3(0, _hopper_stack.position.y + 0.01, 0)


func _pocket_point(at: Vector2) -> Vector3:
	return Vector3(at.x, PLINTH + SortingTray.standing_height() * 0.7, at.y)


## A card flicks from `from` to `to` (local) after `delay` seconds: the
## motion that shows where each card goes. Only in the scene, and never
## more than MAX_FLYERS at once.
func _fly(from: Vector3, to: Vector3, delay: float) -> void:
	if not is_inside_tree() or _flyers >= MAX_FLYERS:
		return
	if _flyer_material == null:
		_flyer_material = StandardMaterial3D.new()
		_flyer_material.albedo_color = Color(0.93, 0.92, 0.88)
		_flyer_material.albedo_texture = CardDatabase.card_back
		_flyer_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flyer_material.roughness = 0.7
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PileWorld.CARD_SIZE
	card.mesh = quad
	card.material_override = _flyer_material
	card.position = from
	card.visible = delay <= 0.0
	add_child(card)
	_flyers += 1
	var tween := card.create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
		tween.tween_callback(card.show)
	tween.tween_property(card, "position", to, FLY_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(card, "rotation:x", -0.5, FLY_SECONDS)
	tween.tween_callback(card.queue_free)
	card.tree_exiting.connect(_flyer_gone)


func _flyer_gone() -> void:
	_flyers -= 1


## The case on its plinth: a beige box with a darker base that runs out in
## front as the pockets' ledge, with a low lip.
func _build_body() -> void:
	var front := _front()
	_part(Vector3(BODY.x, BODY.y - PLINTH, BODY.z), Vector3(BODY_AT.x, PLINTH + (BODY.y - PLINTH) / 2, BODY_AT.y), _plastic)
	var depth := BODY.z + LEDGE + 0.01
	_part(Vector3(BODY.x + 0.02, PLINTH, depth), Vector3(BODY_AT.x, PLINTH / 2, front + LEDGE - depth / 2), _dark)
	_part(Vector3(BODY.x + 0.02, 0.035, 0.008), Vector3(BODY_AT.x, 0.0175, front + LEDGE - 0.004), _plastic)
	for side in [-1.0, 1.0]:
		_part(Vector3(0.008, 0.035, LEDGE), Vector3(BODY_AT.x + side * (BODY.x / 2 + 0.006), 0.0175, front + LEDGE / 2), _plastic)
		# Vents along the sides.
		for i in 6:
			_part(Vector3(0.002, 0.008, BODY.z * 0.5), Vector3(BODY_AT.x + side * (BODY.x / 2 + 0.001), 0.2 + i * 0.022, BODY_AT.y), _dark)
	_part(Vector3(0.008, 0.035, LEDGE), Vector3(BODY_AT.x, 0.0175, front + LEDGE / 2), _plastic)


## The feed tray on top: an open tray tipped toward you, with the fed stack
## (and sealed packs, under it) showing inside, IN printed on its lip, and
## the Pack Feeder's slitter bar across it.
func _build_feed() -> void:
	_feed = Node3D.new()
	_feed.name = "FeedTray"
	_feed.basis = Basis(Vector3.RIGHT, FEED_TILT)
	_feed.position = Vector3(BODY_AT.x, BODY.y + sin(FEED_TILT) * FEED.z / 2, BODY_AT.y)
	add_child(_feed)
	var outer := Vector3(FEED.x + 2 * FEED_WALL, FEED.y, FEED.z + 2 * FEED_WALL)
	_part(Vector3(outer.x, FEED_WALL, outer.z), Vector3(0, FEED_WALL / 2, 0), _dark, _feed)
	_part(Vector3(outer.x, FEED.y, FEED_WALL), Vector3(0, FEED.y / 2, -(outer.z - FEED_WALL) / 2), _plastic, _feed)
	_part(Vector3(outer.x, 0.03, FEED_WALL), Vector3(0, 0.015, (outer.z - FEED_WALL) / 2), _plastic, _feed)
	for side in [-1.0, 1.0]:
		_part(Vector3(FEED_WALL, FEED.y, outer.z), Vector3(side * (outer.x - FEED_WALL) / 2, FEED.y / 2, 0), _plastic, _feed)
	# What holds the tray up at the back.
	_part(Vector3(outer.x * 0.8, sin(FEED_TILT) * FEED.z, 0.05), Vector3(BODY_AT.x, BODY.y + sin(FEED_TILT) * FEED.z / 2, BODY_AT.y - FEED.z / 2 + 0.03), _dark)
	_pack_stack = _stack(Vector2(0.066, 0.115), Color(0.72, 0.74, 0.78), 0.35)
	_pack_stack.name = "PackStack"
	_hopper_stack = _stack(PileWorld.CARD_SIZE, Color(0.9, 0.9, 0.88), 0.8)
	_hopper_stack.name = "CardStack"
	var mark := _print("IN", Vector3(0, 0.015, outer.z / 2 + 0.001), 0.02)
	mark.name = "InMark"
	remove_child(mark)
	_feed.add_child(mark)
	_slitter = Node3D.new()
	_slitter.name = "Slitter"
	_feed.add_child(_slitter)
	_part(Vector3(outer.x + 0.01, 0.014, 0.022), Vector3(0, FEED.y + 0.007, 0.02), _dark, _slitter)
	_part(Vector3(FEED.x * 0.9, 0.004, 0.002), Vector3(0, FEED.y - 0.002, 0.02), _material(Color(0.8, 0.82, 0.85), 0.2), _slitter)
	for side in [-1.0, 1.0]:
		_part(Vector3(0.012, 0.03, 0.022), Vector3(side * outer.x / 2, FEED.y - 0.008, 0.02), _dark, _slitter)


func _stack(card: Vector2, colour: Color, roughness: float) -> MeshInstance3D:
	var stack := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(card.x, 1.0, card.y)
	stack.mesh = block
	stack.material_override = _material(colour, roughness)
	_feed.add_child(stack)
	return stack


## The front: the green readout and the lamp, the reading window with the
## card being read face on, the rule printed either side of it, the lit
## strip over each pocket and the Mk II badge.
func _build_front() -> void:
	var front := _front()
	var screen := _part(Vector3(0.27, 0.07, 0.004), Vector3(BODY_AT.x + 0.13, 0.385, front + 0.002), _material(Color(0.04, 0.06, 0.05), 0.3))
	screen.name = "ReadoutGlass"
	_readout = Label3D.new()
	_readout.name = "Readout"
	# An LED readout: the machine voice with even-width digits.
	_readout.font = UiStyle.machine_mono()
	_readout.font_size = 40
	_readout.outline_size = 0
	_readout.pixel_size = 0.0007
	_readout.modulate = READOUT
	_readout.shaded = false
	_readout.double_sided = false
	_readout.position = Vector3(BODY_AT.x + 0.13, 0.385, front + 0.0045)
	add_child(_readout)
	# The lamp: green while it runs, amber when it needs you.
	_lamp = _material(Color(0.16, 0.18, 0.16), 0.3)
	var lamp := MeshInstance3D.new()
	lamp.name = "Lamp"
	var bulb := SphereMesh.new()
	bulb.radius = 0.016
	bulb.height = 0.032
	lamp.mesh = bulb
	lamp.material_override = _lamp
	lamp.position = Vector3(BODY_AT.x - 0.25, 0.385, front + 0.004)
	add_child(lamp)
	_part(Vector3(0.04, 0.04, 0.003), Vector3(BODY_AT.x - 0.25, 0.385, front + 0.0015), _dark)
	_print("CARD SORTER", Vector3(BODY_AT.x - 0.12, 0.398, front + 0.002), 0.014)
	_mk2_badge = _print("MK II", Vector3(BODY_AT.x - 0.12, 0.372, front + 0.002), 0.016)
	_mk2_badge.name = "Mk2Badge"
	# The reading window: a dark opening with the card standing in it.
	var card := PileWorld.CARD_SIZE
	_part(Vector3(card.x + 0.022, card.y + 0.022, 0.004), Vector3(BODY_AT.x, WINDOW_Y, front + 0.002), _dark)
	_part(Vector3(card.x + 0.01, card.y + 0.01, 0.003), Vector3(BODY_AT.x, WINDOW_Y, front + 0.0035), _material(Color(0.05, 0.05, 0.06), 0.2))
	_window_card = MeshInstance3D.new()
	_window_card.name = "WindowCard"
	var quad := QuadMesh.new()
	quad.size = card
	_window_card.mesh = quad
	_window_card.position = Vector3(BODY_AT.x, WINDOW_Y, front + 0.0055)
	var face := ShaderMaterial.new()
	face.shader = preload("res://shaders/binder_card.gdshader")
	_window_card.material_override = face
	_window_card.visible = false
	add_child(_window_card)
	# Its rule, either side of the window, each half over its own pocket.
	var rule_file := _print("FIRST COPY\nYOU DON'T HAVE", Vector3(NEEDED_AT.x + 0.01, WINDOW_Y, front + 0.002), 0.017)
	rule_file.name = "RuleFile"
	var rule_sell := _print("EVERYTHING\nELSE", Vector3(SURPLUS_AT.x - 0.01, WINDOW_Y, front + 0.002), 0.017)
	rule_sell.name = "RuleSell"
	_file_label = _strip(NEEDED_AT.x, FILE_LIGHT, "FileLabel")
	_sell_label = _strip(SURPLUS_AT.x, SELL_LIGHT, "SellLabel")


## The lit strip over the pocket at `x`: its name and how many cards it
## holds, in `light`.
func _strip(x: float, light: Color, label_name: String) -> Label3D:
	var front := _front()
	_part(Vector3(STRIP.x, STRIP.y, 0.004), Vector3(x, STRIP_Y, front + 0.002), _material(Color(0.05, 0.05, 0.045), 0.3))
	var label := _print("", Vector3(x, STRIP_Y, front + 0.0045), POCKET_LABEL_HEIGHT)
	label.name = label_name
	label.font = UiStyle.machine_mono()
	label.modulate = light
	label.shaded = false
	return label


## The chute: a beige slide out of the To Sell side down into the box at
## the dock.
func _build_chute() -> void:
	_chute = Node3D.new()
	_chute.name = "Chute"
	add_child(_chute)
	var side := BODY_AT.x - BODY.x / 2
	var length := 0.18
	var slide := Node3D.new()
	slide.position = Vector3(side - 0.07, 0.17, BODY_AT.y)
	slide.rotation.z = deg_to_rad(25.0)
	_chute.add_child(slide)
	_part(Vector3(length, 0.004, 0.1), Vector3.ZERO, _plastic, slide)
	for edge in [-1.0, 1.0]:
		_part(Vector3(length, 0.02, 0.004), Vector3(0, 0.01, edge * 0.05), _plastic, slide)
	_part(Vector3(0.012, 0.06, 0.11), Vector3(side - 0.006, 0.17, BODY_AT.y), _dark, _chute)


## One pocket: a tray like the Sorting Tray (holding POCKET cards), fixed
## on the ledge in front of the machine.
func _pocket(pocket_name: String, at: Vector2) -> SortingTray:
	var tray := SortingTray.new()
	tray.build([], POCKET)
	tray.name = pocket_name
	tray.set_meta("sorter_pocket", true)
	tray.position = Vector3(at.x, PLINTH, at.y)
	add_child(tray)
	return tray


## Silk-screened on the casing at `at`, in letters `height` tall: the
## machine voice (style bible §5.3).
func _print(text: String, at: Vector3, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = UiStyle.machine_font(700)
	label.pixel_size = 0.0004
	label.font_size = roundi(height / label.pixel_size)
	label.outline_size = 0
	label.modulate = Color(0.25, 0.22, 0.18)
	label.position = at
	add_child(label)
	return label


func _material(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	return material


func _part(part_size: Vector3, at: Vector3, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = part_size
	part.mesh = mesh
	part.position = at
	part.material_override = material
	parent.add_child(part)
	return part
