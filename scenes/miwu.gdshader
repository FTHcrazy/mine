shader_type canvas_item;

uniform float fog_y;
uniform float fade_size = 64.0;
uniform float camera_y;
uniform float active = 0.0;
uniform vec4 fog_color = vec4(0.5, 0.5, 0.5, 0.8);


void fragment() {
    float viewport_height = 1.0 / SCREEN_PIXEL_SIZE.y;
    float world_y = (SCREEN_UV.y * viewport_height) + camera_y;

    float alpha = smoothstep(fog_y - fade_size, fog_y, world_y);

    // ⭐ 用条件控制，而不是 return
    float final_alpha = alpha * active;
	

    COLOR = vec4(fog_color.rgb, fog_color.a * final_alpha);
}