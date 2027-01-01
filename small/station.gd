class_name SmallStation
extends Node
## The one desk of the small tower. Everything belongs to one person: the planes, the truck, the phone, and the airport as a business on the laptop.
## It holds the airfield (small/field.gd) and the company (career/company.gd) and carries the money from one to the other.

static var it: SmallStation
var field := SmallField.new()
var co: Node                             ## Company
var running := true
var speed := 1.0
var battery := 0.61
var plugged := true
var charge := 0.38                       ## of the handheld radio
var checks := {"wind": true, "runway": true, "radio": false, "generator": false}
var letters_read := {}
var selected := ""                       ## who is chosen on the Tower computer
signal changed

func _init() -> void: name = "SmallStation"
func _enter_tree() -> void: it = self
func _exit_tree() -> void: if it == self: it = null

## An airport that has just got its tower: three large stands, runway lamps, a loan at the bank, and the first airline asks.
func begin(seed_no := 7, hour := 8.0) -> SmallStation:
	co = load("res://career/company.gd").new(); co.save_dir = "user://small_"; co.autosave = false; co.set_process(false); add_child(co); co.new_game(1, {"seed": seed_no})
	co.s.stage = 2; co.s.projects_done = ["runway_lights", "apron_regional", "small_tower"]; co.s.reputation = 30.0; co.s.guide.on = false; co.s.cash = 3640; co.s.today = []
	co.equipment.install("lights", 1); co.equipment.install("generator", 1); var c := {"radio": 38.0, "lights": 82.0, "weather": 71.0, "generator": 55.0, "display": 64.0, "phones": 94.0}
	for k: String in c: co.s.equipment[k].condition = c[k]
	co.bank.borrow(2600, 20, "tower"); co.s.today = []; co._morning(); if co.s.offers.is_empty(): co.contracts.add_offer("harborlink")
	var o: Dictionary = co.calendar.outlook(1)[0]; field.wx.temp = float(o.temp_c) - 1.0; field.open(seed_no, hour); field.earned.connect(func(amount: int, text: String, kind: String) -> void: co.ledger.book(amount, kind, text, SmallField.clock(field.t)); changed.emit())
	field.happened.connect(_trouble); return self

func _trouble(what: String, text: String) -> void:
	if what == "close": co.ledger.book(-72, "fine", text, SmallField.clock(field.t)); changed.emit()
func _process(d: float) -> void: if running and Game.state != Game.State.PAUSED: field.step(minf(d, 0.25) * speed)
static func here() -> SmallStation: return it
