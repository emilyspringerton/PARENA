/* parity_native.c -- drives the native Hamr World object with a parity script and prints a framebuffer hash per checkpoint */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
extern uint8_t parena_mem[];
void sp_init(void); void sp_frame(double); void sp_pointer(int, int); void sp_button(int, int); void sp_lock(int);
void sp_key(int, int); void sp_mouse(float, float); void sp_zone(int, int, int); int sp_fb_addr(void);
int main(int argc, char **argv) {
  if (argc < 2) { fprintf(stderr, "usage: parity_native <script>\n"); return 2; }
  FILE *f = fopen(argv[1], "r");
  if (!f) { perror(argv[1]); return 2; } char op[32], tag[64]; double now = 1000; int a, b, c; float x, y;
  while (fscanf(f, "%31s", op) == 1) {
    if (!strcmp(op, "init")) sp_init();
    else if (!strcmp(op, "frame")) { (void)!fscanf(f, "%d", &a); for (int i = 0; i < a; i++) { now += 16; sp_frame(now); } }
    else if (!strcmp(op, "ptr")) { (void)!fscanf(f, "%d %d", &a, &b); sp_pointer(a, b); }
    else if (!strcmp(op, "btn")) { (void)!fscanf(f, "%d %d", &a, &b); sp_button(a, b); }
    else if (!strcmp(op, "lock")) { (void)!fscanf(f, "%d", &a); sp_lock(a); }
    else if (!strcmp(op, "key")) { (void)!fscanf(f, "%d %d", &a, &b); sp_key(a, b); }
    else if (!strcmp(op, "mouse")) { (void)!fscanf(f, "%f %f", &x, &y); sp_mouse(x, y); }
    else if (!strcmp(op, "zone")) { (void)!fscanf(f, "%d %d %d", &a, &b, &c); sp_zone(a, b, c); }
    else if (!strcmp(op, "hash")) {
      (void)!fscanf(f, "%63s", tag); uint32_t h = 2166136261u; const uint8_t *p = parena_mem + sp_fb_addr();
      for (int i = 0; i < 640 * 360 * 4; i++) h = (h ^ p[i]) * 16777619u;
      printf("%s %08x\n", tag, h);
    }
  }
  return 0;
}
