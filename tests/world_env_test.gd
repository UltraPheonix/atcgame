extends RefCounted
## World module: astronomy, light levels, weather blending and shader/asset loading.
func run() -> Array:
	var f := []
	for h in [0.0, 5.5, 6.2, 6.8, 7.5, 9.0, 13.0, 17.0, 18.2, 18.6, 19.0, 20.0, 23.0]:
		var d := WorldAtmos.sun(h); var alt := rad_to_deg(asin(d.y)); var az := Units.hdg_of(d); var m := WorldAtmos.moon(h)
		var z := WorldAtmos.scatter(Vector3(0, 1, 0), d, 1.2); var hz := WorldAtmos.scatter(Vector3(0, 0.04, -1).normalized(), d, 1.2); var t := WorldAtmos.transmittance(60, d.y, 1.2)
		print("%5.1fh sun alt %6.1f az %5.0f | moon alt %6.1f az %4.0f | T %.3v | zenith %.5v | north horizon %.5v" % [h, alt, az, rad_to_deg(asin(m.y)), Units.hdg_of(m), t, z, hz])
	var a := rad_to_deg(asin(WorldAtmos.sun(12.5).y))
	if absf(a - 38.4) > 0.5: f.append("noon altitude %.1f" % a)
	if absf(rad_to_deg(asin(WorldAtmos.sun(6.83).y))) > 1.0: f.append("sunrise is not at 6:50")
	if WorldAtmos.sun(9.0).x < 0.0: f.append("the morning sun must be in the east")
	return f
