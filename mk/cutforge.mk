# CUTFORGE, the video editor in PARENA (stdlib/cutforge). `make cutforge` builds the development build into build/cutforge/;
# `make cutforge-windows` the Windows program (needs mingw-w64 and SDL2_MINGW, see scripts/build_cutforge.sh). Tests need ffmpeg.
.PHONY: cutforge cutforge-windows test-cutforge
cutforge: .parena-bootstrap
	scripts/build_cutforge.sh linux build/cutforge
cutforge-windows: .parena-bootstrap
	scripts/build_cutforge.sh windows build/cutforge
test-cutforge: cutforge
	SDL_VIDEODRIVER=dummy tests/cutforge/run.sh $(CURDIR)/build/cutforge/cutforge
