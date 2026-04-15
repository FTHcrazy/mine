shader_type canvas_item;

// --- 参数设置 ---
uniform vec4 fog_color : source_color = vec4(0.3, 0.3, 0.3, 1.0); 
uniform float fog_density = 0.8; 
uniform float rise_speed = 0.15; // 整体上升速度
uniform float noise_scale = 5.0; // 噪声缩放：越大细节越碎
uniform float flow_speed = 0.1;  // 流动速度：控制云雾翻滚的快慢

// 噪声纹理
uniform sampler2D noise_texture : repeat_disable, filter_linear;

void fragment() {
    // 1. 获取背景颜色
    vec4 bg_color = texture(TEXTURE, UV);
    
    // 2. 获取动态噪声
    // 关键点：让噪声随时间移动 (vec2(0.0, TIME * flow_speed))
    // 这会让云雾看起来在内部翻滚流动
    float n = texture(noise_texture, UV * noise_scale + vec2(0.0, TIME * flow_speed)).r;
    
    // 3. 计算雾的上升阈值
    // fract 实现循环，让雾满了之后重新开始
    float threshold = 1.0 - fract(TIME * rise_speed * 0.2);
    
    // 4. 核心：计算雾的浓度 (加入流动感)
    // 基础高度：UV.y (从下往上)
    // 动态扰动：+ n * 0.4 (利用噪声让雾忽高忽低，产生翻滚感)
    // 0.4 是扰动强度，你可以调整这个数值改变雾的“破碎”程度
    float fog_height = UV.y + n * 0.4;
    
    // 使用 smoothstep 产生柔和的边缘
    // 注意：这里我们直接比较 fog_height 和 threshold
    float fog_factor = smoothstep(threshold, threshold + 0.2, fog_height);
    
    // 限制最大浓度
    fog_factor = clamp(fog_factor, 0.0, fog_density);
    
    // 5. 混合颜色
    vec3 final_color = mix(bg_color.rgb, fog_color.rgb, fog_factor);
    
    COLOR = vec4(final_color, bg_color.a);
}