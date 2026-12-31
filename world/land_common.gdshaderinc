// Shared by everything world/ draws on the ground: cloud shadows and the lighting model.
uniform sampler2D cloud_map : repeat_enable, filter_linear_mipmap;
uniform vec4 cloud_shadow = vec4(0.0, 0.0, 0.3, 0.0); // xy drift + sun slant (m), z cover, w strength
varying float v_sun; // share of direct light left under the clouds

float cloud_shade(vec2 xz) {
	if (cloud_shadow.w <= 0.0) return 1.0;
	vec4 m = textureLod(cloud_map, (xz + cloud_shadow.xy) / 26000.0, 1.0); vec2 g = smoothstep(vec2(0.0), vec2(0.16), vec2(cloud_shadow.z * 1.95) - m.ga);
	return 1.0 - cloud_shadow.w * smoothstep(25.0, 330.0, max(m.r * 1900.0 * g.x, m.b * 700.0 * g.y));
}
