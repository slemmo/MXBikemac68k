# MX Bike for classic 68k Macs, built with Retro68:
#   cmake -B build-mac -DCMAKE_TOOLCHAIN_FILE=<Retro68-build>/toolchain/m68k-apple-macos/cmake/retro68.toolchain.cmake
#   cmake --build build-mac
cmake_minimum_required(VERSION 3.10)
project(MXBike C)

# Physics substeps per 1/120 s tick (8 on Win/Mac, 4 on the Amiga).
set(SUBSTEPS 4 CACHE STRING "physics substeps per tick")

add_application(MXBike
    CREATOR "MXBk"
    src/mac_main.c
    src/app.c src/builder.c src/editor.c src/ui.c src/storage.c src/bike.c src/json.c
    src/game.c src/render.c src/hud.c src/physics.c src/track.c src/engine_data.c
    mac/mxbike.r
    )

target_compile_definitions(MXBike PRIVATE SUBSTEPS=${SUBSTEPS})
target_compile_options(MXBike PRIVATE -O2 -m68040 -fno-math-errno -fomit-frame-pointer
    --param=min-pagesize=0 -ffunction-sections -Wall -Wno-pointer-sign -Wno-multichar)
set_target_properties(MXBike PROPERTIES LINK_FLAGS "-m68040 -Wl,-gc-sections")
