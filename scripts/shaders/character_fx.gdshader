shader_type canvas_item;

// Efeitos de personagem (TDD 05/08). Um shader só pra todos os personagens: cada efeito é um
// instance uniform, então cada sprite tem os seus valores sem duplicar o material.
// Quem mexe nos valores é o CharacterFX (scripts/effects/character_fx.gd), nunca o modulate.
//   flash  pisca numa cor e volta (dano, skill). Multiplica a cor: valores > 1 clareiam
//   tint   tingimento contínuo (congelado pelo Restringir). Também multiplica
//   stun   amarelo por cima (atordoado)
//   fade   transparência (esquiva do lobo)

instance uniform vec4 flash_color = vec4(1.0, 0.15, 0.15, 1.0);
instance uniform float flash_strength : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 tint_color = vec4(0.55, 0.8, 1.35, 1.0);
instance uniform float tint_strength : hint_range(0.0, 1.0) = 0.0;
instance uniform float stun_strength : hint_range(0.0, 1.0) = 0.0;
instance uniform float fade : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 rgb = COLOR.rgb;
	rgb = mix(rgb, rgb * tint_color.rgb, tint_strength);
	rgb = mix(rgb, vec3(1.0, 0.95, 0.0), stun_strength);
	rgb = mix(rgb, rgb * flash_color.rgb, flash_strength);
	COLOR = vec4(rgb, COLOR.a * (1.0 - fade));
}
