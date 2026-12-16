// libFuzzer harness: xDL's on-disk ELF symbol-table reader.
//
// xdl_dsym()/xdl_addr4() read .symtab/.strtab (and the XZ-compressed .gnu_debugdata
// mini-debuginfo) from the ELF FILE on disk named by a handle. That file is the only
// untrusted input xDL parses. This harness writes the fuzz input to a temporary file and
// opens a handle on it with the public xdl_open2(), describing a fake loaded image whose ELF
// header is the input's own first sizeof(Ehdr) bytes (xDL reads e_shoff/e_shnum/e_shstrndx
// from the loaded image, and everything else from the file). Then xdl_addr4() resolves the
// address at image + e_entry, which loads the whole symbol table (the plain .symtab path or
// the .gnu_debugdata/LZMA path) and searches it.
//
// xdl_dsym() is not called. For an STT_GNU_IFUNC symbol it calls the "resolver" at
// load_bias + st_value. In the fake image that address points into a static buffer, so the
// fuzzer could jump anywhere. That crash would come from the harness, not from xDL.
// xdl_addr4() never calls resolvers.
//
// State kept across inputs: the scratch file path (rewritten and truncated per input),
// and liblzma, which is loaded once and only read. Every xDL handle is freed per input.
#include <dlfcn.h>
#include <elf.h>
#include <fcntl.h>
#include <link.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "xdl.h"

#define LZMA_PATH "/system/lib64/liblzma.so"
#define FAKE_IMAGE_SIZE ((ElfW(Addr))1 << 30)

static char g_path[4096];

int LLVMFuzzerInitialize(int *argc, char ***argv) {
  (void)argc;
  (void)argv;
  // xdl_lzma.c finds the decoder by xdl_open(LZMA_PATH, XDL_TRY_FORCE_LOAD). It must be
  // loaded already: otherwise xDL takes its bionic-only force-load path and crashes.
  if (NULL == dlopen(LZMA_PATH, RTLD_NOW | RTLD_GLOBAL)) {
    fprintf(stderr, "xdl_elf_fuzzer: cannot dlopen %s: %s\n", LZMA_PATH, dlerror());
    abort();
  }
  // xDL opens the file by its absolute path (a relative one makes it look the image up in
  // /proc/self/maps instead), so build an absolute scratch path.
  const char *tmp = getenv("TMPDIR");
  if (NULL == tmp || '\0' == tmp[0]) tmp = "/tmp";
  char dir[4096];
  if (NULL == realpath(tmp, dir)) {
    perror("xdl_elf_fuzzer: realpath(TMPDIR)");
    abort();
  }
  snprintf(g_path, sizeof(g_path), "%s/xdl_elf_fuzz_XXXXXX", dir);
  int fd = mkstemp(g_path);
  if (fd < 0) {
    perror("xdl_elf_fuzzer: mkstemp");
    abort();
  }
  close(fd);
  return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  int fd = open(g_path, O_WRONLY | O_TRUNC);
  if (fd < 0) abort();
  size_t off = 0;
  while (off < size) {
    ssize_t n = write(fd, data + off, size - off);
    if (n <= 0) abort();
    off += (size_t)n;
  }
  close(fd);

  // The fake loaded image: just the ELF header, copied from the input (zero-padded).
  static ElfW(Ehdr) ehdr;
  memset(&ehdr, 0, sizeof(ehdr));
  memcpy(&ehdr, data, size < sizeof(ehdr) ? size : sizeof(ehdr));

  // One PT_LOAD at vaddr 0, and no PT_DYNAMIC, so xDL skips the in-memory .dynsym path.
  static ElfW(Phdr) phdr;
  memset(&phdr, 0, sizeof(phdr));
  phdr.p_type = PT_LOAD;
  phdr.p_vaddr = 0;
  phdr.p_memsz = FAKE_IMAGE_SIZE;

  struct dl_phdr_info info;
  memset(&info, 0, sizeof(info));
  info.dlpi_name = g_path;
  info.dlpi_addr = (ElfW(Addr))&ehdr;
  info.dlpi_phdr = &phdr;
  info.dlpi_phnum = 1;

  void *handle = xdl_open2(&info);
  if (NULL == handle) return 0;

  // The cache is a list of handles; seeding it with ours makes xdl_addr4 use it.
  void *cache = handle;
  xdl_info_t xi;
  uintptr_t probe = (uintptr_t)&ehdr + (uintptr_t)(ehdr.e_entry % FAKE_IMAGE_SIZE);
  if (xdl_addr4((void *)probe, &xi, &cache, XDL_DEFAULT) && NULL != xi.dli_sname) {
    // Touch the whole name: it points into the file's .strtab.
    volatile size_t len = strlen(xi.dli_sname);
    (void)len;
  }
  xdl_addr_clean(&cache);  // frees handle
  return 0;
}
