shader_type spatial;
// 홀드 둘레 초크 자국·발 고무 자국(2026-12-02 사용자 "벽 이미지는 더 개선이안될까?"): 벽에 붙인 사각판에 가장자리가 들쭉날쭉한 옅은 얼룩.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 0.4;
uniform float squash = 1.0;  // 세로로 눌린 정도(고무 자국은 가로로 길게)
varying vec2 seed;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	seed = MODEL_MATRIX[3].xy * 17.0;
}

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, squash);
	float n = vnoise(UV * 5.0 + seed) * 0.6 + vnoise(UV * 17.0 + seed * 1.7) * 0.4;
	float r = length(d) * 2.0 + (n - 0.5) * 0.7;
	ALBEDO = tint.rgb;
	ALPHA = (1.0 - smoothstep(0.15, 0.95, r)) * strength * (0.55 + 0.45 * n);
}
