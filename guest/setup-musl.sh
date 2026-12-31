#!/bin/bash
# setup-musl.sh [folder]: fetches musl 1.2.5, patches it for the layer and builds it into folder (build/musl).
# bin/musl-gcc compiles guest code, lib/libc.a is what prelink.sh links in.
set -e
cd "$(dirname "$(readlink -f "$0")")/.."
OUT=$(realpath -m "${1:-build/musl}") PATCH=$PWD/guest/musl-nx.patch
mkdir -p build && cd build
[ -f musl-1.2.5.tar.gz ] || curl -fLO https://musl.libc.org/releases/musl-1.2.5.tar.gz
echo "a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4  musl-1.2.5.tar.gz" | sha256sum -c --quiet
rm -rf musl-src && mkdir musl-src && tar xf musl-1.2.5.tar.gz -C musl-src --strip-components=1
patch -s -d musl-src -p1 < "$PATCH"
cd musl-src
CFLAGS="-fPIE -O2" ./configure --target=aarch64 CROSS_COMPILE=aarch64-linux-gnu- --prefix="$OUT" --disable-shared >/dev/null
make -s -j"$(nproc)" && make -s install
echo "musl is in $OUT"
