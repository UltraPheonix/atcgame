// Fog and drizzle at night are not one flat colour: near the lit apron the air itself shines. Added light along the way from the eye to a point.
// g_murk: rgb = brightness of the air right above the apron, a = extinction 1/m. The apron counts as a strip of light 1900 m long.
global uniform vec4 g_murk;
const float MURK_FAR = 0.42;   // share of it that is already in the engine's fog colour (world.gd adds the same), so that hills in the fog do not stand out against the sky
float murk_near(vec3 q) { vec3 d = vec3(max(abs(q.x) - 950.0, 0.0), q.y - 12.0, q.z - 6.0); float r2 = dot(d, d); return 8100.0 / (8100.0 + r2) * exp(-0.5 * g_murk.a * sqrt(r2)); }
vec3 murk_dir(vec3 cam, vec3 dir, float len) {
	float k = 1.0 - exp(-g_murk.a * len); float s = 0.0;
	for (int i = 0; i < 4; i++) { float t = -log(1.0 - (float(i) + 0.5) * 0.25 * k) / max(g_murk.a, 1e-6); s += murk_near(cam + dir * t); }
	return g_murk.rgb * (k * s * 0.25);
}
// For EMISSION: the engine lays its own fog over the result, so ask for that much more.
vec3 murk(vec3 p, vec3 cam) {
	if (g_murk.r < 0.0004) return vec3(0.0);
	vec3 d = p - cam; float l = max(length(d), 0.5); float t = exp(-g_murk.a * l); return (murk_dir(cam, d / l, l) - g_murk.rgb * MURK_FAR * (1.0 - t)) * smoothstep(0.02, 0.10, t) / max(t, 0.02);
}
