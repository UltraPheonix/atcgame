// Shared by everything world/ draws on the ground: cloud shadows and the lighting model.
uniform sampler2D cloud_map : repeat_enable, filter_linear_mipmap;
uniform vec4 cloud_shadow = vec4(0.0, 0.0, 0.3, 0.0); // xy drift + sun slant (m), z cover, w strength
varying float v_sun; // share of direct light left under the clouds

float cloud_shade(vec2 xz) {
	float m = textureLod(cloud_map, (xz + cloud_shadow.xy) / 26000.0, 0.0).r; float th = 1.0 - cloud_shadow.z;
	return 1.0 - cloud_shadow.w * smoothstep(0.22, 0.72, clamp((m - th + 0.10) / 0.48, 0.0, 1.0));
}
