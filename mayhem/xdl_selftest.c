// Functional self-test for xDL's on-disk symbol-table reader (the mayhem/test.sh oracle).
//
// usage: xdl_selftest <absolute ELF path> <symbol>...
// Opens a handle on the file the same way the fuzz harness does (xdl_open2 with a fake
// image holding the file's ELF header). Then, per symbol, it prints what xdl_dsym()
// resolves and what xdl_addr4() maps that address back to. test.sh diffs the output
// against the values `nm -S` gives for the committed fixtures.
#include <dlfcn.h>
#include <elf.h>
#include <link.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "xdl.h"

int main(int argc, char **argv) {
  if (argc < 3) {
    fprintf(stderr, "usage: %s <absolute ELF path> <symbol>...\n", argv[0]);
    return 2;
  }
  if (NULL == dlopen("/system/lib64/liblzma.so", RTLD_NOW | RTLD_GLOBAL)) {
    fprintf(stderr, "cannot dlopen liblzma: %s\n", dlerror());
    return 2;
  }
  FILE *f = fopen(argv[1], "rb");
  if (NULL == f) {
    perror(argv[1]);
    return 2;
  }
  static ElfW(Ehdr) ehdr;
  size_t n = fread(&ehdr, 1, sizeof(ehdr), f);
  fclose(f);
  (void)n;

  static ElfW(Phdr) phdr;
  phdr.p_type = PT_LOAD;
  phdr.p_vaddr = 0;
  phdr.p_memsz = (ElfW(Addr))1 << 30;
  struct dl_phdr_info info;
  memset(&info, 0, sizeof(info));
  info.dlpi_name = argv[1];
  info.dlpi_addr = (ElfW(Addr))&ehdr;
  info.dlpi_phdr = &phdr;
  info.dlpi_phnum = 1;

  void *h = xdl_open2(&info);
  if (NULL == h) {
    printf("xdl_open2 failed\n");
    return 1;
  }
  for (int i = 2; i < argc; i++) {
    size_t sz = 0;
    void *p = xdl_dsym(h, argv[i], &sz);
    if (NULL == p) {
      printf("%s: not found\n", argv[i]);
      continue;
    }
    printf("%s: value=0x%lx size=%zu", argv[i], (unsigned long)((uintptr_t)p - (uintptr_t)&ehdr), sz);
    void *cache = NULL;
    xdl_info_t xi;
    // A second handle on the same file, via the cache, checks the reverse lookup independently.
    void *h2 = xdl_open2(&info);
    cache = h2;
    if (xdl_addr4((char *)p + (sz ? sz - 1 : 0), &xi, &cache, XDL_DEFAULT) && NULL != xi.dli_sname)
      printf(" addr->%s+0x%lx size=%zu\n", xi.dli_sname,
             (unsigned long)((uintptr_t)p + (sz ? sz - 1 : 0) - (uintptr_t)xi.dli_saddr), xi.dli_ssize);
    else
      printf(" addr->(none)\n");
    xdl_addr_clean(&cache);
  }
  xdl_close(h);
  return 0;
}
