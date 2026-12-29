#!/usr/bin/env bash
# CUTFORGE's tests: tests/cutforge/run.sh <command that runs cutforge ...>
#   tests/cutforge/run.sh /tmp/cf/cutforge              the Linux build
#   tests/cutforge/run.sh ./cutforge.exe                on Windows (Git Bash)
#   SYNC_MS=25 tests/cutforge/run.sh wine cutforge.exe  under Wine. Its Media Foundation has no H.264 encoder (MP4 export is skipped), and it takes
#                                                       the 21 ms AAC lead-in out itself, which Windows does not
# Needs ffmpeg and ffprobe, which make the media and judge the pictures and sound; nothing here compares CUTFORGE only with itself.
#
# --script words: import P | open P | save P | press X Y | double X Y | move X Y | release | key SDLKEY | ctrl SDLKEY | type TEXT |
#                 goto TICKS | size W H SCALE | thumbs | fit | shot P.ppm | show | rough SECS | pauses | wait MS | said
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

within() { if awk -v x="${2:-x}" -v a="$3" -v b="$4" 'BEGIN{exit !(x+0>=a && x+0<=b && x!="x")}'; then ok "$1 ($2)"; else bad "$1: got '$2', wanted $3 to $4"; fi; }
# a voice made of sums, the same on every machine: four syllables a second, each a hiss, a vowel (a buzz at 120 Hz with the overtones of an
# open mouth) and a stop. $1, an expression in t, is 1 while it talks and 0 while it doesn't
talk() { local h="" k w; while read -r k w; do h="$h+$w*sin(2*PI*$k*(120*t+1.8*sin(4.4*t)))"; done <<< $'1 .5\n2 .5\n3 .6\n4 1\n5 .8\n8 .3\n12 .5\n13 .4\n20 .3\n21 .2'
  echo "($1)*(if(lt(mod(t,0.25),0.05),0.2*(random(0)-0.5),if(lt(mod(t,0.25),0.19),0.1*(0$h),0)))+0.002*(random(1)-0.5)"; }
# how much of seconds $2 to $3 --talk's answer in file $1 covers, percent
talks() { awk -v a="$2" -v b="$3" '$1=="talk"{f=$2/600;t=$3/600;if(f<a)f=a;if(t>b)t=b;if(t>f)s+=t-f}END{printf "%.0f", 100*s/(b-a)}' "$1"; }
secs()   { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" | tr -d '\r'; }
blacks() { ffmpeg -nostdin -v info -i "$1" -vf "blackdetect=d=0.2:pix_th=0.1" -an -f null - 2>&1 | grep -c black_start; }
# silences longer than $2 seconds
hushes() { ffmpeg -nostdin -v info -i "$1" -vn -af "silencedetect=n=-40dB:d=$2" -f null - 2>&1 | grep -c silence_start; }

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

echo "== the film"
cf --render a.cut film.avi >/dev/null; is "AVI export says it is done" "$?" 0
ffmpeg -nostdin -v error -i film.avi -f null - 2> err.txt; is "ffmpeg reads all of it without a complaint" "$(cat err.txt)" ""
is "AVI: size and frames" "$(ffprobe -v error -select_streams v -show_entries stream=width,height,nb_frames -of csv=p=0 film.avi | tr -d '\r')" "1280,720,420"
frame film.avi 10 x.ppm; frame "beach day.avi" 10 ref.ppm; atleast "a plain frame is the source's" x.ppm ref.ppm 36
for n in 85 165 250 350; do cf --frame a.cut $((n*20)) v.ppm >/dev/null; frame film.avi $n x.ppm; atleast "frame $n is what the viewer shows" x.ppm v.ppm 29; done
loud  "clip 1 is heard"            film.avi 0.5 2 330;  quiet "clip 2 is not, yet"   film.avi 0.5 2 600
loud  "both during the dissolve"   film.avi 5.2 0.6 330; loud  "both during the dissolve (2)" film.avi 5.2 0.6 600
quiet "clip 1 is gone afterwards"  film.avi 6.5 3 330;  loud  "music under all of it" film.avi 10.5 3 220

echo "== what it hears, and does by itself"
ff -f lavfi -i "aevalsrc='$(talk "between(t,5,9)+between(t,20,26)")+between(t,35,41)*0.3*sin(2*PI*300*t)+between(t,48,54)*0.5*(random(2)-0.5)*exp(-12*mod(t,0.6))':s=48000:d=60" hear.wav
cf --talk hear.wav > hear.txt
within "talk is heard, percent of the first"  "$(talks hear.txt 5 9)" 95 100; within "and of the second" "$(talks hear.txt 20 26)" 95 100
is "silence, a steady tone and blows are not talk" "$(talks hear.txt 0 4) $(talks hear.txt 10 19) $(talks hear.txt 33 43) $(talks hear.txt 46 60)" "0 0 0 0"
if ff -f lavfi -i "flite=text='Welcome back streamers. Today we are going to the lake.':voice=slt" -af "adelay=5000:all=1,apad=whole_dur=14" -ar 48000 flite.wav 2>/dev/null; then
  cf --talk flite.wav > hear.txt; within "so is a synthesizer's English, percent" "$(talks hear.txt 5.2 7.8)" 90 100; is "and not the silence around it" "$(talks hear.txt 0 4) $(talks hear.txt 10 14)" "0 0"
fi
# two recordings, given the wrong way round. In the first: talk, then a tone. In the second: talk over a black picture, then talk with one
ff -f lavfi -i "testsrc2=s=320x180:r=15:d=40" -f lavfi -i "aevalsrc='$(talk "between(t,10,16)")+between(t,25,31)*0.3*sin(2*PI*300*t)':s=48000:d=40" -c:v mjpeg -q:v 4 -pix_fmt yuvj420p -c:a pcm_s16le "2026-01-01 08.avi"
ff -f lavfi -i "testsrc2=s=320x180:r=15:d=50,drawbox=c=black:t=fill:enable='lt(t,20)'" -f lavfi -i "aevalsrc='$(talk "between(t,6,12)+between(t,35,41)")':s=48000:d=50" -c:v mjpeg -q:v 4 -pix_fmt yuvj420p -c:a pcm_s16le "2026-01-01 09.avi"
cf --rough r.cut 12 "2026-01-01 09.avi" "2026-01-01 08.avi" >/dev/null; is "a rough cut says it is done" "$?" 0
cf --render r.cut r.avi >/dev/null
within "it is as long as it was asked to be, near enough" "$(secs r.avi)" 11 13.6
is "no black picture in it, from the first to the last"   "$(blacks r.avi)" 0
is "no dead air in it"                                    "$(hushes r.avi 0.9)" 0
quiet "nor what is only a noise"                          r.avi 0.5 11 3000
is "the recordings by name, whatever the order they came in" "$(awk '$1=="media"{n[$2]=$4}$1=="clip"{printf "%s %d,", n[$2], $3/600}' r.cut)" "08.avi 9,09.avi 34,"
cf --rough r2.cut 18 "2026-01-01 08.avi" "2026-01-01 09.avi" >/dev/null
is "black is used when nothing else is left"              "$(awk '$1=="clip"{printf "%d ", $3/600}' r2.cut)" "9 5 34 "
ff -f lavfi -i "testsrc2=s=320x180:r=15:d=40" -f lavfi -i "aevalsrc=0:s=48000:d=40" -c:v mjpeg -pix_fmt yuvj420p -c:a pcm_s16le mute.avi
cf --rough r3.cut 12 mute.avi >/dev/null; is "nobody talks: a little from everywhere" "$(awk '$1=="clip"{printf "%d-%d ", $3/600, $4/600}' r3.cut)" "4-8 18-22 31-35 "
# 30 seconds of which 10 are talk
ff -f lavfi -i "testsrc2=s=320x180:r=15:d=30" -f lavfi -i "aevalsrc='$(talk "between(t,3,6)+between(t,10,13)+between(t,20,24)")':s=48000:d=30" -c:v mjpeg -q:v 4 -pix_fmt yuvj420p -c:a pcm_s16le talky.avi
printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 talky.avi\nclip 0 0 18000 100 0 0 0 0\n' > p.cut
printf 'pauses\nsave p1.cut\nctrl 122\nsave p2.cut\nctrl 121\nsave p3.cut\n' > s.txt; cf --script p.cut s.txt > p.txt
cf --render p1.cut p1.avi >/dev/null; within "without its pauses it is as long as its talk" "$(secs p1.avi)" 10 12; is "none is left" "$(hushes p1.avi 0.7)" 0
is "one undo puts them all back" "$(cat p2.cut)" "$(cat p.cut)"; is "redo takes them out again" "$(cat p3.cut)" "$(cat p1.cut)"
is "and it says how much went"  "$(head -1 p.txt | awk '{print $1, ($2>17 && $2<20.5) ? "about 19" : $2, $3, $4, $5}')" "Cut about 19 s of silence"

echo "== a voice over the film"
# music at 9 kHz and a clip that hums at 7, where the voice has nothing. It talks from 7 to 11
ff -f lavfi -i "color=c=gray:s=320x180:r=15:d=20" -f lavfi -i "sine=7000:r=48000:d=20" -c:v mjpeg -pix_fmt yuvj420p -c:a pcm_s16le hum.avi
ff -f lavfi -i "aevalsrc='0.2*sin(2*PI*9000*t)':s=48000:d=20" -ac 2 m9.wav
ff -f lavfi -i "aevalsrc='$(talk "between(t,5,9)")':s=48000:d=12" vo.wav
duck() { printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 hum.avi\nmedia 1 m9.wav\nmedia 2 vo.wav\nclip 0 0 12000 100 0 0 0 0\nsound 1 0 12000 100 0 0 0 0\nsound 2 0 7200 100 1200 %s 0 0\n' "$1" > d$1.cut; cf --render d$1.cut d$1.avi >/dev/null; }
# how much quieter tone $2 is in the seconds from $3 than in those from 2, dB
under() { awk -v a="$(tone "$1" 2 2 "$2")" -v b="$(tone "$1" "$3" 2 "$2")" 'BEGIN{printf "%.1f", a-b}'; }
duck 1; within "music goes down under a voice, dB" "$(under d1.avi 9000 8)" 11 13; within "so does the clip's own sound" "$(under d1.avi 7000 8)" 11 13
within "and both are back when it is done" "$(under d1.avi 9000 14)" -0.2 0.2; within "both (2)" "$(under d1.avi 7000 14)" -0.2 0.2
duck 2; within "light"  "$(under d2.avi 9000 8)" 5 7
duck 3; within "deep"   "$(under d3.avi 9000 8)" 18 22
duck 4; within "off"    "$(under d4.avi 9000 8)" -0.2 0.2
duck 0; within "a sound that is no voice changes nothing" "$(under d0.avi 9000 8)" -0.2 0.2
printf 'size 1360 840 100\nfit\npress 700 800\nrelease\npress 1019 64\nrelease\nshow\npress 1112 64\nrelease\nshow\n' > s.txt
is "Voice, and how deep, with the mouse" "$(cf --script d0.cut s.txt | awk '$1=="sound" && $2==2{printf "%s ", $7}')" "1 3 "
# what a project without a voice sounds like: exactly its parts, added up by ffmpeg, but for the 5 ms at each cut
printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 beach day.avi\nmedia 1 music.wav\nclip 0 0 3600 80 0 0 0 0\nsound 1 0 3600 50 0 0 0 0\n' > plain.cut; cf --render plain.cut plain.avi >/dev/null
rest="$(ffmpeg -nostdin -v info -i plain.avi -i "beach day.avi" -i music.wav -filter_complex "[0:a]volume=-1[f];[1:a]volume=0.8,pan=stereo|c0=c0|c1=c0[c];[2:a]volume=0.5,aresample=48000[m];[f][c][m]amix=inputs=3:normalize=0:duration=first,atrim=0.02:5.98,volumedetect" -f null - 2>&1 | sed -n 's/.*max_volume: \([-0-9.]*\) dB.*/\1/p')"
within "a film with no voice in it sounds as it always did: what differs, dB" "$rest" -99 -50
# the microphone is a file, played as fast as a person talks
ff -f lavfi -i "aevalsrc='0.3*sin(2*PI*500*t)':s=48000:d=12" -f s16le mic.raw
printf 'CUTFORGE 1\nsize 1280 720\nmedia 0 mute.avi\nclip 0 0 6000 100 0 0 0 0\n' > "my film.cut"
printf 'open my film.cut\nsize 1360 840 100\ngoto 1800\nkey 118\nwait 5200\nkey 118\nsaid\nsave film2.cut\n' > s.txt
SDL_AUDIODRIVER=disk SDL_DISKAUDIOFILEIN=mic.raw SDL_DISKAUDIOFILE=mic.out cf --script - s.txt > take.txt
is "V: a count of three, then a take, kept beside the project" "$(cf --probe 'my film voice 1.wav' | field kind) $(head -1 take.txt)" "3 Saved as my film voice 1.wav. Other sound goes down under it"
is "it lies where the film stood, as a voice"  "$(awk '$1=="sound"{print $6, $7}' film2.cut)" "1800 1"
within "it is as long as was spoken, seconds"  "$(awk '$1=="sound"{print ($4-$3)/600}' film2.cut)" 1.5 2.8
cf --render film2.cut film2.avi >/dev/null; quiet "nothing before it" film2.avi 0.5 2.4 500; loud "and then what was said" film2.avi 3.1 1.3 500

echo "== what the system decodes"
if ff -f lavfi -i "color=c=gray:s=64x64:d=1:r=30" -c:v libx264 -pix_fmt yuv420p tiny.mp4 && cf --probe tiny.mp4 >/dev/null; then
  ff -i "beach day.avi" -vf "scale=out_color_matrix=bt709:out_range=tv" -colorspace bt709 -color_range tv -c:v libx264 -crf 12 -pix_fmt yuv420p -g 60 -c:a aac clip.mp4
  ff -f lavfi -i "testsrc2=s=1920x1080:r=30:d=4" -f lavfi -i "sine=500:r=44100:d=4" -c:v libx264 -crf 12 -pix_fmt yuv420p -c:a aac hd.mov
  ff -i music.wav -b:a 192k song.mp3
  is "MP4: size, sound"  "$(cf --probe clip.mp4 | grep -E '^(width|height|sound|system)' | tr '\n' ' ')" "width 1280 height 720 sound 1 system 1 "
  bads=0; why=""; for k in $(seq 40); do o="$(cf --probe clip.mp4)"; r=$?; case "$o" in *"width 1280"*"system 1"*) ;; *) bads=$((bads+1)); why="exit $r: $(echo "$o" | tr '\n' ' ')";; esac; done
  is "an MP4 opens 40 times out of 40" "$bads $why" "0 "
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
  # a recorder writes a whole picture only every 250 frames. The one before the first talk still shows the game, the one before the second is black
  ff -f lavfi -i "testsrc2=s=640x360:r=30:d=58,drawbox=c=black:t=fill:enable='between(t,17.5,43)'" -f lavfi -i "aevalsrc='$(talk "between(t,18,23)+between(t,45,50)")':s=48000:d=58" \
     -c:v libx264 -preset veryfast -g 250 -keyint_min 250 -sc_threshold 0 -pix_fmt yuv420p -c:a aac rec.mp4
  cf --talk rec.mp4 > hear.txt; within "talk in an MP4, percent" "$(talks hear.txt 18 23)" 95 100; is "and not where there is none" "$(talks hear.txt 0 17) $(talks hear.txt 25 44) $(talks hear.txt 52 58)" "0 0 0"
  cf --rough r4.cut 6 rec.mp4 >/dev/null; is "a rough cut takes what has a picture, whatever the whole pictures say" "$(awk '$1=="clip"{printf "%d-%d ", $3/600, $4/600}' r4.cut)" "44-50 "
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
