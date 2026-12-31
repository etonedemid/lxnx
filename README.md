# lxnx

A Linux layer for Nintendo Switch homebrew. A program built for Linux on aarch64 is linked into an NRO together with a
patched musl, and its system calls are answered with libnx instead of a kernel.

It was written for [zomboid-switch](https://github.com/etonedemid/zomboid-switch) (GraalVM native image and box64) and
also runs [minecraft-switch](https://github.com/etonedemid/minecraft-switch).

## What it covers

- Files: "/" is a folder on the SD card. `/dev/null`, `/dev/urandom`, `/proc/cpuinfo` and `/proc/self/maps` exist, and
  a split tar in `xfer/game.tar.00`, `.01` ... appears read-only as `/game`.
- Memory: `mmap` and friends. Reservations from 64 MiB up to about 750 MiB only take address space until they are
  committed.
- Threads: libnx threads behind `clone`, futexes on the address arbiter, thread-local storage.
- Pipes, eventfd, epoll and poll inside the process, clocks, random numbers.
- `lx_jit_reserve()`: memory for a JIT, mapped twice (RW and RX).
- Sound: the part of ALSA that FMOD uses, and `/dev/dsp`.
- With `GL=1`: GLFW 3.4 on Mesa EGL, with controllers, touch screen and USB keyboard, and the frame rate for overlays
  such as Status Monitor (through SaltyNX).

## What it does not

- Signals are accepted and ignored, so a bad memory access is a crash.
- No other processes (`fork` fails) and no sockets.
- No shared libraries: everything is linked statically.
- `mprotect` commits memory but does not protect it, and shared file mappings are not written back.

## Example

Needs devkitPro with `switch-dev`, and `aarch64-linux-gnu-gcc`.

```
export DEVKITPRO=/opt/devkitpro
example/build.sh
```

This builds musl and then `build/hello/hello.nro` from `example/hello.c`, an ordinary Linux program that checks files,
memory, threads and epoll. It shows nothing on the screen: the result is in `sdmc:/hello/lx.log`.

The two ports above run on real consoles with the version of this code in zomboid-switch. This repository is the same
code with the Zomboid parts taken out, and so far it has only been run in Ryujinx and Switch OLED.

## Your own program

```
build/musl/bin/musl-gcc -O2 -fPIE -c program.c -o program.o
guest/prelink.sh build/program.guest.o program.o libwhatever.a
make NAME=program GUEST=build/program.guest.o
```

Compile everything with `-fPIE`. `Makefile` lists the other settings, and the end of `src/lx.h` shows how to run code of
your own before the program starts.

Files in the root folder on the SD card (`sdmc:/NAME` by default):

- `args.txt`: arguments, one per line, starting with the program name. `@cwd=/folder` sets the working directory.
- `lx.log`: output of the program and the layer. `h.log`: stderr of the Switch side, such as Mesa.
- `profile` (empty file): writes the hottest call stacks to `prof.txt` every 10 seconds.
- `crashnow` (empty file, created while it runs): crashes on purpose, so Atmosphère writes a report with every thread.

## Credits

[libnx](https://github.com/switchbrew/libnx), devkitPro and [musl](https://musl.libc.org). `guest/musl-nx.patch` contains
parts of musl, which is under the MIT license, copyright 2005-2020 Rich Felker, et al.
