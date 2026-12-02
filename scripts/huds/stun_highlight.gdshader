shader_type canvas_item;

instance uniform float stun_strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec3 yellow = vec3(1.0, 0.95, 0.0);
    COLOR.rgb = mix(COLOR.rgb, yellow, stun_strength);
}