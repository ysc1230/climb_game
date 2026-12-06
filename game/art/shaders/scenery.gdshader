shader_type sky;
// 주변 배경(0.87, 사용자 "지금 오르는 것만 기둥처럼, 주변은 야외·실내 등 다양하게 예쁘게"). 그림 파일 없이 방향만으로 그린다.
// theme: 0 맑은 산골짜기, 1 노을 협곡, 2 옥상 야경(밤 도시), 3 눈 덮인 산, 4 실내 대형 암장, 5 창고형 낮 암장.
// 앞(−z)이 벽 쪽. 땅(지평선 아래)은 3D 땅판이 덮고, 안개 색 = 지평선 색이라 이어진다.
uniform int theme = 0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15;
}

// 방위각 a(라디안)의 능선 높이: 둘레를 돌아 이음매가 없게 원 위 좌표로 잡음.
float ridge(float a, float f, float seed) {
	return fbm(vec2(cos(a), sin(a)) * f + seed);
}

// 먼 것부터 가까운 것 순서로 덮는다.
vec3 layer(vec3 c, float e, float h, vec3 col) {
	return mix(c, col, step(e, h));
}

void sky() {
	vec3 d = EYEDIR;
	float e = d.y;
	float a = atan(d.x, -d.z);
	vec3 c;
	if (theme == 0 || theme == 3) {
		bool snow = theme == 3;
		vec3 top = snow ? vec3(0.42, 0.62, 0.86) : vec3(0.30, 0.56, 0.90);
		vec3 hor = snow ? vec3(0.86, 0.91, 0.96) : vec3(0.78, 0.88, 0.96);
		c = mix(hor, top, smoothstep(0.0, 0.55, e));
		if (e > 0.02) {  // 구름
			vec2 p = d.xz / (e + 0.12);
			float n = fbm(p * 1.3 + vec2(TIME * 0.01, 0.0));
			c = mix(c, vec3(1.0), smoothstep(0.58, 0.78, n) * smoothstep(0.02, 0.15, e) * 0.85);
		}
		float h1 = 0.09 + 0.13 * ridge(a, 9.0, 1.0);
		float h2 = 0.04 + 0.10 * ridge(a, 15.0, 7.0);
		float h3 = 0.005 + 0.05 * ridge(a, 24.0, 13.0);
		vec3 m1 = snow ? vec3(0.72, 0.79, 0.88) : vec3(0.55, 0.66, 0.80);
		vec3 m2 = snow ? vec3(0.56, 0.63, 0.74) : vec3(0.38, 0.52, 0.60);
		vec3 m3 = snow ? vec3(0.40, 0.46, 0.54) : vec3(0.27, 0.45, 0.33);
		if (snow) {  // 봉우리 끝 눈
			m1 = mix(m1, vec3(0.97), step(h1 - 0.05, e));
			m2 = mix(m2, vec3(0.93), step(h2 - 0.035, e));
		}
		c = layer(c, e, h1, m1);
		c = layer(c, e, h2, m2);
		c = layer(c, e, h3, m3);
	} else if (theme == 1) {
		vec3 top = vec3(0.33, 0.24, 0.52);
		vec3 mid = vec3(0.96, 0.50, 0.42);
		vec3 hor = vec3(1.0, 0.78, 0.52);
		c = mix(hor, mid, smoothstep(0.0, 0.18, e));
		c = mix(c, top, smoothstep(0.18, 0.7, e));
		vec2 sd = vec2(0.13, 0.11);  // 해: 기둥 오른쪽 위(기본 시점에서 보이게)
		float sdist = length(vec2(a, e) - sd);
		c = mix(c, vec3(1.0, 0.93, 0.70), 1.0 - smoothstep(0.07, 0.08, sdist));
		c += vec3(1.0, 0.6, 0.3) * 0.25 * (1.0 - smoothstep(0.0, 0.5, sdist));
		// 꼭대기가 평평한 메사(협곡 바위)
		float n1 = ridge(a, 12.0, 4.0);
		float h1 = 0.04 + 0.12 * smoothstep(0.48, 0.52, n1) + 0.02 * n1;
		float n2 = ridge(a, 20.0, 11.0);
		float h2 = 0.01 + 0.09 * smoothstep(0.5, 0.54, n2) + 0.015 * n2;
		c = layer(c, e, h1, vec3(0.62, 0.32, 0.36));
		c = layer(c, e, h2, vec3(0.40, 0.19, 0.25));
	} else if (theme == 2) {
		vec3 top = vec3(0.03, 0.05, 0.14);
		vec3 hor = vec3(0.16, 0.18, 0.34);
		c = mix(hor, top, smoothstep(0.0, 0.5, e));
		vec3 sp = floor(d * 260.0);
		float st = hash(sp.xy + sp.z * 7.0);
		c += vec3(0.9) * step(0.9965, st) * smoothstep(0.08, 0.3, e);  // 별
		vec2 md = vec2(-0.12, 0.19);  // 달: 기둥 왼쪽 위
		c = mix(c, vec3(0.98, 0.96, 0.86), 1.0 - smoothstep(0.011, 0.013, length(vec2(a, e) - md)));
		c += vec3(0.5, 0.55, 0.8) * 0.18 * (1.0 - smoothstep(0.0, 0.15, length(vec2(a, e) - md)));
		// 도시 스카이라인: 방위각 칸마다 높이, 창문 불빛
		float col = floor(a * 110.0);
		float bh = 0.015 + 0.07 * hash(vec2(col, 2.0)) * hash(vec2(col, 5.0)) + 0.025 * step(0.88, hash(vec2(col, 9.0)));
		if (e < bh) {
			c = vec3(0.06, 0.07, 0.13);
			vec2 w = vec2(a * 110.0 * 4.0, e * 520.0);
			float lit = step(0.62, hash(floor(w))) * step(0.25, fract(w.x)) * step(0.3, fract(w.y));
			c = mix(c, vec3(1.0, 0.82, 0.45), lit * 0.9);
		}
		float far = 0.015 + 0.06 * ridge(a, 10.0, 2.0);  // 먼 산
		if (e < far && e >= bh) {
			c = vec3(0.10, 0.11, 0.22);
		}
	} else if (theme == 5) {
		// 창고형 낮 암장(0.88): 밝은 천장의 긴 채광창·철골 보, 아래는 파스텔 벽과 큰 창(바깥 하늘)
		c = vec3(0.74, 0.74, 0.73);
		if (e > 0.12) {
			vec2 p = d.xz / e * 24.0;
			c = mix(c, vec3(0.90, 0.95, 1.0), step(0.62, fract(p.y / 9.0)));  // 채광창 줄
			c = mix(c, vec3(0.45, 0.46, 0.48), step(0.94, fract(p.x / 5.0)));  // 철골 보
			c += vec3(0.04) * smoothstep(0.12, 0.6, e);
		} else {
			float panel = floor(a * 14.0);
			float hp = hash(vec2(panel, 5.0));
			float wt = 0.07 + 0.03 * hash(vec2(panel, 9.0));
			if (hp < 0.35) {  // 큰 창: 바깥 하늘과 창살
				c = mix(vec3(0.80, 0.88, 0.96), vec3(0.55, 0.74, 0.94), smoothstep(0.0, 0.12, e));
				float bar = step(0.9, fract(a * 42.0)) + step(0.9, fract(e * 40.0));
				c = mix(c, vec3(0.35, 0.37, 0.40), clamp(bar, 0.0, 1.0));
			} else if (e < wt) {  // 먼 벽(파스텔 판에 홀드 점)
				c = hp < 0.55 ? vec3(0.82, 0.61, 0.53) : (hp < 0.75 ? vec3(0.53, 0.68, 0.77) : vec3(0.83, 0.75, 0.51));
				vec2 h = vec2(a * 420.0, e * 420.0);
				float dot_on = step(0.86, hash(floor(h))) * (1.0 - smoothstep(0.18, 0.32, length(fract(h) - 0.5)));
				vec3 hc = vec3(hash(floor(h) + 1.0), hash(floor(h) + 2.0), hash(floor(h) + 3.0));
				c = mix(c, hc * 0.6 + 0.15, dot_on);
				c *= 1.0 - 0.25 * step(0.95, fract(a * 14.0));
			}
		}
	} else {
		// 실내 대형 암장: 어두운 천장의 등 줄, 먼 벽들(색 판에 홀드 점)
		vec3 ceil_c = vec3(0.13, 0.12, 0.13);
		c = ceil_c;
		if (e > 0.12) {
			vec2 p = d.xz / e * 6.0 * 4.0;  // 천장 높이 평면(등 간격이 시야에 맞게)
			vec2 g = abs(fract(p / 7.0) - 0.5);
			float lamp = 1.0 - smoothstep(0.05, 0.09, length(g));  // 둥근 천장 등
			c = mix(c, vec3(1.0, 0.95, 0.82), lamp * 0.85);
			c += vec3(1.0, 0.9, 0.7) * 0.06 * smoothstep(0.12, 0.6, e);
		} else {
			float panel = floor(a * 14.0);
			float hp = hash(vec2(panel, 3.0));
			vec3 pc = hp < 0.25 ? vec3(0.85, 0.42, 0.36) : (hp < 0.5 ? vec3(0.36, 0.58, 0.80) : (hp < 0.75 ? vec3(0.92, 0.80, 0.48) : vec3(0.70, 0.72, 0.74)));
			float wt = 0.06 + 0.035 * hash(vec2(panel, 8.0));  // 먼 벽 높이(낮게: 멀리 있게)
			if (e < wt) {
				c = pc * 0.55;
				vec2 h = vec2(a * 420.0, e * 420.0);
				float dot_on = step(0.86, hash(floor(h))) * (1.0 - smoothstep(0.18, 0.32, length(fract(h) - 0.5)));
				vec3 hc = vec3(hash(floor(h) + 1.0), hash(floor(h) + 2.0), hash(floor(h) + 3.0));
				c = mix(c, hc * 0.7 + 0.1, dot_on);
				c *= 1.0 - 0.3 * step(0.95, fract(a * 14.0));  // 벽 사이 틈
			}
		}
	}
	COLOR = c;
}
