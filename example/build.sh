#!/bin/bash
# build.sh: example/hello.c, an ordinary Linux program, as build/hello/hello.nro
set -e
cd "$(dirname "$(readlink -f "$0")")/.."
[ -f build/musl/lib/libc.a ] || guest/setup-musl.sh
build/musl/bin/musl-gcc -O2 -Wall -fPIE -c example/hello.c -o build/hello.o
guest/prelink.sh build/hello.guest.o build/hello.o
make NAME=hello TITLE="lxnx hello" GUEST=build/hello.guest.o DEFINES='-DLX_ARENA_SIZE="(64ul << 20)"'
