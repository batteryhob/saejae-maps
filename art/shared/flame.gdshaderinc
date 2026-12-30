#ifndef SAEJAE_FIRE
#define SAEJAE_FIRE
// 촛불과 모닥불의 불빛. 바깥은 호박색이고 심지로 갈수록 흰 노랑이 된다.
const vec3 FLAME_GOLD = vec3(1., .57, .13);
const vec3 FLAME_HEART = vec3(.42, .65, .71);
const vec3 FLAME_HALO = vec3(1., .44, .10);

float fire_gust(float t, float phase) {
	return .6 * sin(t * 2.1 + phase) + .4 * sin(t * 5.7 + 2.3 * phase);
}
float fire_width(float h) {
	return sin(3.14159 * pow(h, .62)) * (1. - .25 * h);
}
#endif
