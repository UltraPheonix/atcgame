shader_type canvas_item;
// Field stop of the binoculars: two overlapping circles with a soft edge, a slight falloff inside.
uniform float k = 1.0;
uniform float aspect = 1.78;
uniform vec2 shift = vec2(0.0);
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) - shift;
	float d = min(length(p - vec2(0.17, 0.0)), length(p + vec2(0.17, 0.0)));
	float edge = smoothstep(0.455, 0.487, d);
	float fall = smoothstep(0.24, 0.47, d) * 0.38;
	COLOR = vec4(mix(vec3(0.0), vec3(0.012, 0.014, 0.018), smoothstep(0.49, 0.62, d)), clamp(max(edge, fall), 0.0, 1.0) * smoothstep(0.0, 0.45, k));
}
