#!/bin/bash -eux

source ci/setup.sh

brew untap aws/tap || true

brew update
brew install \
    bison \
    flex \
    cmake \
    ccache \
    ninja \
    glm \
    qt \
    taglib \
    ffmpeg \
    flac \
    mpg123 \
    opusfile \
    libvorbis \
    icu4c \
    sdl2 \
    sdl3 \
    libopenmpt \
    game-music-emu \
    libarchive \
    libcdio \
    libcdio-paranoia \
    libsndfile \
    libebur128 \
    sound-touch \
    libsoxr \
    llvm
