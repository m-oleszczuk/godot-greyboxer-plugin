shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// World-aligned or local-space procedural prototype grid shader
uniform bool world_triplanar = true;
uniform float grid_scale : hint_range(0.1, 10.0) = 1.0; // 1.0 = 1 meter major grid
uniform float sub_divisions : hint_range(1.0, 16.0) = 4.0; // 4 = 0.25m minor lines
uniform vec4 base_color : source_color = vec4(0.85, 0.45, 0.15, 1.0); // Default Orange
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
	// Robust normal transformation
	mat3 normal_matrix = mat3(MODEL_MATRIX);
	v_world_normal = normalize(normal_matrix * NORMAL);
}

// Computes anti-aliased grid line factor using fwidth
float get_grid_lines(vec2 uv, float thickness) {
	vec2 wrapped = abs(fract(uv - 0.5) - 0.5);
	vec2 deriv = max(fwidth(uv), vec2(0.0001));
	vec2 a_line = smoothstep(thickness * 0.5 + deriv, thickness * 0.5 - deriv, wrapped);
	return max(a_line.x, a_line.y);
}

// Sample grid pattern at 2D coordinates
vec4 sample_grid_pattern(vec2 uv) {
	float s_div = max(1.0, sub_divisions);
	float l_thick = max(0.001, line_thickness);
	float sl_thick = max(0.001, sub_line_thickness);
	
	// Major grid
	float major_line = get_grid_lines(uv, l_thick);
	
	// Minor sub-grid
	float minor_line = get_grid_lines(uv * s_div, sl_thick);
	
	// Checkerboard pattern
	vec2 c_pos = floor(uv);
	float checker = mod(c_pos.x + c_pos.y, 2.0);
	vec3 color = mix(base_color.rgb, base_color.rgb * (1.0 - checker_contrast), checker);
	
	// Composite sub-grid then major grid
	vec4 s_col = (sub_grid_color.a > 0.0) ? sub_grid_color : vec4(1.0, 1.0, 1.0, 0.25);
	vec4 m_col = (grid_color.a > 0.0) ? grid_color : vec4(1.0, 1.0, 1.0, 0.85);
	
	color = mix(color, s_col.rgb, minor_line * s_col.a);
	color = mix(color, m_col.rgb, major_line * m_col.a);
	
	return vec4(color, 1.0);
}

void fragment() {
	vec4 final_color;
	float scale = max(0.01, grid_scale);
	
	if (world_triplanar) {
		// Triplanar projection with safe division
		vec3 norm = (length(v_world_normal) > 0.0001) ? normalize(v_world_normal) : vec3(0.0, 1.0, 0.0);
		vec3 blend_weights = pow(max(abs(norm), vec3(0.0001)), vec3(4.0));
		float sum_weights = blend_weights.x + blend_weights.y + blend_weights.z;
		blend_weights /= max(0.0001, sum_weights);
		
		vec2 uv_x = v_world_pos.zy / scale;
		vec2 uv_y = v_world_pos.xz / scale;
		vec2 uv_z = v_world_pos.xy / scale;
		
		vec4 col_x = sample_grid_pattern(uv_x);
		vec4 col_y = sample_grid_pattern(uv_y);
		vec4 col_z = sample_grid_pattern(uv_z);
		
		final_color = col_x * blend_weights.x + col_y * blend_weights.y + col_z * blend_weights.z;
	} else {
		// Use standard UV
		final_color = sample_grid_pattern(UV / scale);
	}
	
	// Solid, opaque prototype color
	ALBEDO = final_color.rgb * COLOR.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	ALPHA = 1.0;
}
