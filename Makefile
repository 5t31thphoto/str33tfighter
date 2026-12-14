# Str33t Fighter - build with `make` (needs the libSFX submodule built once:
#   git submodule update --init --recursive && make -C libSFX)
name            := str33tfighter
debug           := 1

libsfx_dir      := libSFX

src             := src/main.s
src_smp         = $(nothing)
src_gsu         = $(nothing)
headers         := $(wildcard src/*.i src/*.s) data/gen.inc data/gen_const.inc data/banks.inc
derived_files   := data/gen.inc data/gen_const.inc data/banks.inc
clean_dirs      := data

assets          := $(shell find assets -name '*.png') tools/build_assets.py tools/snesgfx.py

include $(libsfx_dir)/libSFX.make

# Generated tables, palettes, tiles and bank layout
data/gen.inc data/gen_const.inc data/banks.inc &: $(assets)
	python3 tools/build_assets.py
