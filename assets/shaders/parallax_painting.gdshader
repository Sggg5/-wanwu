shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_tex : hint_default_black, filter_linear;
uniform float has_depth : hint_range(0.0, 1.0) = 0.0;
uniform float relief_depth : hint_range(0.0, 0.45) = 0.08;
uniform float glass_sheen : hint_range(0.0, 0.5) = 0.16;

varying float v_depth;
varying vec2 v_edge_mask;

void vertex() {
	// Smoothly taper displacement to zero at all four edges so the canvas stays sealed inside the frame
	vec2 edge = smoothstep(vec2(0.0), vec2(0.075), UV) * smoothstep(vec2(0.0), vec2(0.075), vec2(1.0) - UV);
	v_edge_mask = edge;
	float edge_w = edge.x * edge.y;
	float d = 0.0;
	if (has_depth > 0.5) {
		d = textureLod(depth_tex, UV, 0.0).r;
		// PlaneMesh faces +Y; push foreground outward so the wall never clips the background
		VERTEX.y += d * relief_depth * edge_w;
	}
	v_depth = d * edge_w;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;

	// Subtle recessed ambient edge darkening inside the brushed stainless steel bezel
	float edge_ao = mix(0.84, 1.0, v_edge_mask.x * v_edge_mask.y);
	// Slight depth-based shading boost so the 3D relief reads clearly under museum lighting
	float relief_shade = (has_depth > 0.5) ? mix(0.92, 1.04, v_depth) : 1.0;
	col *= edge_ao * relief_shade;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.8);

	ALBEDO = col;
	ROUGHNESS = mix(0.54, 0.22, fresnel * glass_sheen * 3.0);
	METALLIC = 0.0;
	SPECULAR = 0.36 + fresnel * glass_sheen;
}
