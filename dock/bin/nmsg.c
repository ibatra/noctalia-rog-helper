/* nmsg: `noctalia msg` without starting the shell binary: 1.4 ms, not 55.
   Build: cc -O2 -o ~/.local/bin/nmsg dock/bin/nmsg.c
   Arguments are joined with spaces, as the real client does.
   Same protocol as noctalia 5.8.0 src/ipc/ipc_client.cpp. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>
int main(int c, char **v) {
  const char *r = getenv("XDG_RUNTIME_DIR"), *d = getenv("WAYLAND_DISPLAY");
  struct sockaddr_un a = {.sun_family = AF_UNIX};
  struct timeval tv = {2, 0};
  char b[4096]; size_t n = 0; ssize_t k; int first = 1, bad = 0;
  if (c < 2 || !r) return 2;
  if (!getcwd(b, 2048)) b[0] = 0;
  n = strlen(b); if (n) b[n++] = '\x1e';
  for (int i = 1; i < c; i++) {
    size_t l = strlen(v[i]);
    if (n + l + 2 > sizeof b) return 2;
    if (i > 1) b[n++] = ' ';
    memcpy(b + n, v[i], l); n += l;
  }
  if ((size_t)snprintf(a.sun_path, sizeof a.sun_path, "%s/noctalia-%s.sock", r, d && *d ? d : "wayland-0") >= sizeof a.sun_path) return 2;
  int s = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
  setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv); setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
  if (s < 0 || connect(s, (void *)&a, sizeof a) || write(s, b, n) != (ssize_t)n) { perror("nmsg"); return 1; }
  shutdown(s, SHUT_WR);
  while ((k = read(s, b, sizeof b)) > 0) { if (first) bad = k >= 6 && !memcmp(b, "error:", 6); first = 0; fwrite(b, 1, k, stdout); }
  return bad;
}
