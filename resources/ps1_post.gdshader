shader_type canvas_item;

uniform sampler2D screen_texture :
    hint_screen_texture, filter_nearest, repeat_disable;

group_uniforms pixelation;
uniform float pixel_size : hint_range(1.0, 16.0, 1.0) = 3.0;

group_uniforms color;
uniform int color_levels : hint_range(2, 256) = 32;
uniform float dither_strength : hint_range(0.0, 2.0) = 1.0;
uniform bool dither_enabled = true;

group_uniforms crt;
uniform bool crt_enabled = true;
uniform float curvature : hint_range(0.0, 0.3) = 0.05;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.15;
uniform float scanline_size : hint_range(1.0, 8.0) = 3.0;
uniform float mask_strength : hint_range(0.0, 1.0) = 0.08;
uniform float chroma_offset : hint_range(0.0, 4.0) = 0.8;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.25;
uniform float flicker_strength : hint_range(0.0, 0.1) = 0.01;
uniform float brightness : hint_range(0.5, 1.5) = 1.05;

const float BAYER[16] = float[16](
    0.0,  8.0,  2.0, 10.0,
    12.0, 4.0, 14.0,  6.0,
    3.0, 11.0, 1.0,  9.0,
    15.0, 7.0, 13.0, 5.0
);

// Curvatura a botte dello schermo
vec2 curve_uv(vec2 uv) {
    vec2 c = uv * 2.0 - 1.0;
    c *= 1.0 + dot(c, c) * curvature;
    return c * 0.5 + 0.5;
}

// Campiona lo schermo con pixelation (restituisce il colore del blocco)
vec3 sample_pixelated(vec2 screen_px, ivec2 tex_size) {
    ivec2 block = ivec2(floor(screen_px / pixel_size));
    ivec2 texel = ivec2((vec2(block) + 0.5) * pixel_size);
    texel = clamp(texel, ivec2(0), tex_size - ivec2(1));
    return texelFetch(screen_texture, texel, 0).rgb;
}

void fragment() {
    ivec2 tex_size = textureSize(screen_texture, 0);
    vec2 size = vec2(tex_size);

    // Coordinate normalizzate (con eventuale curvatura)
    vec2 uv = FRAGCOORD.xy / size;
    float edge = 1.0;

    if (crt_enabled) {
        uv = curve_uv(uv);

        // Fuori dallo schermo curvo: nero
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
            COLOR = vec4(0.0, 0.0, 0.0, 1.0);
        }
    }

    vec2 screen_px = uv * size;

    // Griglia pixelation
    ivec2 block = ivec2(floor(screen_px / pixel_size));

    vec3 col;
    if (crt_enabled && chroma_offset > 0.0) {
        // Aberrazione cromatica: R e B leggermente spostati
        vec2 off = vec2(chroma_offset, 0.0);
        col.r = sample_pixelated(screen_px - off, tex_size).r;
        col.g = sample_pixelated(screen_px, tex_size).g;
        col.b = sample_pixelated(screen_px + off, tex_size).b;
    } else {
        col = sample_pixelated(screen_px, tex_size);
    }

    float steps = float(color_levels - 1);

    if (dither_enabled) {
        ivec2 p = block % 4;
        int idx = p.y * 4 + p.x;
        float threshold = (BAYER[idx] + 0.5) / 16.0 - 0.5;
        col += threshold * dither_strength / steps;
    }

    col = floor(col * steps + 0.5) / steps;

    if (crt_enabled) {
        // Scanline
        float scan = sin(screen_px.y / scanline_size * 3.14159265 * 2.0);
        col *= 1.0 - scanline_strength * (0.5 - 0.5 * scan);

        // Maschera RGB (tripletti di colonne)
        int m = int(mod(screen_px.x, 3.0));
        vec3 mask = vec3(1.0 - mask_strength);
        if (m == 0) mask.r = 1.0;
        else if (m == 1) mask.g = 1.0;
        else mask.b = 1.0;
        col *= mask;

        // Vignettatura
        vec2 v = uv * (1.0 - uv.yx);
        float vig = pow(v.x * v.y * 15.0, vignette_strength);
        col *= clamp(vig, 0.0, 1.0);

        // Flicker leggero
        col *= 1.0 + sin(TIME * 60.0) * flicker_strength;

        col *= brightness;
    }

    COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}