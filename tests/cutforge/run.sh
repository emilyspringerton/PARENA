#!/usr/bin/env bash
# CUTFORGE's tests: tests/cutforge/run.sh <command that runs cutforge ...>
#   tests/cutforge/run.sh /tmp/cf/cutforge              the Linux build
#   tests/cutforge/run.sh ./cutforge.exe                on Windows (Git Bash)
#   SYNC_MS=25 tests/cutforge/run.sh wine cutforge.exe  under Wine. Its Media Foundation has no H.264 encoder (MP4 export is skipped), and it takes
#                                                       the 21 ms AAC lead-in out itself, which Windows does not
# Needs ffmpeg and ffprobe, which make the media and judge the pictures and sound; nothing here compares CUTFORGE only with itself.
#
# --script words: import P | open P | save P | press X Y | double X Y | move X Y | release | key SDLKEY | ctrl SDLKEY | type TEXT |
#                 goto TICKS | size W H SCALE | thumbs | fit | shot P.ppm | show | looked (a rough cut, to its end)
set -uo pipefail
[ $# -ge 1 ] || { echo "usage: run.sh <cutforge>" >&2; exit 2; }
CF=("$@"); HERE="$(cd "$(dirname "$0")" && pwd)"
D="$(mktemp -d)"; [ -n "${KEEP:-}" ] || trap 'rm -rf "$D"' EXIT; cd "$D"
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; [ -z "${GITHUB_ACTIONS:-}" ] || echo "::error title=CUTFORGE::$1"; }
is()  { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got '$2', wanted '$3'"; fi; }
cf()  { "${CF[@]}" "$@" 2>/dev/null | tr -d '\r'; return "${PIPESTATUS[0]}"; }
ff()  { ffmpeg -nostdin -v error -y "$@"; }
psnr() { ffmpeg -nostdin -v info -i "$1" -i "$2" -lavfi "[0]format=rgb24[a];[1]format=rgb24[b];[a][b]psnr" -f null - 2>&1 | sed -n 's/.*average:\([^ ]*\).*/\1/p' | tail -1 | sed 's/inf/99/'; }
atleast() { local v; v="$(psnr "$2" "$3")"; if awk -v a="${v:-0}" -v b="$4" 'BEGIN{exit !(a+0>=b+0)}'; then ok "$1 ($v dB)"; else bad "$1: ${v:-nothing} dB, wanted $4"; fi; }
field() { sed -n "s/^$1 //p" | head -1; }
# which picture of a file (within 6 of n) x.ppm looks most like: for a wrong seek, how wrong
nearest() { local best=-1 bv=0 k v; for ((k=$3>6?$3-6:0; k<=$3+6; k++)); do frame "$2" $k near.ppm "$4"; v="$(psnr "$1" near.ppm)"; if awk -v a="${v:-0}" -v b="$bv" 'BEGIN{exit !(a+0>b+0)}'; then bv=$v; best=$k; fi; done; echo "$best ($bv dB)"; }
frame() { ff -i "$1" -vf "select=eq(n\,$2)${4:-}" -frames:v 1 "$3"; }
# loudness of one tone (Hz) in a stretch of a file, dB
tone() { ffmpeg -nostdin -v info -ss "$2" -t "$3" -i "$1" -vn -af "bandpass=f=$4:width_type=h:w=30,bandpass=f=$4:width_type=h:w=30,volumedetect" -f null - 2>&1 | sed -n 's/.*mean_volume: \([-0-9.]*\) dB.*/\1/p'; }
loud()  { local v; v="$(tone "$2" "$3" "$4" "$5")"; if awk -v a="${v:--99}" 'BEGIN{exit !(a+0>-40)}'; then ok "$1 ($v dB)"; else bad "$1: ${v:-nothing} dB, wanted it heard"; fi; }
quiet() { local v; v="$(tone "$2" "$3" "$4" "$5")"; if awk -v a="${v:-0}" 'BEGIN{exit !(a+0<-45)}'; then ok "$1 ($v dB)"; else bad "$1: ${v:-nothing} dB, wanted silence"; fi; }

# picture against sound: a film that is black and silent but for one white, loud moment. How many ms the sound is late (negative: early)
lag() { local p a
  p="$(ffmpeg -nostdin -v info -i "$1" -vf "blackdetect=d=0.3:pix_th=0.4" -an -f null - 2>&1 | sed -n 's/.*black_end:\([0-9.]*\).*/\1/p' | head -1)"
  a="$(ffmpeg -nostdin -v info -i "$1" -vn -af "silencedetect=n=-30dB:d=0.3" -f null - 2>&1 | sed -n 's/.*silence_end: \([0-9.]*\).*/\1/p' | head -1)"
  awk -v p="${p:-99}" -v a="${a:-0}" 'BEGIN{printf "%d", (a-p)*1000}'; }
near() { if [ "$2" -ge $((-$3)) ] && [ "$2" -le "$3" ]; then ok "$1 ($2 ms)"; else bad "$1: the sound is $2 ms late, wanted within $3"; fi; }

echo "== media"
ff -f lavfi -i "mandelbrot=s=1280x720:r=30:start_scale=2" -f lavfi -i "sine=330:r=48000" -t 6 -c:v mjpeg -q:v 3 -pix_fmt yuvj420p -c:a pcm_s16le "beach day.avi"
ff -f lavfi -i "testsrc2=s=640x480:r=25:d=5" -f lavfi -i "sine=600:r=44100:d=5" -c:v mjpeg -q:v 3 -pix_fmt yuvj422p -c:a pcm_s16le kids.avi
ff -f lavfi -i "gradients=s=1200x1600:c0=orange:c1=purple:d=1:r=1" -frames:v 1 -q:v 2 -pix_fmt yuvj420p photo.jpg
ff -f lavfi -i "testsrc2=s=1280x720:d=1:r=1" -frames:v 1 -pix_fmt rgb24 logo.png
ff -f lavfi -i "testsrc2=s=1280x720:d=1:r=1" -frames:v 1 -pix_fmt pal8 pal.png
ff -f lavfi -i "sine=220:r=44100:d=14" -ac 2 music.wav

echo "== reading files"
is "AVI: length in ticks"  "$(cf --probe 'beach day.avi' | field ticks)" 3600
is "AVI: 25 fps, 44.1 kHz" "$(cf --probe kids.avi | grep -E '^(ticks|rate)' | tr '\n' ' ')" "ticks 3000 rate 44100 "
is "WAV: length"           "$(cf --probe music.wav | field ticks)" 8400
is "JPEG is a photo"       "$(cf --probe photo.jpg | field kind)" 2
echo "not a film" > junk.mp4; cf --probe junk.mp4 >/dev/null; is "a file it cannot read is refused" "$?" 1
one() { printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 %s\nclip 0 0 2400 100 0 0 0 0\n' "$1" > one.cut; cf --frame one.cut "$2" one.ppm >/dev/null; }
one logo.png 0;        ff -i logo.png -pix_fmt rgb24 ref.ppm; atleast "PNG, RGB: every pixel" one.ppm ref.ppm 90
one pal.png 0;         ff -i pal.png  -pix_fmt rgb24 ref.ppm; atleast "PNG, palette: every pixel" one.ppm ref.ppm 90
one "beach day.avi" 1100; frame "beach day.avi" 55 ref.ppm; atleast "motion JPEG: the right frame" one.ppm ref.ppm 38

echo "== editing, with the mouse and the keys"
cat > edit.txt <<'E'
size 1360 840 100
import beach day.avi
import kids.avi
import photo.jpg
import music.wav
thumbs
press 60 100
move 200 400
move 300 690
release
press 380 100
move 400 600
move 900 690
release
press 220 100
move 400 600
move 350 690
release
fit
press 60 210
move 100 500
move 40 780
release
goto 1800
key 115
key 8
ctrl 122
show
press 700 690
release
press 220 586
release
press 220 586
release
goto 1500
press 330 586
release
type Hello, Zoë
key 13
save a.cut
E
cf --script - edit.txt > edit.out
sed '/^playhead/,/^undo/d' edit.out > edit.got
cat > edit.want <<'E'
clip 0 0 3600 100 0 0 0 0 0
clip 1 0 3000 100 0 0 0 0 3600
clip 2 0 2400 100 0 0 0 0 6600
sound 3 0 1800 100 0 0 0 0 0
sound 3 1800 8400 100 1800 0 0 0 0
E
is "drag in, drop between, split a sound, delete, undo" "$(cat edit.got)" "$(cat edit.want)"
is "a dissolve pulls the clips together, a title is typed" "$(grep -E '^(clip|title)' a.cut | tr '\n' '|')" "clip 0 0 3600 100 0 0 0 0|clip 1 0 3000 100 600 0 0 0|clip 2 0 2400 100 0 0 0 0|title 1500 1800 0 100 0 Hello, Zoë|"
printf 'save b.cut\n' > s.txt; cf --script a.cut s.txt; is "a project loads and saves the same" "$(cat b.cut)" "$(cat a.cut)"
# trimming: the first clip's end back by 60 px at 60 px/s = 600 ticks; what follows closes up, and the title rides along. Then undo and redo.
cat > trim.txt <<'E'
size 1360 840 100
press 370 700
move 340 700
move 310 700
release
show
ctrl 122
show
ctrl 121
show
E
printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 beach day.avi\nclip 0 0 3600 100 0 0 0 0\nclip 0 0 3600 100 0 0 0 0\ntitle 4200 600 0 100 0 x\n' > t.cut
cf --script t.cut trim.txt | grep -E "^(clip|title)" | cut -d' ' -f1-4 | tr '\n' '|' > trim.got
is "trim, ripple, undo, redo" "$(cat trim.got)" "clip 0 0 3000|clip 0 0 3600|title 3600 600 0|clip 0 0 3600|clip 0 0 3600|title 4200 600 0|clip 0 0 3000|clip 0 0 3600|title 3600 600 0|"
printf 'CUTFORGE 1\nmedia 0 gone.avi\nmedia 1 kids.avi\nclip 0 0 600 100 0 0 0 0\nclip 1 0 600 100 0 0 0 0\n' > gone.cut
printf 'show\n' > s.txt; is "a missing file keeps its place" "$(cf --script gone.cut s.txt | grep -c ^clip)" 2
echo "rubbish" > r.cut; cf --render r.cut r.avi >/dev/null; is "a file that is not a project is refused" "$?" 2
cf --shot a.cut 1360x840 ui.ppm; is "the window draws" "$(head -c 15 ui.ppm)" "P6 1360 840 255"

echo "== a rough cut"
# talk (loud) at 5-10, 20-24 and 60-75 s over a hum that never stops; a click at 30 s; the picture goes black at 60 s
hum() { echo "aevalsrc='(0.01+0.5*($1))*sin(2*PI*300*t)':s=16000:d=$2"; }
wavy="geq=lum='128+100*sin(X/20+T)':cb=128:cr=128"
ff -f lavfi -i "nullsrc=s=160x120:r=5:d=80,$wavy" -f lavfi -i "$(hum 'between(t,5,10)+between(t,20,24)+between(t,30,30.4)+between(t,60,75)' 80)" \
   -vf "drawbox=c=black:t=fill:enable='gte(t,58)'" -c:v mjpeg -q:v 4 -pix_fmt yuvj420p -c:a pcm_s16le "talk 2026-01-02 10-00-00.avi"
# no sound: moving 0-12, still to 30, moving to 40, still to 45, moving to 50. It is looked at every two seconds, so what is kept begins at 28
ff -f lavfi -i "nullsrc=s=160x120:r=5:d=12,$wavy,tpad=stop_mode=clone:stop_duration=18" -f lavfi -i "nullsrc=s=160x120:r=5:d=10,$wavy,tpad=stop_mode=clone:stop_duration=5" -f lavfi -i "nullsrc=s=160x120:r=5:d=5,$wavy" \
   -filter_complex "[0][1][2]concat=n=3" -c:v mjpeg -q:v 4 -pix_fmt yuvj420p "Screen Recording 2026-01-01 235959.avi"
cksum talk*.avi Screen*.avi > sums.txt
cf --rough rough.cut --quiet 2 --still 10 --parts 0 "talk 2026-01-02 10-00-00.avi" "Screen Recording 2026-01-01 235959.avi" > rough.txt; is "it says it is done" "$?" 0
is "still, quiet, black and a click are left out; the older recording comes first" "$(grep ^clip rough.cut | tr '\n' '|')" \
   "clip 1 0 7600 100 0 0 300 0|clip 1 16500 30000 100 0 0 0 300|clip 0 2700 6400 100 0 0 300 0|clip 0 11700 14800 100 0 0 0 300|"
is "the recordings are as they were" "$(cksum talk*.avi Screen*.avi)" "$(cat sums.txt)"
printf 'show\n' > s.txt; is "the rough cut opens like any other project" "$(cf --script rough.cut s.txt | grep -c ^clip)" 4
cp rough.cut worked.cut; cf --rough worked.cut --parts 0 kids.avi >/dev/null; is "a .cut that is there is not written over" "$? $(cmp worked.cut rough.cut && echo same)" "2 same"
cf --rough kids.avi talk*.avi >/dev/null; is "nor a video given in its place" "$? $(cf --probe kids.avi | field ticks)" "2 3000"
cf --render rough.cut rough.avi >/dev/null; is "and renders: as long as its clips" "$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 rough.avi | tr -d '\r')" 1395
# the button asks what to leave out (here: quiet too), then cuts. What is on the timeline stays, one undo takes the rough cut back, and videos already used are not used twice
printf 'CUTFORGE 1\nmedia 0 kids.avi\nmedia 1 talk 2026-01-02 10-00-00.avi\nclip 0 0 600 100 0 0 0 0\n' > btn.cut
printf 'size 1360 840 100\npress 400 586\nrelease\npress 786 437\nrelease\npress 829 511\nrelease\nlooked\nshow\npress 400 586\nrelease\nshow\nctrl 122\nshow\n' > s.txt
is "the button adds to the timeline, once, and undo takes it back" "$(cf --script btn.cut s.txt | grep ^clip | cut -d' ' -f1-4 | tr '\n' '|')" \
   "clip 0 0 600|clip 1 2700 6400|clip 1 11700 14800|clip 0 0 600|clip 1 2700 6400|clip 1 11700 14800|clip 0 0 600|"
printf 'size 1360 840 100\npress 400 586\nrelease\nkey 27\nlooked\npress 400 586\nrelease\npress 829 511\nrelease\nkey 27\nlooked\nshow\n' > s.txt
is "Escape stops it and nothing has changed" "$(cf --script btn.cut s.txt | grep -c ^clip)" 1
# 300 stretches of talk do not fit a timeline of 256 clips: pauses stay in, and nothing of the end is lost
ff -f lavfi -i "color=c=gray:s=32x32:r=1:d=1200" -f lavfi -i "aevalsrc='(0.01+0.5*lt(mod(t,4),1.6))*sin(2*PI*300*t)':s=8000:d=1200" -c:v mjpeg -pix_fmt yuvj420p -c:a pcm_s16le many.avi
cf --rough many.cut --quiet 2 --parts 0 many.avi >/dev/null; is "too many pieces are joined until they fit" "$(grep -c ^clip many.cut) $(tail -1 many.cut | cut -d' ' -f3)" "256 717300"
# as it comes, quiet stays in: only the black end goes
cf --rough plain.cut --parts 0 "talk 2026-01-02 10-00-00.avi" >/dev/null; is "quiet is kept unless asked" "$(grep ^clip plain.cut)" "clip 0 0 34800 100 0 0 300 300"
# a loading screen (a painting between bands of stone, a bar low in the middle) at 10-21 s, and at 30-45 s a map that stands just as still: only
# the loading screen goes, and half a second on either side of it
move2="geq=lum='128+100*sin(X/20+T*3)':cb=128:cr=128"
screen() { echo "color=c=0x80746c:s=320x180:r=30:d=11,drawbox=x=0:y=28:w=320:h=124:c=$1:t=fill,drawbox=x=90:y=163:w=140:h=5:c=0x5f7081:t=fill"; }
ff -f lavfi -i "nullsrc=s=320x180:r=30:d=10,$move2" -f lavfi -i "$(screen 0xd29785)" -f lavfi -i "nullsrc=s=320x180:r=30:d=9,$move2" \
   -f lavfi -i "color=c=0xc8b070:s=320x180:r=30:d=15,drawbox=x=40:y=30:w=90:h=110:c=0x7a6a30:t=fill" -f lavfi -i "nullsrc=s=320x180:r=30:d=5,$move2" \
   -filter_complex "[0][1][2][3][4]concat=n=5,format=yuvj420p" -c:v mjpeg -q:v 3 load.avi
cf --rough load.cut load.avi > /dev/null; is "a loading screen is left out, a map is not" "$(grep ^clip load.cut | tr '\n' '|')" "clip 0 0 5700 100 0 0 300 0|clip 0 12900 30000 100 0 0 0 300|"
is "its list says where and why" "$(grep 'left out' load-01.txt)" "   left out 0:00:09-0:00:21: loading screens 12 s"
cf --rough keep.cut --loading 0 --parts 0 load.avi >/dev/null; is "or kept, when asked" "$(grep ^clip keep.cut)" "clip 0 0 30000 100 0 0 300 300"
cf --rough stood.cut --still 12 --parts 0 load.avi >/dev/null; is "standing still for longer than asked goes too" "$(grep -c ^clip stood.cut) $(grep ^clip stood.cut | sed -n 3p | cut -d' ' -f3)" "3 26100"
cf --rough x.cut --still load.avi >/dev/null; is "a setting without its number is refused" "$? $([ -e x.cut ] && echo written)" "2 "
# twenty minutes in parts: nothing lost or doubled, none much over five minutes, each ending in a pause, each with its pictures and its list
cf --rough long.cut --still 0 many.avi > long.txt.out; n="$(field parts < long.txt.out)"
is "parts: together the whole, in order, and each ends in a pause" "$(cat long-0?.cut | awk '$1=="clip"{ if($3!=at0||$4-$3>225000||(at0>0&&at0%2400<960)) bad++; at0=$4 } END{print at0, bad+0}')" "720000 0"
is "parts: a project, pictures and a list each, and one list of all" "$n $(ls long-*.cut long-*.jpg long-*.txt | wc -l | tr -d ' ') $(grep -c '^0' long.txt)" "$n $((3*n)) $n"
is "parts: the pictures are one sheet" "$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 long-01.jpg | tr -d '\r')" "1920,1080"
is "the whole cut is not cut up for it" "$(grep ^clip long.cut)" "clip 0 0 720000 100 0 0 300 300"
cp long.cut again.cut; rm long.cut; cf --rough long.cut many.avi >/dev/null; is "parts that are there are not written over" "$? $([ -e long.cut ] && echo written)" "2 "

echo "== the film"
cf --render a.cut film.avi >/dev/null; is "AVI export says it is done" "$?" 0
ffmpeg -nostdin -v error -i film.avi -f null - 2> err.txt; is "ffmpeg reads all of it without a complaint" "$(cat err.txt)" ""
is "AVI: size and frames" "$(ffprobe -v error -select_streams v -show_entries stream=width,height,nb_frames -of csv=p=0 film.avi | tr -d '\r')" "1280,720,420"
frame film.avi 10 x.ppm; frame "beach day.avi" 10 ref.ppm; atleast "a plain frame is the source's" x.ppm ref.ppm 36
for n in 85 165 250 350; do cf --frame a.cut $((n*20)) v.ppm >/dev/null; frame film.avi $n x.ppm; atleast "frame $n is what the viewer shows" x.ppm v.ppm 29; done
loud  "clip 1 is heard"            film.avi 0.5 2 330;  quiet "clip 2 is not, yet"   film.avi 0.5 2 600
loud  "both during the dissolve"   film.avi 5.2 0.6 330; loud  "both during the dissolve (2)" film.avi 5.2 0.6 600
quiet "clip 1 is gone afterwards"  film.avi 6.5 3 330;  loud  "music under all of it" film.avi 10.5 3 220

echo "== what the system decodes"
if ff -f lavfi -i "color=c=gray:s=64x64:d=1:r=30" -c:v libx264 -pix_fmt yuv420p tiny.mp4 && cf --probe tiny.mp4 >/dev/null; then
  ff -i "beach day.avi" -vf "scale=out_color_matrix=bt709:out_range=tv" -colorspace bt709 -color_range tv -c:v libx264 -crf 12 -pix_fmt yuv420p -g 60 -c:a aac clip.mp4
  ff -f lavfi -i "testsrc2=s=1920x1080:r=30:d=4" -f lavfi -i "sine=500:r=44100:d=4" -c:v libx264 -crf 12 -pix_fmt yuv420p -c:a aac hd.mov
  ff -i music.wav -b:a 192k song.mp3
  is "MP4: size, sound"  "$(cf --probe clip.mp4 | grep -E '^(width|height|sound|system)' | tr '\n' ' ')" "width 1280 height 720 sound 1 system 1 "
  bads=0; why=""; for k in $(seq 40); do o="$(cf --probe clip.mp4)"; r=$?; case "$o" in *"width 1280"*"system 1"*) ;; *) bads=$((bads+1)); why="exit $r: $(echo "$o" | tr '\n' ' ')";; esac; done
  is "an MP4 opens 40 times out of 40" "$bads $why" "0 "
  # the sound is listened to up to its end first, and then again from earlier on, for the quiet places to end a part at: going back must not give silence
  ff -i many.avi -vf scale=64:64 -c:v libx264 -pix_fmt yuv420p -ar 48000 -c:a aac many.mp4
  cf --rough back.cut many.mp4 >/dev/null; is "MP4: parts end in a pause (sound, after going back)" "$(cat back-0?.cut | awk '$1=="clip"{ if($3!=at0||(at0>0&&at0%2400<960)) bad++; at0=$4; n++ } END{print (n>3), (at0>=719000), bad+0}')" "1 1 0"
  # the same loading screen and map in H.264: here the file's own table of frame sizes says where the picture froze
  ff -i load.avi -vf "scale=out_range=tv" -color_range tv -c:v libx264 -g 250 -pix_fmt yuv420p load.mp4
  cf --rough load2.cut --parts 0 load.mp4 >/dev/null; is "MP4: a loading screen is left out to the half second, a map is not" "$(grep ^clip load2.cut | tr '\n' '|')" "clip 0 0 5700 100 0 0 300 0|clip 0 12900 30000 100 0 0 0 300|"
  is "MOV: size"         "$(cf --probe hd.mov | grep -E '^(width|height)' | tr '\n' ' ')" "width 1920 height 1080 "
  is "MP3 is a sound"    "$(cf --probe song.mp3 | field kind)" 3
  M=",scale=1280:720:flags=area:in_color_matrix=bt709"
  for n in 0 1 55 105 179; do one clip.mp4 $((n*20)); [ $n -lt 120 ] || { sed -i 's/^clip .*/clip 0 1200 3600 100 0 0 0 0/' one.cut; cf --frame one.cut $((n*20-1200)) one.ppm >/dev/null; }
    frame clip.mp4 $n ref.ppm "$M"; was=$fail; atleast "MP4, going straight to frame $n" one.ppm ref.ppm 36
    [ $was = $fail ] || bad "  it looks like frame $(nearest one.ppm clip.mp4 $n "$M")"; done
  [ $fail = 0 ] || for x in 0 1100; do echo "::notice title=stamps from $x::$(cf --stamps clip.mp4 $x | tr '\n' ',') pts $(ffprobe -v error -select_streams v -show_entries packet=pts_time,dts_time -of csv=p=0 clip.mp4 | tr -d '\r' | head -4 | tr '\n' ' ')"; done
  one hd.mov 900; frame hd.mov 45 ref.ppm "$M"; was=$fail; atleast "1080p MOV, frame 45" one.ppm ref.ppm 26; [ $was = $fail ] || bad "  it looks like frame $(nearest one.ppm hd.mov 45 "$M")"
  printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 clip.mp4\nmedia 1 hd.mov\nmedia 2 song.mp3\nclip 0 600 3000 100 0 0 0 0\nclip 1 300 2000 100 400 0 0 0\nclip 0 0 1000 100 0 0 0 0\nsound 2 0 4000 60 0 0 300 600\n' > mp4.cut
  cf --render mp4.cut m.avi >/dev/null; is "a film from MP4, MOV and MP3" "$?" 0
  for n in 10 115 205; do cf --frame mp4.cut $((n*20)) v.ppm >/dev/null; frame m.avi $n x.ppm; atleast "reading on and going straight there agree, frame $n" x.ppm v.ppm 28; done
  loud "MP4's sound" m.avi 0.5 2 330; loud "MOV's sound" m.avi 4.3 1.3 500; loud "MP3 music" m.avi 0.5 4 220; quiet "and only while they play" m.avi 4.3 1.3 330
  ff -f lavfi -i "color=c=black:s=1280x720:r=30:d=4" -f lavfi -i "aevalsrc='if(between(t,2,2.2),0.7*sin(2*PI*880*t),0)|if(between(t,2,2.2),0.7*sin(2*PI*880*t),0)':s=48000:d=4" \
     -vf "drawbox=c=white:t=fill:enable='between(t,1.99,2.18)'" -c:v libx264 -crf 14 -pix_fmt yuv420p -c:a aac clap.mp4
  printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 clap.mp4\nclip 0 0 2400 100 0 0 0 0\n' > clap.cut; cf --render clap.cut clap.avi >/dev/null
  near "a clap in an MP4 is seen and heard together" "$(lag clap.avi)" "${SYNC_MS:-17}"
  echo "sound: $(cf --stamps clap.mp4 0 | grep -E 'sound|lead' | tr '\n' ' ')"
  [ -z "${GITHUB_ACTIONS:-}" ] || echo "::notice title=clap::$(cf --stamps clap.mp4 0 | grep -E 'sound|lead' | tr '\n' ' ') film $(lag clap.avi) ms"
  sed -i 's/^clip .*/clip 0 600 2400 100 0 0 0 0/' clap.cut; cf --render clap.cut clap2.avi >/dev/null
  near "and after a cut into the middle" "$(lag clap2.avi)" "${SYNC_MS:-17}"
  ff -f lavfi -i "testsrc2=s=1920x1080:r=30:d=120" -f lavfi -i "aevalsrc='if(between(t,60,61),0.8,0.02)*sin(2*PI*440*t)':s=48000:d=120" -c:v libx264 -preset ultrafast -crf 23 -g 250 -pix_fmt yuv420p -c:a aac long.mp4
  t0=$(date +%s); cf --scout long.mp4 look 10 >/dev/null; t1=$(date +%s)
  is "looking over a recording: one sheet, the loud second found" "$(ls look-*.jpg | wc -l | tr -d ' ') $(sed 1d look.txt | tr '\n' ' ' | awk '{m=0;for(i=1;i<=NF;i++)if($i>m){m=$i;k=i};print k-1}')" "1 60"
  echo "2 minutes of 1080p looked over in $((t1-t0)) s"; [ -z "${GITHUB_ACTIONS:-}" ] || echo "::notice title=scout::2 minutes of 1080p looked over in $((t1-t0)) s"
  if cf --render a.cut film.mp4 > mp4.txt; then
    ok "MP4 export says it is done"
    is "MP4: H.264 and AAC"  "$(ffprobe -v error -show_entries stream=codec_name -of csv=p=0 film.mp4 | tr -d '\r' | sort | tr '\n' ' ')" "aac h264 "
    is "MP4: size, frames"   "$(ffprobe -v error -count_frames -select_streams v -show_entries stream=width,height,nb_read_frames -of csv=p=0 film.mp4 | tr -d '\r')" "1280,720,420"
    for n in 10 85 165 250 400; do frame film.mp4 $n x.ppm ",scale=in_color_matrix=bt709:flags=accurate_rnd"; cf --frame a.cut $((n*20)) v.ppm >/dev/null; atleast "MP4 frame $n is what the viewer shows" x.ppm v.ppm 25; done
    loud "MP4: clip 1's sound" film.mp4 0.5 2 330; loud "MP4: clip 2's sound" film.mp4 6.5 3 600; quiet "MP4: clip 1 is gone afterwards" film.mp4 6.5 3 330
    sed 's/^size .*/size 1920 1080/' a.cut > hd.cut; cf --render hd.cut hd.mp4 >/dev/null; is "1080p export" "$(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0 hd.mp4 | tr -d '\r')" "1920,1080"
    cf --render clap.cut clap.out.mp4 >/dev/null; near "and in the MP4 it writes" "$(lag clap.out.mp4)" 40
    is "it opens its own films" "$(cf --probe film.mp4 | field ticks | awk '{print ($1>=8380 && $1<=8440)?"yes":$1}')" yes
    # a phone held upright: the same picture, lying on its side in the file with a note saying so
    ff -display_rotation:v:0 -90 -i clip.mp4 -c copy phone.mp4 2>/dev/null
    is "a phone's upright video is upright" "$(cf --probe phone.mp4 | grep -E '^(width|height)' | tr '\n' ' ')" "width 720 height 1280 "
    one phone.mp4 600; ff -i phone.mp4 -vf "select=eq(n\,30),scale=-2:720:in_color_matrix=bt709,pad=1280:720:(ow-iw)/2:0" -frames:v 1 ref.ppm; atleast "and the right way up" one.ppm ref.ppm 24
  else
    if [ -n "${NEED_MP4:-}" ]; then bad "MP4 export: $(tr '\n' ' ' < mp4.txt)"; else echo "skip MP4 export: no H.264 encoder here ($(tr '\n' ' ' < mp4.txt))"; fi
  fi
else
  if [ -n "${NEED_MP4:-}" ]; then bad "the system does not decode MP4"; else echo "skip MP4: this build has no system decoder"; fi
fi

echo; echo "$pass passed, $fail failed"
[ -z "${GITHUB_ACTIONS:-}" ] || echo "::notice title=CUTFORGE on ${RUNNER_OS:-?}::$pass passed, $fail failed$([ -s film.mp4 ] && echo ", MP4 written: $(wc -c < film.mp4) bytes")"
[ "$fail" = 0 ]
