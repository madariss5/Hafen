shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform vec4 stripe_color : source_color = vec4(0.06,0.07,0.08,1.0);
uniform int pattern = 1;
varying vec3 model_pos;
varying vec3 model_normal;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	VERTEX += NORMAL * 0.0012;
}

void fragment() {
	float x = model_pos.x;
	float width = 0.095;
	float mask = 0.0;
	if (pattern == 1) {
		mask = 1.0 - smoothstep(width - 0.003, width, abs(abs(x) - 0.165));
	} else if (pattern == 2) {
		mask = 1.0 - smoothstep(0.115, 0.12, abs(x - 0.32));
	} else {
		mask = 1.0 - smoothstep(0.17, 0.175, abs(x));
	}
	if (mask < 0.01 || model_normal.y < 0.25) { discard; }
	ALBEDO = stripe_color.rgb;
	ROUGHNESS = 0.38;
	METALLIC = 0.08;
	ALPHA = mask;
}
