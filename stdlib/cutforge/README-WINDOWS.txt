CUTFORGE 0.1 - a small video editor, written in PARENA

Unzip the folder anywhere and run cutforge.exe. Keep SDL2.dll beside it. Nothing is installed.
Windows may say it does not know the program (it is not signed): More info, then Run anyway.

1. Drop videos, photos and music on the window, or press Import.
2. Drag them down to the timeline. The + on a picture adds it at the end.
3. Drag a clip's edges to trim it, its middle to move it. Click the ruler to move the playhead.
4. Press Export for an MP4.

A rough cut by itself: import your recordings and press Rough cut. It leaves out the quiet parts, the parts where nothing moves and the
black ones, and puts the rest on the timeline in the order it was recorded. Then change it like any other film: every clip can be
dragged longer again. Undo takes it all back. An hour of recording takes about a minute.

Space play        S split           Delete remove       T title         D dissolve
[ ]   trim the clip to the playhead  Left/Right one frame, with Shift one second
Up/Down from cut to cut              + - zoom           F fit the timeline
Ctrl+Z undo       Ctrl+Y redo       Ctrl+S save         Ctrl+O open     Ctrl+I import     Ctrl+E export

MP4, MOV, MP3 and the rest are read and written by Windows' own Media Foundation. Windows "N" editions need Microsoft's free
Media Feature Pack for them; without it CUTFORGE still does AVI (motion JPEG), WAV, JPEG and PNG. iPhone videos in "High
Efficiency" need Microsoft's HEVC Video Extensions.

A project is a small text file (.cut) that points at your media. Your media files are never changed.
