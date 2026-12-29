// 밤 신도시의 빛깔. 땅, 건물, 하늘이 같은 값을 쓴다.
const vec3 HAZE = vec3(0.0150, 0.0190, 0.0290);      // 지평선 가까이 부연 빛
const vec3 NIGHT = vec3(0.150, 0.200, 0.290);        // 도시 불빛을 받은 밤하늘이 땅에 앉는 만큼. pool.gdshaderinc에도 같은 값이 있다
const vec3 SODIUM = vec3(1.0, 0.470, 0.130);
const vec3 MERCURY = vec3(0.62, 0.90, 0.86);
uniform float dawn = 0.0;                                // 새벽이 가까운 정도. 여섯째 트럭부터 조금씩 오른다
const float LAMP_GAP = 6.4;                             // 가로등 간격

float hash1(float p) { return fract(sin(p * 127.1) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
