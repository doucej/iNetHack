#!/bin/sh
# build-lua-ios.sh — build liblua-5.4.8.a for Apple iOS targets
#
# NetHack 5.0 links a Lua 5.4.8 static library (see nethack/sys/unix/Makefile.src
# LUAH/S support). Upstream expects `make lua_support` with a host toolchain;
# this script builds the same library for iOS with xcrun clang instead.
#
# Sources come from nethack/lib/lua-5.4.8/ (obtain via `make fetch-lua` at the
# nethack tree root, or from the submodules/lua submodule checkout).
#
# Usage: tools/build-lua-ios.sh [sim|device|catalyst|both|all] (default: sim)
# Output: nethack/lib/lua-5.4.8-ios/<sdk>/liblua-5.4.8.a
#   where <sdk> is iphonesimulator, iphoneos, or macosx (Mac Catalyst)

set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LUA_SRC="$ROOT/nethack/lib/lua-5.4.8/src"
OUT_BASE="$ROOT/nethack/lib/lua-5.4.8-ios"

if [ ! -f "$LUA_SRC/lua.h" ]; then
    echo "error: $LUA_SRC/lua.h not found." >&2
    echo "Run 'make fetch-lua' in nethack/ (or copy lib/lua-5.4.8 there) first." >&2
    exit 1
fi

TARGET="${1:-sim}"

build_one() {
    sdk="$1"        # iphonesimulator | iphoneos
    shift
    archs="$*"      # e.g. "arm64 x86_64"
    out_dir="$OUT_BASE/$sdk"

    echo "== building liblua for $sdk ($archs) =="
    mkdir -p "$out_dir"

    SDKPATH="$(xcrun -sdk "$sdk" --show-sdk-path)"
    CC="$(xcrun -sdk "$sdk" -f clang)"

    fat_archs=""
    for arch in $archs; do
        obj_dir="$out_dir/obj-$arch"
        rm -rf "$obj_dir"
        mkdir -p "$obj_dir"

        # Lua core + standard library; lua.c and luac.c are the interpreter/compilers.
        for src in "$LUA_SRC"/*.c; do
            base="$(basename "$src")"
            case "$base" in
                lua.c|luac.c|onelua.c) continue ;;
            esac
            "$CC" -arch "$arch" -isysroot "$SDKPATH" -O2 -fPIC \
                -I"$LUA_SRC" -std=c99 -DLUA_USE_IOS \
                -c "$src" -o "$obj_dir/$(basename "$base" .c).o"
        done

        rm -f "$out_dir/liblua-5.4.8-$arch.a"
        xcrun ar rcs "$out_dir/liblua-5.4.8-$arch.a" "$obj_dir"/*.o
        rm -rf "$obj_dir"
        fat_archs="$fat_archs $out_dir/liblua-5.4.8-$arch.a"
    done

    # merge arch slices into the canonical .a name
    rm -f "$out_dir/liblua-5.4.8.a"
    # shellcheck disable=SC2086
    lipo -create $fat_archs -output "$out_dir/liblua-5.4.8.a"
    rm -f "$out_dir"/liblua-5.4.8-arm64.a "$out_dir"/liblua-5.4.8-x86_64.a
    echo "== done: $out_dir/liblua-5.4.8.a =="
    lipo -info "$out_dir/liblua-5.4.8.a"
}

build_catalyst() {
    out_dir="$OUT_BASE/macosx"
    SDKPATH="$(xcrun -sdk macosx --show-sdk-path)"
    CC="$(xcrun -sdk macosx -f clang)"
    fat_archs=""

    echo "== building liblua for macosx Mac Catalyst (arm64 x86_64) =="
    mkdir -p "$out_dir"

    for arch in arm64 x86_64; do
        obj_dir="$out_dir/obj-$arch"
        rm -rf "$obj_dir"
        mkdir -p "$obj_dir"

        for src in "$LUA_SRC"/*.c; do
            base="$(basename "$src")"
            case "$base" in
                lua.c|luac.c|onelua.c) continue ;;
            esac
            "$CC" -target "$arch-apple-ios15.0-macabi" -isysroot "$SDKPATH" \
                -O2 -fPIC -I"$LUA_SRC" -std=c99 -DLUA_USE_IOS \
                -c "$src" -o "$obj_dir/$(basename "$base" .c).o"
        done

        xcrun ar rcs "$out_dir/liblua-5.4.8-$arch.a" "$obj_dir"/*.o
        rm -rf "$obj_dir"
        fat_archs="$fat_archs $out_dir/liblua-5.4.8-$arch.a"
    done

    rm -f "$out_dir/liblua-5.4.8.a"
    # shellcheck disable=SC2086
    lipo -create $fat_archs -output "$out_dir/liblua-5.4.8.a"
    rm -f "$out_dir"/liblua-5.4.8-arm64.a "$out_dir"/liblua-5.4.8-x86_64.a
    echo "== done: $out_dir/liblua-5.4.8.a =="
    lipo -info "$out_dir/liblua-5.4.8.a"
}

case "$TARGET" in
    sim)    build_one iphonesimulator arm64 x86_64 ;;
    device) build_one iphoneos arm64 ;;
    catalyst) build_catalyst ;;
    both)   build_one iphonesimulator arm64 x86_64
            build_one iphoneos arm64 ;;
    all)    build_one iphonesimulator arm64 x86_64
            build_one iphoneos arm64
            build_catalyst ;;
    *)      echo "usage: $0 [sim|device|catalyst|both|all]" >&2; exit 2 ;;
esac
