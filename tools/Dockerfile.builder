# Throwaway builder image for the "exotic" OSHash implementations whose
# toolchains we don't keep on the host. Built on ubuntu:22.04 so the resulting
# binaries are glibc-compatible with the host; we static-link where possible so
# they run after this image is removed. See tools/build_docker_langs.sh.
FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive
RUN sed -i 's/^# deb /deb /' /etc/apt/sources.list && \
    apt-get update -qq && \
    apt-get install -y -qq --no-install-recommends \
        build-essential \
        patchelf \
        libssl-dev \
        curl ca-certificates clang \
        gnat \
        gambc \
        gobjc libobjc-11-dev \
        gnucobol \
        polyml libpolyml-dev \
        gm2 \
        algol68g \
        gforth \
        gnu-smalltalk \
        gprolog \
        regina-rexx \
        racket \
    && rm -rf /var/lib/apt/lists/* && \
    ln -sf /usr/lib/gcc/x86_64-linux-gnu/10/adalib/libgnat.a \
           /usr/lib/gcc/x86_64-linux-gnu/10/adalib/libgnat-10.a

COPY tools/fetch.sh /usr/local/bin/fetch

# Pony (ponyc) — downloaded prebuilt toolchain. 0.65.0 is the last release that
# ships an ubuntu22.04 build.
RUN fetch https://github.com/ponylang/ponyc/releases/download/0.65.0/ponyc-x86-64-unknown-linux-ubuntu22.04.tar.gz \
        5c41c1faca596668bd6fd07748b8eb45ae67822c03051f127aceeb5b34c763da /opt/pony && \
    ln -s "$(find /opt/pony -name ponyc -type f | head -1)" /usr/local/bin/ponyc

# Odin — downloaded prebuilt toolchain (uses clang to link)
RUN fetch https://github.com/odin-lang/Odin/releases/download/dev-2026-12/odin-linux-amd64-dev-2026-12.tar.gz \
        ba6a84b22abf05827792352b859a573ddca5c25c7fd1743ca9194609b11fec01 /opt/odin && \
    ln -s /opt/odin/odin /usr/local/bin/odin
