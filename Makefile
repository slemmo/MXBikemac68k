# MX Bike for classic 68k Macs
#
#   make            build build-mac/MXBike.bin (needs Retro68, see README)
#   make docker     make dsk inside the ghcr.io/autc04/retro68 Docker image
#   make dsk        build/MXBike.dsk, an HFS disk with the game and its tracks
#   make test       physics tests on this computer (any C compiler)
#   make ui-test    run the menus, builder and editor here with a script
#   make preview    render a frame on this computer to build/preview.ppm

SUBSTEPS ?= 4
RETRO68  ?= /Retro68-build/toolchain
TOOLCHAIN_FILE = $(RETRO68)/m68k-apple-macos/cmake/retro68.toolchain.cmake
HOSTCC  ?= cc
DOCKER_IMAGE = ghcr.io/autc04/retro68:latest

CORE = src/app.c src/builder.c src/editor.c src/ui.c src/storage.c src/bike.c src/json.c \
       src/game.c src/render.c src/hud.c src/physics.c src/track.c

all: build-mac/MXBike.bin

build-mac/MXBike.bin: src/*.c src/*.h mac/*.r CMakeLists.txt
	cmake -S . -B build-mac -DCMAKE_TOOLCHAIN_FILE=$(TOOLCHAIN_FILE) -DSUBSTEPS=$(SUBSTEPS) -DCMAKE_BUILD_TYPE=Release
	cmake --build build-mac

# A 1.4 MB HFS floppy: the program, and the tracks folder next to it.
# hformat, hcopy and hattrib come with Retro68 (hfsutils).
dsk: build-mac/MXBike.bin
	@mkdir -p build
	rm -f build/MXBike.dsk
	dd if=/dev/zero of=build/MXBike.dsk bs=1024 count=1440 2>/dev/null
	hformat -l "MX Bike" build/MXBike.dsk
	hcopy -m build-mac/MXBike.bin :MXBike
	hmkdir :tracks
	for f in data/tracks/*.json; do \
		n=$$(basename $$f); \
		hcopy -r $$f :tracks:$$n && hattrib -t TEXT -c MXBk :tracks:$$n || exit 1; \
	done
	hmkdir :data
	hls -l
	humount

docker:
	docker run --rm -v "$(CURDIR)":/work -w /work $(DOCKER_IMAGE) make dsk SUBSTEPS=$(SUBSTEPS)

test: build/host_test
	build/host_test data/tracks/*.json

build/host_test: tests/host_test.c src/physics.c src/track.c src/json.c src/*.h
	@mkdir -p build
	$(HOSTCC) -O2 -Wall -o $@ tests/host_test.c src/physics.c src/track.c src/json.c -lm

# the menus, builder and editor on this computer with scripted input; files
# go to a fresh temporary folder, screenshots to build/shots
ui-test: build/host_app
	D=$$(mktemp -d) && mkdir $$D/tracks && cp data/tracks/*.json $$D/tracks/ && \
	build/host_app tests/ui_script.txt $$D/

build/host_app: tests/host_app.c $(CORE) src/*.h
	@mkdir -p build
	$(HOSTCC) -O2 -Wall -o $@ tests/host_app.c $(CORE) -lm

preview: build/render_preview
	build/render_preview data/tracks/01_meadow_loop.json build/preview.ppm 14

build/render_preview: tests/render_preview.c src/render.c src/hud.c src/physics.c src/track.c src/json.c src/*.h
	@mkdir -p build
	$(HOSTCC) -O2 -Wall -o $@ tests/render_preview.c src/render.c src/hud.c src/physics.c src/track.c src/json.c -lm

clean:
	rm -rf build build-mac

.PHONY: all dsk docker test ui-test preview clean
