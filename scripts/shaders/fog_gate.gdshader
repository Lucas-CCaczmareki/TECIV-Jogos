shader_type canvas_item;

// Névoa das saídas trancadas (FogGate). Ruído que rola devagar, bordas suaves e uns fiapos
// mais claros por cima, no estilo das névoas de passagem de Dark Souls.

uniform vec4 fog_color : source_color = vec4(0.42, 0.47, 0.6, 1.0);
uniform vec4 wisp_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.95;
uniform float speed = 0.12;
uniform float edge_softness : hint_range(0.01, 0.5) = 0.18;
uniform vec2 world_size = vec2(100.0, 100.0); // tamanho real (px) pro ruído não esticar

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * world_size / 90.0;
	float t = TIME * speed;
	float base = fbm(p + vec2(t, -t * 0.6));
	float wisps = fbm(p * 1.7 + vec2(-t * 1.4, t * 0.8));
	// bordas suaves nos 4 lados
	vec2 edge = smoothstep(vec2(0.0), vec2(edge_softness), UV) * smoothstep(vec2(0.0), vec2(edge_softness), 1.0 - UV);
	float mask = edge.x * edge.y;
	float alpha = clamp((0.55 + base * 0.6) * density * mask, 0.0, 1.0);
	vec3 rgb = mix(fog_color.rgb, wisp_color.rgb, smoothstep(0.45, 0.75, wisps) * 0.85);
	COLOR = vec4(rgb, alpha * COLOR.a);
}
