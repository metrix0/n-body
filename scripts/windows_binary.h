#include <stdio.h>
#include <fcntl.h>
#include <io.h>
__attribute__((constructor)) static void binary_stdio(void) {
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
}
