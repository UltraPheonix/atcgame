class_name BossPlants
extends RefCounted
## Five simple, honest machines the older simulations do not have: fuel farm, gate power and bridges, baggage hall, fence, de-icing store. One line each, in the words of systems/machines.

var b: BossBrain
var power := 1.0                         ## ground power at the gates
var fence_hole := false
var fence_volts := 1.0
var bags_in := 40.0                      ## cases in the hall
var bags_done := 0
var farm_c := 41.0                       ## C, the pump that works
var fuel_kl := 640.0

func _init(brain: BossBrain) -> void: b = brain
func f() -> AirportField: return b.w.f
func step(dt: float) -> void:
	var a := f(); var flow := a.fuel_flow() if a != null else 1.0; var bf := a.bags_flow() if a != null else 1.0; var parked := Sim.aircraft.filter(func(x): return x.phase in [Aircraft.Phase.PARKED, Aircraft.Phase.ARRIVED]).size()
	var in_rate := parked * 0.16; var out: float = minf(bags_in / 60.0, 4.6 * bf) * 1.0; bags_in = maxf(0.0, bags_in + (in_rate - out) * dt * 0.2); bags_done += int(out * dt * 0.2)
	farm_c = lerpf(farm_c, 38.0 + (26.0 if flow < 0.9 and flow > 0.0 else 8.0) * minf(1.0, parked / 14.0), 1.0 - exp(-dt / 240.0))
	if a != null: fuel_kl = a.tank_l / 1000.0
	fence_volts = lerpf(fence_volts, 0.62 if fence_hole else 1.0, 1.0 - exp(-dt / 20.0))
## [state, text, level 0..1]
func state(id: String) -> Array:
	var a := f()
	match id:
		"fuel_farm":
			var fl := a.fuel_flow() if a != null else 1.0
			return ["bad", "All pumps are stopped", 0.0] if fl <= 0.0 else (["watch", "One pump works for two, %d degrees" % int(farm_c), fl] if fl < 0.9 else ["good", "%d thousand litres, both pumps run" % int(fuel_kl), clampf(fuel_kl / 900.0, 0.0, 1.0)])
		"bridges":
			var n := a.faults.keys().filter(func(x): return x.begins_with("bridge_")).size() if a != null else 0
			return ["good", "All bridges move", 1.0] if n == 0 else ["watch" if n < 3 else "bad", "%d %s stuck" % [n, "is" if n == 1 else "are"], 1.0 - n / 12.0]
		"ground_power": return ["good", "Every gate has power", 1.0] if power > 0.5 else ["bad", "Four gates have none", power]
		"baggage":
			var bf := a.bags_flow() if a != null else 1.0
			return ["good" if bf > 0.95 and bags_in < 160.0 else ("watch" if bf > 0.5 else "bad"), "%d cases in the hall%s" % [int(bags_in), "" if bf > 0.95 else ", %d of 3 belts run" % roundi(3.0 - (1.0 - bf) / 0.3)], clampf(1.0 - bags_in / 400.0, 0.0, 1.0)]
		"fence": return ["good", "Closed all the way round", fence_volts] if not fence_hole else ["bad", "A hole at the west side", fence_volts]
		"deice_store":
			var l: float = a.deicing.fluid_l if a != null else 18000.0; return ["good" if l > 7000.0 else ("watch" if l > 3000.0 else "bad"), "%d thousand litres, enough for %d planes" % [int(l / 1000.0), int(l / 390.0)], clampf(l / 18000.0, 0.0, 1.0)]
	return ["good", "", 1.0]
