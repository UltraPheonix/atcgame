class_name CardRacks
extends MachinePart
## The two cabinets in the server hall: every important job has two cards that share its work. One broken card only makes it slower, but the other one
## then does the work of two and gives up after some minutes. A spare is carried by hand: from the drawer in the hall, or from the workshop.

const JOBS := {"radar": "Radar tracking", "flight": "Flight data", "voice": "Voice switch", "display": "Display server"}
const LASTS := 330.0                     ## s until the second card gives up
const EASED := 2400.0

var cards := {}                          ## "radar_1" -> "ok" | "bad"
var eased := {}                          ## job -> s: does only the necessary, so the second card lives longer
var worn := {}                           ## job -> s with one card
var swaps := 0

func _init(works: TowerWorks) -> void:
	super(works)
	for j in JOBS: for n in [1, 2]: cards["%s_%d" % [j, n]] = "ok"

static func job(id: String) -> String: return id.get_slice("_", 0)
func good(j: String) -> int: return int(cards[j + "_1"] == "ok") + int(cards[j + "_2"] == "ok")
func bad() -> Array: return cards.keys().filter(func(c): return cards[c] == "bad")

func step(dt: float) -> void:
	for j in JOBS:
		var n := good(j)
		if n == 2: eased.erase(j); worn.erase(j)
		elif n == 1 and b.server_for(j) != "":
			worn[j] = worn.get(j, 0.0) + dt
			if worn[j] > (LASTS + EASED if eased.has(j) else LASTS):
				cards[j + ("_1" if cards[j + "_1"] == "ok" else "_2")] = "bad"; w.noise("breaker_trip", "racks"); say("The second card of %s has given up too." % String(JOBS[j]).to_lower(), "warn")
		if n == 0 and not b.no_cards.has(j): b.no_cards[j] = true; b.changed.emit("server")
		elif n > 0 and b.no_cards.has(j): b.no_cards.erase(j); b.changed.emit("server")
		if n == 1: b.strained[j] = 0.35 if eased.has(j) else 1.0
		else: b.strained.erase(j)

func ease_load() -> bool:
	var any := false
	for j in JOBS: if good(j) == 1 and not eased.has(j): eased[j] = true; any = true
	if any: say("The computers do only what is necessary. The other card can carry that for a long time.", "good"); w.noise("relay", "racks"); w.changed.emit("cards")
	else: say("No card is overloaded.", "info")
	return any
## A hand on a card: with a spare it goes in, without one there is only the look at its lamps.
func touch(id: String) -> void:
	if cards[id] == "ok": say("%s, card %s: green, it works.%s" % [JOBS[job(id)], id.right(1), " Keep the spare for a red one." if w.hand == "card" else ""], "info"); return
	if w.hand != "card": say("This card is broken. Bring a spare: from the drawer in the server hall, or from the workshop.", "warn"); return
	cards[id] = "ok"; swaps += 1; w.spend("racks"); w.noise("plug", "racks"); say("New card in %s. It copies the data and joins in." % String(JOBS[job(id)]).to_lower(), "good"); w.changed.emit("cards")
func lamp(id: String) -> String:
	if not b.live("rack_c"): return "off"
	return "red blink" if cards[id] == "bad" else ("amber" if good(job(id)) == 1 and not eased.has(job(id)) else "green")
func words(id: String) -> String:
	var n := "%s, card %s" % [JOBS[job(id)], id.right(1)]
	if cards[id] == "bad": return "%s is broken. %s" % [n, "Push the new one in" if w.hand == "card" else "Bring a spare card"]
	return "%s works%s" % [n, " for two and gets hot" if good(job(id)) == 1 else ""]

func well() -> void: for c in cards: cards[c] = "ok"

func status() -> Array:
	var gone := JOBS.keys().filter(func(j): return good(j) == 0); var one := JOBS.keys().filter(func(j): return good(j) == 1)
	if not b.live("rack_c"): return [line("cards", "Computer cards", "10", "Server hall", "off", "No electricity: the breaker \"Rack C\" is off.")]
	if not gone.is_empty(): return [line("cards", "Computer cards", "10", "Server hall", "fault", "Both cards of %s are broken." % String(JOBS[gone[0]]).to_lower(), "You lose: %s." % Building.JOB_LOSS[gone[0]], "Carry a spare card into the red slot, server hall, level 10.")]
	if not one.is_empty():
		var left := maxf(0.0, (LASTS + EASED if eased.has(one[0]) else LASTS) - worn.get(one[0], 0.0))
		return [line("cards", "Computer cards", "10", "Server hall", "warn", "A card of %s is broken. The other one works for two." % String(JOBS[one[0]]).to_lower(), "It lasts about %s, then you lose: %s." % [many(maxi(1, roundi(left / 60.0)), "more minute"), Building.JOB_LOSS[one[0]]], ("" if eased.has(one[0]) else "Press \"Ease the load\" on the remote board. ") + "Then carry a spare card into the red slot, server hall, level 10.")]
	return [line("cards", "Computer cards", "10", "Server hall", "ok", "All eight cards are green.")]

func can(_kind: String) -> bool: return bad().is_empty() and b.live("rack_c")
func begin(x: Dictionary) -> void:
	x.card = x.opts.get("card", cards.keys()[w.rng.randi() % cards.size()]); cards[x.card] = "bad"; w.noise("server_beep", "racks"); w.changed.emit("cards")
func ok(x: Dictionary) -> bool: return eased.has(job(x.card)) and good(job(x.card)) > 0 or over(x)
func over(x: Dictionary) -> bool: return good(job(x.card)) == 2
func repair(x: Dictionary) -> void:
	for n in ["_1", "_2"]: cards[job(x.card) + n] = "ok"
	w.changed.emit("cards")
func quick(_kind: String) -> bool: return ease_load()
