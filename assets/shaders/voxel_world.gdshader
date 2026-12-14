shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform float tile_size = 1.0;
uniform float mortar : hint_range(0.0, 0.25) = 0.09;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
// 0 brick, 1 stone, 2 steel, 3 bush, 4 floor, 5 rubble
uniform int style = 0;

varying vec3 world_position;
varying vec3 world_normal;

float hash13(vec3 p) {
	vec3 q = fract(p * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float shade = COLOR.r;
	vec3 cell = floor(world_position / tile_size);
	float vary = hash13(cell);
	vec3 color = albedo.rgb * shade;
	color *= mix(0.86, 1.08, vary);

	vec3 sample_pos = world_position;
	if (style == 1) {
		float warp = (hash13(cell + vec3(4.0, 1.0, 9.0)) - 0.5) * tile_size * 0.28;
		sample_pos.x += warp;
		sample_pos.z += hash13(cell.zyx) * tile_size * 0.12;
		color *= mix(0.78, 1.12, hash13(cell + vec3(2.0, 7.0, 1.0)));
	} else if (style == 3) {
		color = mix(color, vec3(0.12, 0.38, 0.08), 0.25);
		color *= mix(0.7, 1.25, hash13(cell + vec3(8.0, 3.0, 5.0)));
	} else if (style == 4) {
		color *= mix(0.92, 1.05, vary);
	} else if (style == 6) {
		color = mix(vec3(0.12, 0.32, 0.55), vec3(0.35, 0.62, 0.78), vary);
	} else if (style == 7) {
		color = mix(vec3(0.7, 0.84, 0.92), vec3(0.9, 0.96, 1.0), vary);
	} else if (style == 8) {
		color = mix(vec3(0.55, 0.32, 0.08), vec3(0.9, 0.7, 0.22), vary);
	}

	vec3 edge = min(fract(sample_pos / tile_size), 1.0 - fract(sample_pos / tile_size));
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
	float bevel = smoothstep(0.0, mortar * 1.7, line);
	vec3 groove = vec3(0.28);
	if (style == 1) {
		groove = vec3(0.32, 0.31, 0.28);
	} else if (style == 2) {
		groove = vec3(0.2, 0.22, 0.24);
	} else if (style == 3) {
		groove = vec3(0.1, 0.22, 0.06);
	}
	color *= mix(groove, vec3(1.0), bevel);

	if (style == 2) {
		vec3 local = fract(world_position / tile_size);
		vec2 rivet_a = local.xy;
		vec2 rivet_b = local.xz;
		if (abs(world_normal.y) > 0.6) {
			rivet_a = local.xz;
			rivet_b = local.xz;
		} else if (abs(world_normal.x) > 0.6) {
			rivet_a = local.zy;
		}
		float rivet = min(length(rivet_a - vec2(0.18)), length(rivet_b - vec2(0.82)));
		color *= mix(vec3(0.55), vec3(1.0), smoothstep(0.0, 0.07, rivet));
	}

	if (style == 0) {
		color = mix(color, vec3(0.55, 0.16, 0.08), 0.08 * (1.0 - bevel));
	}

	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
