CUTFORGE 0.1 - a small video editor, written in PARENA

Unzip the folder anywhere and run cutforge.exe. Keep SDL2.dll beside it. Nothing is installed.
Windows may say it does not know the program (it is not signed): More info, then Run anyway.

1. Drop videos, photos and music on the window, or press Import.
2. Drag them down to the timeline. The + on a picture adds it at the end. Or press R and let it make a start for you.
3. Drag a clip's edges to trim it, its middle to move it. Click the ruler to move the playhead.
4. Press Export for an MP4.

What it does by itself
It listens to your videos on this PC. No internet, no account, no agent. One Ctrl+Z takes any of it back.

R  Rough cut    Finds the talking in every video on the left and puts the best of it on the timeline, in order of the file
                names, so recordings go oldest first. You pick 1, 3, 5 or 11 minutes. Black pictures are left out as long as
                there is something else. Long recordings take a while, because it hears all of them, once each time you open
                the program.
P  Cut pauses   Takes every silence longer than 0.7 seconds out of the clip you clicked, or the one under the playhead.
V  Voice        Talk over your film. It counts 3, 2, 1, then the film plays without its sound while you speak. Space or V
                stops. What you said lies on the timeline where you started. Don't like it? Ctrl+Z, and V again.

Music and game sound go down by themselves while you speak and come back when you stop. You can see it in their waves. To
change how far, click the take: Duck goes from medium to deep, off and light. The slider beside it is how loud you are. To
make any other sound do the same, say a voice from your phone, click it on the timeline and press Voice at the top.

A take is a file, "My film voice 1.wav", beside your project. Save the project first (Ctrl+S): takes made before that are
kept in AppData\Roaming\CUTFORGE\Voice. It records from the microphone that Windows uses (Settings, System, Sound, Input).

It tells talking by the sound of it, not by the words. It can cut a quiet word short, or take a voice in the game for yours.
Watch the film once before you export it.

Space play        S split           Delete remove       T title         D dissolve
V voice           P cut pauses      R rough cut
[ ]   trim the clip to the playhead  Left/Right one frame, with Shift one second
Up/Down from cut to cut              + - zoom           F fit the timeline
Ctrl+Z undo       Ctrl+Y redo       Ctrl+S save         Ctrl+O open     Ctrl+I import     Ctrl+E export

MP4, MOV, MP3 and the rest are read and written by Windows' own Media Foundation. Windows "N" editions need Microsoft's free
Media Feature Pack for them; without it CUTFORGE still does AVI (motion JPEG), WAV, JPEG and PNG. iPhone videos in "High
Efficiency" need Microsoft's HEVC Video Extensions.

A project is a small text file (.cut) that points at your media. Your media files are never changed.
