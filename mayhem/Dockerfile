# syntax=docker/dockerfile:1.7
#
# Commit image for xDL (hexhacking/xDL), an Android-only dlopen/dlsym/dladdr replacement.
# The upstream build is Gradle + NDK; mayhem/build.sh compiles xDL's five C files directly
# against a small <android/api-level.h> shim instead.
FROM ghcr.io/savantenvs/base:20261023

ARG COMMIT
ARG REPO_URL
ARG SOURCE_DATE_EPOCH
ARG SANITIZER_FLAGS
ARG COVERAGE_FLAGS=
ARG MAYHEM_JOBS=

# xDL's .gnu_debugdata reader (xdl_lzma.c) decompresses with the 7-Zip LZMA SDK's XzUnpacker,
# which it looks up in Android's system library /system/lib64/liblzma.so (a hard-coded path).
# Install that library: the LZMA SDK C sources, pinned by release + sha256, kept under
# /opt/toolchains/deps/lzma-sdk-24.09/src, built uninstrumented with DWARF 3. It has to be a
# shared object at that exact path, because xDL looks it up by pathname among the loaded
# libraries (the harness dlopens it first). It lives outside /opt/toolchains, like any system
# library. PF_W is cleared on its PT_DYNAMIC so glibc leaves .dynamic unrelocated, as bionic
# does; see mayhem/lzma/clear-dynamic-pfw.py.
USER root
ARG LZMA_SDK_VER=24.09
ARG LZMA_SDK_SHA256=49c05169f49572c1128453579af1632a952409ced028259381dac30726b6133a
COPY --chown=0:0 mayhem/lzma/clear-dynamic-pfw.py /opt/toolchains/deps/lzma-sdk-24.09/clear-dynamic-pfw.py
RUN d=/opt/toolchains/deps/lzma-sdk-${LZMA_SDK_VER} && mkdir -p "$d/src" /tmp/lz /system/lib64 \
 && curl -fsSL -o /tmp/lz/src.tar.xz \
      "https://github.com/ip7z/7zip/releases/download/${LZMA_SDK_VER}/7z$(echo ${LZMA_SDK_VER} | tr -d .)-src.tar.xz" \
 && echo "${LZMA_SDK_SHA256}  /tmp/lz/src.tar.xz" | sha256sum -c - \
 && tar -xJf /tmp/lz/src.tar.xz -C "$d/src" C DOC \
 && cd "$d/src/C" \
 && clang -shared -fPIC -O2 -g -gdwarf-3 -DZ7_ST -o /system/lib64/liblzma.so \
      Xz.c XzDec.c XzCrc64.c XzCrc64Opt.c 7zCrc.c 7zCrcOpt.c LzmaDec.c Lzma2Dec.c \
      Bra.c Bra86.c BraIA64.c Delta.c Sha256.c Sha256Opt.c CpuArch.c Alloc.c \
 && python3 "$d/clear-dynamic-pfw.py" /system/lib64/liblzma.so \
 && cd / && rm -rf /tmp/lz && chmod -R a+rX "$d" /system

USER mayhem
WORKDIR /mayhem
COPY --chown=2000:2000 . /mayhem

RUN if [ -x /opt/mayhem/ccache/prefill ]; then /opt/mayhem/ccache/prefill bash mayhem/build.sh; \
    else bash mayhem/build.sh; fi

RUN if [ -f mayhem/test.sh ]; then bash mayhem/test.sh; else echo "no mayhem/test.sh — repo ships no functional tests"; fi

LABEL org.opencontainers.image.source="${REPO_URL}" \
      org.opencontainers.image.revision="${COMMIT}" \
      rlenv.tier="commit" \
      rlenv.source_date_epoch="${SOURCE_DATE_EPOCH}" \
      rlenv.user="mayhem"

USER mayhem
WORKDIR /mayhem
