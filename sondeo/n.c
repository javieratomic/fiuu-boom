#include <arm_neon.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#define N 4096
static short v[N], z[N], v2[N], z2[N], s[25000], si[25000], sb[25000], k[25000], kb[25000], v0[N], z0[N];
static double ya(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec * 1e-9; }
int main(void) {
  int p = 4001; short inv = p; for (int i = 0; i < 5; i++) inv *= 2 - p * inv;
  for (int j = 0; j < 25000; j++) { s[j] = rand() % p - p / 2; si[j] = (s[j] * 65536 + (s[j] < 0 ? -p : p)) / (2 * p); k[j] = rand() % p - p / 2; kb[j] = k[j]; while (kb[j] > p / 2 - 1680) kb[j] -= p; }
  for (int i = 0; i < N; i++) { v0[i] = rand() % p - p / 2; z0[i] = rand() % p - p / 2; }
  for (int rep = 0; rep < 3; rep++) {
  for (int i = 0; i < N; i++) { v2[i] = v[i] = v0[i]; z2[i] = z[i] = z0[i]; }
  double t0 = ya();
  int16x8_t P = vdupq_n_s16(p), uno = vdupq_n_s16(1);
  for (int j = 0; j < 25000; j += 2) {
    int16x8_t s1 = vdupq_n_s16(s[j]), s2 = vdupq_n_s16(s[j+1]), k1 = vdupq_n_s16(k[j]), k2 = vdupq_n_s16(k[j+1]);
    for (int i = 0; i < N; i += 8) {
      int16x8_t a = vld1q_s16(v + i), b = vld1q_s16(z + i);
#define V(a,b,s,k) { int32x4_t l = vmlal_s16(vmull_s16(vget_low_s16(b), vget_low_s16(b)), vget_low_s16(a), vget_low_s16(s)), h = vmlal_high_s16(vmull_high_s16(b, b), a, s); \
      int16x8_t m = vmulq_n_s16(vuzp1q_s16(vreinterpretq_s16_s32(l), vreinterpretq_s16_s32(h)), inv); \
      a = vaddq_s16(k, vsubhn_high_s32(vsubhn_s32(l, vmull_s16(vget_low_s16(m), vget_low_s16(P))), h, vmull_high_s16(m, P))); }
      V(a,b,s1,k1) V(b,a,s2,k2)
      vst1q_s16(v + i, a); vst1q_s16(z + i, b);
    } }
  double t1 = ya();
  // cada producto por su lado: 2*(a*b - m*p) / 2**16, con redondeos que se anulan
  for (int j = 0; j < 25000; j += 2) {
    int16x8_t s1 = vdupq_n_s16(s[j]), s2 = vdupq_n_s16(s[j+1]), k1 = vdupq_n_s16(kb[j]), k2 = vdupq_n_s16(kb[j+1]), i1 = vdupq_n_s16(si[j]), i2 = vdupq_n_s16(si[j+1]);
    for (int i = 0; i < N; i += 16) {
      int16x8_t a = vld1q_s16(v2 + i), b = vld1q_s16(z2 + i), c = vld1q_s16(v2 + i + 8), d = vld1q_s16(z2 + i + 8);
#define W(a,b,s,si,k) { int16x8_t r = vqrdmlahq_s16(k, b, b), m = vmulq_n_s16(vmlaq_s16(uno, b, b), inv); r = vqrdmlshq_s16(r, m, P); a = vmlsq_s16(vmlaq_s16(r, a, s), vqrdmulhq_s16(a, si), P); }
      W(a,b,s1,i1,k1) W(c,d,s1,i1,k1) W(b,a,s2,i2,k2) W(d,c,s2,i2,k2)
      vst1q_s16(v2 + i, a); vst1q_s16(z2 + i, b); vst1q_s16(v2 + i + 8, c); vst1q_s16(z2 + i + 8, d);
    } }
  double t2 = ya();
  int x = 0; for (int i = 0; i < N; i++) x += v[i] * 3 + z[i] + v2[i] * 5 + z2[i];
  int mal = 0, mx = 0; long ri = 1; for (int i = 0; i < p - 2; i++) ri = ri * (32768 % p) % p;
  for (int i = 0; i < N; i++) { long a = v0[i] + p, b = z0[i] + p; for (int j = 0; j < 25000; j++) { long w = ((b * b + 1) % p * ri + a * (s[j] + p) + k[j] + p) % p; a = b; b = w; }
    mal += (v2[i] + 8 * p - a) % p != 0 || (z2[i] + 8 * p - b) % p != 0; mx = abs(z2[i]) > mx ? abs(z2[i]) : mx; }
  printf("mal %d mayor %d ", mal, mx); printf("antes %.4f nuevo %.4f (%d)\n", t1 - t0, t2 - t1, x);
  }
}
