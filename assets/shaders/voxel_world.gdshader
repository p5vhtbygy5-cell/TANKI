shader_type spatial;
render_mode cull_back;

uniform vec4 albedo : source_color = vec4(0.7, 0.7, 0.7, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float tex_weight = 0.0;
uniform float tex_world = 3.0;
uniform float tile_size = 1.0;
uniform vec2 atlas_resolution = vec2(512.0, 448.0);
uniform vec2 atlas_plate_size = vec2(64.0, 64.0);
uniform float mortar : hint_range(0.0, 0.25) = 0.04;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
// 0 brick, 1 stone, 2 steel, 3 bush, 4 floor, 5 rubble
uniform int style = 0;
uniform vec4 sway_tanks[6];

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
	if (style == 3) {
		vec2 push = vec2(0.0);
		for (int i = 0; i < 6; i++) {
			vec2 away = world_position.xz - sway_tanks[i].xz;
			float distance_to_tank = length(away);
			float influence = (1.0 - smoothstep(0.6, 3.2, distance_to_tank)) * sway_tanks[i].w;
			float phase = TIME * 9.0 + hash13(vec3(sway_tanks[i].xz, float(i))) * 6.28318;
			push += normalize(away + vec2(0.001)) * sin(phase) * influence * 0.08;
		}
		if (length(push) > 0.08) {
			push = normalize(push) * 0.08;
		}
		VERTEX.xz += push;
	}
}

void fragment() {
	float shade = COLOR.r;
	vec3 color = albedo.rgb;
	if (style == 4) {
		color = vec3(0.15, 0.145, 0.135);
		vec2 grid = abs(fract(world_position.xz) - 0.5);
		float line = step(0.485, max(grid.x, grid.y));
		color = mix(color, vec3(0.2, 0.19, 0.175), line * 0.45);
	} else if (style == 0 || style == 1 || style == 2) {
		vec3 voxel = floor(world_position * 4.0);
		float variant_hash = hash13(voxel + vec3(float(style) * 29.0, 7.0, 13.0));
		float variant = floor(variant_hash * 6.0);
		if (style == 1) {
			float calm_pick = floor(variant_hash * 4.0);
			variant = calm_pick < 0.5 ? 0.0 : (calm_pick < 1.5 ? 3.0 : (calm_pick < 2.5 ? 4.0 : 5.0));
		}
		if (world_normal.y > 0.6) {
			variant = 6.0 + floor(variant_hash * 2.0);
		}
		vec2 local_uv = fract(UV * 4.0);
		vec2 atlas_pixel = vec2(variant, float(style)) * atlas_plate_size + vec2(1.0) + local_uv * (atlas_plate_size - vec2(2.0));
		color = texture(albedo_tex, atlas_pixel / atlas_resolution).rgb;
		color *= 0.9 + hash13(voxel + vec3(47.0, 23.0, float(style))) * 0.18;
	} else if (tex_weight > 0.5) {
		vec3 weight = abs(world_normal);
		weight = max(weight, vec3(0.001));
		weight /= weight.x + weight.y + weight.z;
		vec3 cx = texture(albedo_tex, world_position.zy / tex_world).rgb;
		vec3 cy = texture(albedo_tex, world_position.xz / tex_world).rgb;
		vec3 cz = texture(albedo_tex, world_position.xy / tex_world).rgb;
		color = cx * weight.x + cy * weight.y + cz * weight.z;
		vec3 edge = min(fract(world_position / tile_size), 1.0 - fract(world_position / tile_size));
		float seam = 1.0;
		if (abs(world_normal.x) < 0.6) {
			seam = min(seam, edge.x);
		}
		if (abs(world_normal.y) < 0.6) {
			seam = min(seam, edge.y);
		}
		if (abs(world_normal.z) < 0.6) {
			seam = min(seam, edge.z);
		}
		color *= mix(vec3(0.62), vec3(1.0), smoothstep(0.0, max(mortar, 0.001), seam));
	} else if (style == 8) {
		color = mix(vec3(0.55, 0.32, 0.08), vec3(0.9, 0.7, 0.22), hash13(floor(world_position)));
	}
	if (style == 3) {
		vec3 edge = min(fract(world_position / tile_size), 1.0 - fract(world_position / tile_size));
		float rim = 1.0;
		if (abs(world_normal.x) < 0.6) rim = min(rim, edge.x);
		if (abs(world_normal.y) < 0.6) rim = min(rim, edge.y);
		if (abs(world_normal.z) < 0.6) rim = min(rim, edge.z);
		color *= mix(0.64, 1.0, smoothstep(0.025, 0.12, rim));
	}
	color *= shade;
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
