#!/usr/bin/env bash
# Builds CUTFORGE, the video editor (stdlib/cutforge): one program, all PARENA, `main` included.
#
#   scripts/build_cutforge.sh windows <out-dir>     cutforge.exe (+ SDL2.dll), and cutforge_windows.zip
#   scripts/build_cutforge.sh linux   <out-dir>     cutforge, the development build (no MP4: that is Windows' own codec)
#
# parena build -> LLVM IR -> opt -> llc -> an object file -> a linker. No C is compiled. Needs LLVM 18 (opt, llc: LLVM_BIN, default
# /usr/lib/llvm-18/bin) and, for windows, mingw-w64's gcc as the linker and SDL2's mingw development files (SDL2_MINGW = the folder with
# bin/SDL2.dll and lib/); for linux, gcc as the linker and libsdl2-dev.
set -euo pipefail
cd "$(dirname "$0")/.."
WHAT="${1:?usage: build_cutforge.sh windows|linux <out-dir>}"; OUT="${2:?usage: build_cutforge.sh windows|linux <out-dir>}"
BIN="${LLVM_BIN:-/usr/lib/llvm-18/bin}"
PARENA="${PARENA_BIN:-./.parena-bootstrap}"
[ -x "$PARENA" ] || make .parena-bootstrap >/dev/null
mkdir -p "$OUT"; W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT
case "$WHAT" in
  windows) PLAT=stdlib/cutforge/cf_win.prn;   TRIPLE=x86_64-pc-windows-gnu; PIC= ;;
  linux)   PLAT=stdlib/cutforge/cf_posix.prn; TRIPLE=x86_64-pc-linux-gnu;   PIC=-relocation-model=pic ;;
  *) echo "windows or linux, not '$WHAT'" >&2; exit 2 ;;
esac
mapfile -t SRC < <(grep -v '^#' stdlib/cutforge/MODULES | grep -v '^$' | sed "s#^PLATFORM\$#$PLAT#")
cat "${SRC[@]}" > "$W/cutforge.prn"
"$PARENA" build "$W/cutforge.prn" -o "$W/cutforge.native.ll" >/dev/null
# x86-64-v2 (SSE4.1): every PC that can run Windows 10 in practice, and every one that can run 11
"$BIN/opt" -mtriple="$TRIPLE" -mcpu=x86-64-v2 -internalize-public-api-list=main -passes='internalize,default<O2>' "$W/cutforge.native.ll" -o "$W/cutforge.bc"
"$BIN/llc" -O2 -mcpu=x86-64-v2 $PIC -filetype=obj "$W/cutforge.bc" -o "$W/cutforge.o"
if [ "$WHAT" = windows ]; then
  : "${SDL2_MINGW:?set SDL2_MINGW to SDL2-2.x/x86_64-w64-mingw32}"
  RES=""
  if [ -f assets/cutforge/cutforge.rc ]; then x86_64-w64-mingw32-windres -I assets/cutforge assets/cutforge/cutforge.rc "$W/res.o"; RES="$W/res.o"; fi
  x86_64-w64-mingw32-gcc "$W/cutforge.o" $RES -o "$OUT/cutforge.exe" -s -mwindows -static-libgcc \
    -L"$SDL2_MINGW/lib" -lSDL2.dll -lole32 -lcomdlg32 -lshell32 -luser32
  cp "$SDL2_MINGW/bin/SDL2.dll" "$OUT/"
  # the music that comes with it (the Music button): CUTFORGE_MUSIC = a folder of COZYTOWN's seven songs, scripts/cutforge_music.sh makes one
  if [ -n "${CUTFORGE_MUSIC:-}" ]; then rm -rf "$OUT/music"; mkdir -p "$OUT/music"; cp "$CUTFORGE_MUSIC"/CozyTown*.mp3 "$OUT/music/"; fi
  cp stdlib/cutforge/README-WINDOWS.txt "$OUT/README.txt"; cp stdlib/cutforge/FONTS.txt "$OUT/FONTS.txt"
  (cd "$OUT" && rm -f cutforge_windows.zip && zip -q cutforge_windows.zip cutforge.exe SDL2.dll README.txt FONTS.txt && { [ ! -d music ] || zip -qr cutforge_windows.zip music; })
  echo "built $OUT/cutforge.exe ($(wc -c < "$OUT/cutforge.exe") bytes)"
else
  gcc "$W/cutforge.o" -o "$OUT/cutforge" -lSDL2 -lm
  echo "built $OUT/cutforge ($(wc -c < "$OUT/cutforge") bytes)"
fi
