shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world_pos.xz;
	float a = sin(p.x*0.93+p.y*0.43+TIME*0.9);
	float b = sin(p.x*(-0.41)+p.y*1.52-TIME*1.15);
	float c = sin(p.x*3.2+p.y*2.65+TIME*1.8);
	float distance_to_camera = length(VERTEX);
	float detail = 1.0-smoothstep(35.0,150.0,distance_to_camera);
	NORMAL_MAP = normalize(vec3(0.16*a+0.10*c*detail,0.14*b+0.09*c*detail,1.0))*0.5+0.5;
	NORMAL_MAP_DEPTH = 0.8;
	ALBEDO = mix(vec3(0.025,0.12,0.16),vec3(0.047,0.20,0.23),0.5+0.5*a*b);
	METALLIC = 0.0;
	ROUGHNESS = mix(0.30,0.19,detail);
	SPECULAR = 0.6;
}
