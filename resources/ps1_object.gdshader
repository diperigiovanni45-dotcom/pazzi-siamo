shader_type spatial;
render_mode vertex_lighting, specular_disabled, cull_back;

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);

group_uniforms vertex_wobble;
uniform bool snap_enabled = true;
// Risoluzione "virtuale" della griglia: più è bassa, più il wobble è evidente
uniform vec2 snap_resolution = vec2(320.0, 240.0);

group_uniforms texture;
uniform bool affine_mapping = true;

varying vec3 affine_uv;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);

	if (snap_enabled && clip.w > 0.0) {
		vec2 ndc = clip.xy / clip.w;
		vec2 grid = snap_resolution * 0.5;
		ndc = floor(ndc * grid + 0.5) / grid;
		clip.xy = ndc * clip.w;
	}
	POSITION = clip;

	// Trucco per la mappatura affine: UV moltiplicate per w, divise nel fragment
	affine_uv = vec3(UV * clip.w, clip.w);
}

void fragment() {
	vec2 uv = affine_mapping ? affine_uv.xy / affine_uv.z : UV;
	vec4 tex = texture(albedo_texture, uv) * albedo_color;
	ALBEDO = tex.rgb;
}