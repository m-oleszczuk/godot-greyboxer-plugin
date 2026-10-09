shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// World-aligned or local-space procedural prototype grid shader
uniform bool world_triplanar = true;
uniform float grid_scale = 1.0; // 1.0 = 1 meter major grid
uniform float sub_divisions = 4.0; // 4 = 0.25m minor lines
uniform vec4 base_color : source_color = vec4(0.85, 0.45, 0.15, 1.0); // Iconic Prototyping Orange
uniform vec4 grid_color : source_color = vec4(1.0, 1.0, 1.0, 0.85);
uniform vec4 sub_grid_color : source_color = vec4(1.0, 1.0, 1.0, 0.25);
uniform float line_thickness : hint_range(0.005, 0.1) = 0.02;
uniform float sub_line_thickness : hint_range(0.002, 0.05) = 0.01;
uniform float checker_contrast : hint_range(0.0, 0.5) = 0.06;
uniform float roughness : hint_range(0.0, 1.0) = 0.65;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Computes anti-aliased grid line factor using fwidth
float get_grid_lines(vec2 uv, float thickness) {
	vec2 wrapped = abs(fract(uv - 0.5) - 0.5);
	vec2 deriv = fwidth(uv);
	vec2 a_line = smoothstep(thickness * 0.5 + deriv, thickness * 0.5 - deriv, wrapped);
	return max(a_line.x, a_line.y);
}

// Sample grid pattern at 2D coordinates
vec4 sample_grid_pattern(vec2 uv) {
	// Major grid
	float major_line = get_grid_lines(uv, line_thickness);
	
	// Minor sub-grid
	float minor_line = get_grid_lines(uv * sub_divisions, sub_line_thickness);
	
	// Checkerboard pattern
	vec2 c_pos = floor(uv);
	float checker = mod(c_pos.x + c_pos.y, 2.0);
	vec3 color = mix(base_color.rgb, base_color.rgb * (1.0 - checker_contrast), checker);
	
	// Composite sub-grid then major grid
	color = mix(color, sub_grid_color.rgb, minor_line * sub_grid_color.a);
	color = mix(color, grid_color.rgb, major_line * grid_color.a);
	
	return vec4(color, 1.0);
}

void fragment() {
	vec4 final_color;
	
	if (world_triplanar) {
		// Triplanar projection
		vec3 blend_weights = pow(abs(v_world_normal), vec3(4.0));
		blend_weights /= (blend_weights.x + blend_weights.y + blend_weights.z);
		
		vec2 uv_x = v_world_pos.zy / grid_scale;
		vec2 uv_y = v_world_pos.xz / grid_scale;
		vec2 uv_z = v_world_pos.xy / grid_scale;
		
		vec4 col_x = sample_grid_pattern(uv_x);
		vec4 col_y = sample_grid_pattern(uv_y);
		vec4 col_z = sample_grid_pattern(uv_z);
		
		final_color = col_x * blend_weights.x + col_y * blend_weights.y + col_z * blend_weights.z;
	} else {
		// Use standard UV
		final_color = sample_grid_pattern(UV / grid_scale);
	}
	
	ALBEDO = final_color.rgb * COLOR.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
