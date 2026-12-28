#!/usr/bin/env bash
# Builds URD, the time series database (stdlib/tsdb): one program, all PARENA, `main` included.
#   scripts/build_urd.sh linux|windows <out-dir>
# parena build -> LLVM IR -> opt -> llc -> an object file -> a linker. No C is compiled. Needs LLVM 18 (LLVM_BIN, default /usr/lib/llvm-18/bin) and gcc as the
# linker; for windows, mingw-w64's. PARENA_BIN: the compiler, default ./.parena-bootstrap.
set -euo pipefail
cd "$(dirname "$0")/.."
WHAT="${1:?usage: build_urd.sh linux|windows <out-dir>}"; OUT="${2:?usage: build_urd.sh linux|windows <out-dir>}"
BIN="${LLVM_BIN:-/usr/lib/llvm-18/bin}"; PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
mkdir -p "$OUT"; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
case "$WHAT" in
  windows) PLAT=stdlib/tsdb/urd_win.prn;   TRIPLE=x86_64-pc-windows-gnu; PIC= ;;
  linux)   PLAT=stdlib/tsdb/urd_posix.prn; TRIPLE=x86_64-pc-linux-gnu;   PIC=-relocation-model=pic ;;
  *) echo "linux or windows, not '$WHAT'" >&2; exit 2 ;;
esac
mapfile -t SRC < <(grep -v '^#' stdlib/tsdb/MODULES | grep -v '^$' | sed "s#^PLATFORM\$#$PLAT#")
cat "${SRC[@]}" > "$W/urd.prn"
"$PARENA" build "$W/urd.prn" -o "$W/urd.native.ll" >/dev/null
"$BIN/opt" -mtriple="$TRIPLE" -mcpu=x86-64-v2 -internalize-public-api-list=main -passes='internalize,default<O2>' "$W/urd.native.ll" -o "$W/urd.bc"
"$BIN/llc" -O2 -mcpu=x86-64-v2 $PIC -filetype=obj "$W/urd.bc" -o "$W/urd.o"
if [ "$WHAT" = windows ]; then
  # a manifest that says its strings are UTF-8 (Windows 10 1903 and later), so names of files and questions may have any letters in them
  cat > "$W/urd.manifest" <<'M'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0"><assemblyIdentity type="win32" name="parena.urd" version="1.0.0.0"/>
<application xmlns="urn:schemas-microsoft-com:asm.v3"><windowsSettings><activeCodePage xmlns="http://schemas.microsoft.com/SMI/2019/WindowsSettings">UTF-8</activeCodePage></windowsSettings></application></assembly>
M
  (cd "$W" && echo '1 24 "urd.manifest"' > urd.rc && x86_64-w64-mingw32-windres urd.rc urd.res.o)
  x86_64-w64-mingw32-gcc "$W/urd.o" "$W/urd.res.o" -o "$OUT/urd.exe" -s -static-libgcc; echo "built $OUT/urd.exe ($(wc -c < "$OUT/urd.exe") bytes)"
else gcc "$W/urd.o" -o "$OUT/urd" -s; echo "built $OUT/urd ($(wc -c < "$OUT/urd") bytes)"; fi
