class_name CardSorter
extends StaticBody3D
## The card sorter (Tools "sorter"): a desk-top machine in the look of a
## 90s money counter, in beige-box plastic with a green readout. It's
## fixed on the work table by the shipping corner (INSTALL_TABLE) and takes
## the table over: the machine at the back, its two pockets in front of
## it, the surplus chute's shipping box at its side, and room in front for
## an open binder.
##
## Its one rule: the first copy you don't have goes to TO FILE, everything
## else goes to TO SELL. Click it with cards in hand and the whole hand goes
## into the hopper. It reads them one at a time (cards_per_second()) into
## two pockets, trays just like the Sorting Tray, named for what you do
## with them next: To File (`needed_tray`: a card the collection still
## needs, and not already in the pocket) and To Sell (`surplus_tray`:
## everything else). With empty hands, click a pocket to take a hand of
## cards off its stack; with the Sorting Tray in hand, click To Sell to tip
## its stack onto the tray. Nothing is ever filed for you.
##
## Aiming at it, the prompt plate says what each part is and what a click
## does (body_prompt, pocket_prompt).
##
## It stops, its readout blinking amber, when the next card has nowhere to
## go: STOP_FILE_FULL or STOP_SELL_FULL (POCKET cards each). With the Sell
## Chute ("surplus_chute"), duplicates are sold through Sales.sell into the
## shipping box set at the chute (dock_pose()) while that box has room,
## and only then into the pocket. With the Mk II ("sorter_mk2") it runs
## twice as fast, keeps To File in collector-number order, and holds one
## set at a time: a card of another set than the one in To File stops it
## (STOP_NEXT_SET) until the To File stack is taken out.
##
## Its origin is the middle of the table top; the machine's front faces
## local +z, toward the door.

## Sells a surplus card down the chute: copy `id`, for `cents`.
signal card_sold(id: int, cents: int)

## The work table it's fixed on (StoreBuilder.TABLE_CENTERS), and its turn:
## front toward the door on the right-hand wall.
const INSTALL_TABLE := 3
const INSTALL_YAW := PI / 2
## The machine: outside size and its centre on the table (x, z).
const BODY := Vector3(0.45, 0.24, 0.32)
const BODY_AT := Vector2(0.05, -0.25)
## The card hopper on top: outside size, wall thickness.
const HOPPER := Vector3(0.2, 0.14, 0.18)
const HOPPER_WALL := 0.006
## The pockets' centres (x, z), Needed then Surplus (the chute's side):
## short upright trays just in front of the body.
const NEEDED_AT := Vector2(0.15, -0.05)
const SURPLUS_AT := Vector2(-0.05, -0.05)
## How high the pockets' names are printed on the front, above the cards,
## and how tall their letters are: read from the table's edge.
const POCKET_LABEL_Y := 0.117
const POCKET_LABEL_HEIGHT := 0.024
## What's printed over each pocket, and what the readout says at a stop:
## what's full, then what to do about it.
const FILE_NAME := "TO FILE"
const SELL_NAME := "TO SELL"
const STOP_FILE_FULL := "TO FILE FULL\nTAKE STACK"
const STOP_SELL_FULL := "TO SELL FULL\nEMPTY IT"
const STOP_NEXT_SET := "NEXT SET: %s\nTAKE TO FILE"
## Where the chute's shipping box stands (x, z), and how near a box must
## be put down to snap into place there.
const DOCK_AT := Vector2(-0.43, -0.25)
const DOCK_SNAP := 0.3
## Cards a pocket holds before the machine stops.
const POCKET := 100
## How fast it reads cards, and the Mk II's speed-up (to tune in playtests).
## Close to dropping cards on the Sorting Tray by hand (ten a second), so
## the machine never looks slower than the hands it replaces.
const CARDS_PER_SECOND := 8.0
const MK2_SPEEDUP := 2.0
## A card in the hopper adds this much to the stack there.
const CARD_STACK := 0.0004
const PLASTIC := Color(0.83, 0.79, 0.69)
const PLASTIC_DARK := Color(0.66, 0.62, 0.53)
const READOUT := Color(0.35, 1.0, 0.45)
const READOUT_STOPPED := Color(1.0, 0.68, 0.18)
const BLINK := 0.5
## Fewest seconds between two sale chimes from the chute.
const CHIME_GAP := 0.8

## Cards fed in and not yet read, the next one first.
var queue: Array[int] = []
var needed_tray: SortingTray
var surplus_tray: SortingTray
## Whether the collection still needs copy `id` (Hands.collection_needs).
var needs: Callable = func(_id: int) -> bool: return false
## Why it's stopped ("" while it can go on): the readout's message.
var stop_reason := ""

var _clock := 0.0
var _blink := 0.0
var _last_chime := -INF
var _readout: Label3D
var _hopper_stack: MeshInstance3D
var _window_card: MeshInstance3D
var _chute: Node3D
var _mk2_badge: Label3D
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
	box.size = Vector3(BODY.x, BODY.y + HOPPER.y, BODY.z)
	shape.shape = box
	shape.position = Vector3(BODY_AT.x, box.size.y / 2, BODY_AT.y)
	add_child(shape)
	_build_body()
	_build_hopper()
	_build_front()
	needed_tray = _pocket("NeededPocket", NEEDED_AT)
	surplus_tray = _pocket("SurplusPocket", SURPLUS_AT)
	_build_chute()
	refresh()


## Shows the upgrades owned (the chute, the Mk II badge).
func refresh() -> void:
	_chute.visible = has_chute()
	_mk2_badge.visible = is_mk2()
	_refresh_hopper()
	_show_readout()


func has_chute() -> bool:
	return Progression.has_tool("surplus_chute")


func is_mk2() -> bool:
	return Progression.has_tool("sorter_mk2")


func cards_per_second() -> float:
	return CARDS_PER_SECOND * (MK2_SPEEDUP if is_mk2() else 1.0)


## The prompt while you aim at the machine itself, holding `in_hand` cards:
## its name, what it's doing (or its rule, when idle), and what `click`
## (the button's name) does.
func body_prompt(in_hand: int, click: String) -> String:
	var lines := PackedStringArray(["Card Sorter%s" % (" Mk II" if is_mk2() else "")])
	if stop_reason != "":
		lines[0] += ": Stopped"
		lines.append(stop_advice())
	elif not queue.is_empty():
		lines.append("%d left to sort" % queue.size())
	else:
		lines.append("New cards go to To File, duplicates to To Sell")
	if in_hand > 0:
		lines.append("%s: Sort %d %s" % [click.capitalize(), in_hand, "Card" if in_hand == 1 else "Cards"])
	return "\n".join(lines)


## The prompt while you aim at one of its pockets: how many cards are in
## it (To File: of which sets; To Sell: for how much), what they're for,
## and what `click` does: take up to `hand_room` cards with empty hands, or
## tip To Sell into the Sorting Tray in hand (`tray_room` cards of room,
## -1 with no tray in hand).
func pocket_prompt(tray: SortingTray, click: String, hand_room: int, tray_room := -1) -> String:
	var count := tray.cards.size()
	var cards := "%d %s" % [count, "card" if count == 1 else "cards"]
	var lines := PackedStringArray()
	if tray == needed_tray:
		lines.append("To File: %s" % cards)
		lines.append("New cards for your binders")
		if count > 0:
			lines.append(_set_counts(tray.cards))
	else:
		var cents := 0
		for id in tray.cards:
			cents += Prices.sale_cents(Collection.card(id))
		lines.append("To Sell: %s%s" % [cards, " · %s" % Progression.money_text(cents) if count > 0 else ""])
		lines.append("Duplicates")
	if count == 0:
		pass
	elif tray_room >= 0:
		if tray == surplus_tray and tray_room > 0:
			lines.append("%s: Tip into Tray" % click.capitalize())
	elif hand_room > 0:
		lines.append("%s: Take%s" % [click.capitalize(), " %d" % hand_room if count > hand_room else ""])
	return "\n".join(lines)


## What to do about the stop, in plain words, for the prompt.
func stop_advice() -> String:
	if stop_reason == STOP_FILE_FULL:
		return "To File is full. Take the stack to carry on."
	if stop_reason == STOP_SELL_FULL:
		return "To Sell is full. Empty it to carry on."
	if stop_reason != "":
		return "The next card is from another set. Take the To File stack to carry on."
	return ""


## How many of `ids` are of each set, by code, in the order they first come
## up from the top of the stack: "KTK 14 · FRF 9".
func _set_counts(ids: Array[int]) -> String:
	var counts := {}
	for at in range(ids.size() - 1, -1, -1):
		var code: String = Collection.card(ids[at]).set_code
		counts[code] = int(counts.get(code, 0)) + 1
	var parts := PackedStringArray()
	for code: String in counts:
		parts.append("%s %d" % [code, counts[code]])
	return " · ".join(parts)


## Cards go into the hopper, after those already waiting.
func feed(ids: Array[int]) -> void:
	queue.append_array(ids)
	_refresh_hopper()
	_show_readout()


## Where a fed card drops in (global): just over the hopper.
func hopper_pose() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.RIGHT, -PI / 2),
		Vector3(BODY_AT.x, BODY.y + HOPPER.y + 0.03, BODY_AT.y - 0.01))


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


## Whether copy `id` goes to Needed: still needed, and no copy of its card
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
	if is_mk2() and not needed_tray.cards.is_empty() \
			and Collection.card(id).set_code != Collection.card(needed_tray.cards[0]).set_code:
		return STOP_NEXT_SET % Collection.card(id).set_code
	if goes_to_needed(id):
		return STOP_FILE_FULL if needed_tray.cards.size() >= POCKET else ""
	if docked_box() != null and docked_box().has_room():
		return ""
	return STOP_SELL_FULL if surplus_tray.cards.size() >= POCKET else ""


## Reads the next card into its pocket (or down the chute). Returns whether
## one was read; if not, stop_reason says why.
func sort_next() -> bool:
	if queue.is_empty():
		return false
	var id: int = queue[0]
	stop_reason = blocker(id)
	if stop_reason != "":
		_show_readout()
		return false
	queue.pop_front()
	CardView.apply(_window_card.material_override, id)
	_window_card.visible = true
	if goes_to_needed(id):
		var cards: Array[int] = needed_tray.cards.duplicate()
		var at := cards.size()
		if is_mk2():
			# Kept highest number at the bottom, so the lowest is on top.
			var number := Collection.card(id).collector_number
			at = 0
			while at < cards.size() and Collection.card(cards[at]).collector_number > number:
				at += 1
		cards.insert(at, id)
		needed_tray.set_cards(cards)
	else:
		var box := docked_box()
		if box != null and box.has_room():
			var cents := Sales.sell(id)
			box.add_card(id)
			card_sold.emit(id, cents)
			var now := Time.get_ticks_msec() / 1000.0
			if now - _last_chime >= CHIME_GAP:
				_last_chime = now
				FeedbackSounds.play(get_parent(), box.global_position, FeedbackSounds.Kind.CARD_SOLD)
		else:
			surplus_tray.add(id)
	_refresh_hopper()
	_show_readout()
	return true


## The To File stack, top card first, as it comes into hand (Mk II: in
## collector-number order), or only its top `count` cards.
func take_needed(count := -1) -> Array[int]:
	return _take(needed_tray, count)


## The Surplus stack, the same way, or only its front `count` cards.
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
		# It starts again once what stopped it is out of the way.
		if not queue.is_empty() and blocker(queue[0]) == "":
			stop_reason = ""
			_show_readout()
		return
	if queue.is_empty():
		_clock = 0.0
		return
	_clock += delta
	var step := 1.0 / cards_per_second()
	while _clock >= step and stop_reason == "" and not queue.is_empty():
		_clock -= step
		sort_next()


func _show_readout() -> void:
	if _readout == null:
		return
	if stop_reason != "":
		_readout.text = stop_reason
		return
	_readout.modulate = READOUT
	if queue.is_empty():
		# Cards waiting to be filed are the news once it's done.
		var waiting := needed_tray.cards.size() if needed_tray != null else 0
		_readout.text = "READY" if waiting == 0 else "DONE\n%03d %s" % [waiting, FILE_NAME]
		_window_card.visible = false
	else:
		_readout.text = "SORTING  %03d" % queue.size()


func _refresh_hopper() -> void:
	var height := minf(queue.size() * CARD_STACK, HOPPER.y - 0.01)
	_hopper_stack.visible = not queue.is_empty()
	_hopper_stack.scale.y = maxf(height, 0.0001)
	_hopper_stack.position.y = BODY.y + HOPPER_WALL + height / 2


## The case: a beige box with a darker base band and a sloped front panel.
func _build_body() -> void:
	_part(Vector3(BODY.x, BODY.y - 0.03, BODY.z), Vector3(BODY_AT.x, 0.03 + (BODY.y - 0.03) / 2, BODY_AT.y), _plastic)
	_part(Vector3(BODY.x + 0.01, 0.03, BODY.z + 0.01), Vector3(BODY_AT.x, 0.015, BODY_AT.y), _dark)
	# Vents along the sides.
	for side in [-1.0, 1.0]:
		for i in 5:
			_part(Vector3(0.002, 0.008, BODY.z * 0.5), Vector3(BODY_AT.x + side * (BODY.x / 2 + 0.001), 0.08 + i * 0.02, BODY_AT.y), _dark)


## The hopper on top: an open bin cards drop into, with the fed stack
## showing inside.
func _build_hopper() -> void:
	var at := Vector3(BODY_AT.x, BODY.y, BODY_AT.y - 0.01)
	_part(Vector3(HOPPER.x, HOPPER_WALL, HOPPER.z), at + Vector3(0, HOPPER_WALL / 2, 0), _dark)
	for side in [-1.0, 1.0]:
		_part(Vector3(HOPPER.x, HOPPER.y, HOPPER_WALL), at + Vector3(0, HOPPER.y / 2, side * (HOPPER.z - HOPPER_WALL) / 2), _plastic)
		_part(Vector3(HOPPER_WALL, HOPPER.y, HOPPER.z), at + Vector3(side * (HOPPER.x - HOPPER_WALL) / 2, HOPPER.y / 2, 0), _plastic)
	_hopper_stack = MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(PileWorld.CARD_SIZE.x, 1.0, PileWorld.CARD_SIZE.y)
	_hopper_stack.mesh = block
	_hopper_stack.material_override = _material(Color(0.9, 0.9, 0.88), 0.8)
	_hopper_stack.position = Vector3(at.x, 0, at.z)
	add_child(_hopper_stack)


## The front: the green readout, the reading window with the card being
## read, the pocket labels and the Mk II badge.
func _build_front() -> void:
	var front := BODY_AT.y + BODY.z / 2
	var screen := _part(Vector3(0.2, 0.05, 0.004), Vector3(BODY_AT.x + 0.08, 0.19, front + 0.002), _material(Color(0.04, 0.06, 0.05), 0.3))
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
	_readout.position = Vector3(BODY_AT.x + 0.08, 0.19, front + 0.0045)
	add_child(_readout)
	# The reading window: a dark slot with the card showing through it.
	_part(Vector3(0.1, 0.07, 0.003), Vector3(BODY_AT.x - 0.12, 0.17, front + 0.0015), _material(Color(0.08, 0.08, 0.09), 0.2))
	_window_card = MeshInstance3D.new()
	_window_card.name = "WindowCard"
	var quad := QuadMesh.new()
	quad.size = PileWorld.CARD_SIZE * 0.85
	_window_card.mesh = quad
	_window_card.basis = Basis(Vector3.FORWARD, PI / 2) # On its side, read as it passes.
	_window_card.position = Vector3(BODY_AT.x - 0.12, 0.17, front + 0.0035)
	_window_card.scale = Vector3(0.75, 0.75, 1)
	var face := ShaderMaterial.new()
	face.shader = preload("res://shaders/binder_card.gdshader")
	_window_card.material_override = face
	_window_card.visible = false
	add_child(_window_card)
	for pocket in [[NEEDED_AT, FILE_NAME, "FileLabel"], [SURPLUS_AT, SELL_NAME, "SellLabel"]]:
		var label := _print(pocket[1], Vector3(pocket[0].x, POCKET_LABEL_Y, front + 0.002))
		label.name = pocket[2]
		label.font_size = roundi(POCKET_LABEL_HEIGHT / label.pixel_size)
	_mk2_badge = _print("MK II", Vector3(BODY_AT.x - 0.17, 0.215, front + 0.002))
	_mk2_badge.name = "Mk2Badge"
	_print("CARD SORTER", Vector3(BODY_AT.x - 0.1, 0.225, front + 0.002)).font_size = 18


## The chute: a beige slide out of the left side down into the box at the dock.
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
## in front of the machine.
func _pocket(pocket_name: String, at: Vector2) -> SortingTray:
	var tray := SortingTray.new()
	tray.build([], POCKET)
	tray.name = pocket_name
	tray.set_meta("sorter_pocket", true)
	tray.position = Vector3(at.x, 0, at.y)
	add_child(tray)
	return tray


func _print(text: String, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	# Silk-screened on the casing: the machine voice (style bible §5.3).
	label.font = UiStyle.machine_font(700)
	label.font_size = 22
	label.outline_size = 0
	label.pixel_size = 0.0004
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
