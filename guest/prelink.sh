#!/bin/bash
# prelink.sh OUT.o INPUT...: links guest objects and archives with the patched musl into one relocatable object whose only
# global symbol is lx_guest_entry, so that the guest's libc and newlib never meet. main() has to be in one of the .o files.
# Whatever stays undefined is listed at the end; the Horizon side has to supply it (__lx_syscall and friends are the layer).
#
#   MUSL=folder     from setup-musl.sh (build/musl)
#   RODATA_RW=1     for guests whose .rodata holds absolute pointers (GraalVM images): Horizon maps .rodata read-only
set -e
[ $# -ge 2 ] || { sed -n '2,8s/^# \{0,1\}//p' "$0"; exit 1; }
H=$(dirname "$(readlink -f "$0")"); MUSL=${MUSL:-$H/../build/musl}; X=aarch64-linux-gnu-
OUT=$1; shift
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
"$MUSL/bin/musl-gcc" -O2 -fPIE -c "$H/lx_entry.c" -o "$T/lx_entry.o"
IN=()
for f; do
  case $f in
    *.o) g=$T/${#IN[@]}.o; ${X}objcopy --redefine-sym main=lx_guest_main "$f" "$g"; IN+=("$g") ;;
    *) IN+=("$f") ;;
  esac
done
${X}ld -r --unique='.text*' -o "$T/guest.o" "$T/lx_entry.o" "${IN[@]}" "$MUSL/lib/libc.a" "$(${X}gcc -print-libgcc-file-name)"
# constructors move to sections of their own: newlib's crt0 must not run them before musl is up
REN=($(${X}readelf -SW "$T/guest.o" | grep -oE '\.(init|fini)_array[.0-9]*' | sort -u |
       sed -E 's/^\.(init|fini)_array(.*)$/--rename-section .\1_array\2=lx_\1_array/'))
[ -z "$RODATA_RW" ] || REN+=(--rename-section .rodata=.data.rel.ro,alloc,load,contents,data)
${X}objcopy "${REN[@]}" --redefine-sym __fini_array_start=__start_lx_fini_array \
  --redefine-sym __fini_array_end=__stop_lx_fini_array --keep-global-symbol=lx_guest_entry "$T/guest.o" "$OUT"
echo "undefined: $(${X}nm -u "$OUT" | awk '{print $2}' | sort | tr '\n' ' ')"
