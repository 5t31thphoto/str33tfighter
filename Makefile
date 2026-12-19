# Str33t Fighter - build with `make` (needs the libSFX submodule built once:
#   git submodule update --init --recursive && make -C libSFX)
name            := str33tfighter
debug           := 1

libsfx_dir      := libSFX

src             := src/main.s
src_smp         = $(nothing)
src_gsu         = $(nothing)
smp_overlays    := Audio            # SPC700 sound driver -> Audio.bin
headers         := $(wildcard src/*.i src/*.s Audio/*.inc) data/gen.inc data/gen_const.inc data/banks.inc data/moves.inc
derived_files   := data/gen.inc data/gen_const.inc data/banks.inc data/moves.inc
clean_dirs      := data

assets          := $(shell find assets -name '*.png' -o -name '*.bin' -o -name '*.txt') tools/build_assets.py tools/snesgfx.py tools/moves.py

include $(libsfx_dir)/libSFX.make

# Generated tables, palettes, tiles and bank layout
data/gen.inc data/gen_const.inc data/banks.inc data/moves.inc &: $(assets)
	python3 tools/build_assets.py
