class_name FirmGuide
extends RefCounted
## The first days at the big airport: Grace says one thing when it is time for it, and never the same again. Nothing waits for it and nothing stops for it: whoever knows the way just goes on.
## Each of them: id, when (may it be said now), the sentence. They come in any order, with a pause between two of them. What has been said stands in co.s.told and goes into the file.

const PAUSE := 22.0                       ## s between two of them
var firm: Firm
var _quiet := 0.0
var _t := 0.0
func _init(f: Firm) -> void: firm = f

func tick(d: float) -> void:
	_t += d; _quiet -= d; var b := BossMode.brain; if b == null or _quiet > 0.0 or _t < 7.0: return
	var told: Array = firm.co.s.get_or_add("told", []); if told.size() >= 9: return
	for q: Array in _all():
		if q[0] in told or not q[1]: continue
		told.append(q[0]); _quiet = PAUSE; b.say("liaison", q[2], "phone"); Bus.toast.emit(q[3], "info"); return

func _near() -> bool: return is_instance_valid(Game.player) and is_instance_valid(Game.tower) and People.level_of(Game.tower.to_local(Game.player.global_position)) == &"7"
func _all() -> Array:
	var co: Node = firm.co; var s: Dictionary = co.s; var n: int = s.bay.get("moves", []).size(); var mine: bool = not s.staff.is_empty(); var ledger := preload("res://career/ledger.gd"); var first: String = str(s.staff[0].name).get_slice(" ", 0) if mine else ""
	var goal := Places.goal(co)
	return [
		["hello", true, "Good morning, and welcome to the big tower. It's Grace. Bay Center works your four desks from far away, so planes can come right now.", "Bay Center works all four desks. That is slow, and costs %s a plane" % ledger.money(Places.REGION_PLANE)],
		["office", s.told.has("hello") and not mine, ("Your office is next door. You find people there who are looking for work." if _near() else "Your office is on floor seven. Take the lift. You find people there who are looking for work."), "Your office is on floor 7: money, people, and what you can build"],
		["paid", n > 0, "There's your first money. They pay when they land, and again when they leave. On time, they pay more.", "On time pays %d%% more" % roundi(Places.QUICK * 100.0)],
		["hired", mine, "Good choice. %s goes straight to the desk." % first, "%s works a desk now. Press a name under a desk to change it" % first],
		["desk", firm.desk != "", "The desk is yours now. When you walk away, they take it back.", "Problems ring you here. %s picks up the telephone" % Controls.label("phone")],
		["build", mine and n > 4 and s.projects_active.is_empty() and s.projects_done.size() <= Places.Projects.BAY_START.size(), "Most of this airport is still closed. On the big screen in your office you can open more of it.", "Floor 7: the large screen shows what you can open, and what it costs"],
		["manager", mine and n > 14 and s.manager.who == "", "You can't be at a desk and at the boss table at the same time. You could pay somebody to look after the table.", "Floor 7, Your people: a manager for the boss table"],
		["bed", Sim.hour >= 20.0 and firm.why_awake() == "", "It's getting late. Your bed is on floor seven, beside the office. They go on without you.", "Go to bed on floor 7: that closes the books of the day"],
		["goal", goal.done, "You have everything they ask for the massive tower. Nobody in this country has done that before.", "The massive tower comes with a later version of the game. Your money waits for it"]]
