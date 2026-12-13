shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform float tile_size = 0.5;
uniform float mortar : hint_range(0.0, 0.25) = 0.075;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float shade = COLOR.r;
	vec3 color = albedo.rgb * shade;
	vec3 edge = min(fract(world_position / tile_size), 1.0 - fract(world_position / tile_size));
	float line = 1.0;
	if (abs(world_normal.x) < 0.6) {
		line = min(line, edge.x);
	}
	if (abs(world_normal.y) < 0.6) {
		line = min(line, edge.y);
	}
	if (abs(world_normal.z) < 0.6) {
		line = min(line, edge.z);
	}
	float mortar_mask = smoothstep(0.0, mortar, line);
	color *= mix(vec3(0.42), vec3(1.0), mortar_mask);
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
