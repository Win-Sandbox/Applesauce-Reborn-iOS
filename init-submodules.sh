#!/bin/sh
# 本包是从 zip 打包的，vendor/ 下的第三方库全是空目录（原本是 git submodule）。
# 在 Mac 上先跑这个脚本，把依赖补齐，否则 cargo 一定会报找不到 crate。
set -eu
cd "$(dirname "$0")"

echo "==> 拉取 vendor/ 下的全部第三方依赖"

fetch() {
    dir=$1; url=$2; ref=${3:-}
    if [ -d "$dir/.git" ]; then
        echo "    $dir 已存在，跳过"
        return
    fi
    rm -rf "$dir"
    echo "    $dir <- $url ${ref:+($ref)}"
    git clone --depth 1 ${ref:+--branch "$ref"} "$url" "$dir"
}

fetch vendor/stb         https://github.com/nothings/stb.git dev
fetch vendor/dynarmic    https://github.com/johnny901901901/dynarmic.git ios-hyperhle-experiment
fetch vendor/openal-soft https://github.com/kcat/openal-soft
fetch vendor/libxml2     https://github.com/GNOME/libxml2.git
fetch vendor/rust-sdl2   https://github.com/johnny901901901/rust-sdl2.git touchhle-ios-host

# SDL 需要固定提交，clone 后切过去
if [ ! -d vendor/SDL/.git ]; then
    rm -rf vendor/SDL
    git clone --depth 1 https://github.com/libsdl-org/SDL.git vendor/SDL
    ( cd vendor/SDL && git fetch --depth 1 origin 07d0f51fa292895443f563f0cbde4cb3802d87fa \
        && git checkout 07d0f51fa292895443f563f0cbde4cb3802d87fa )
fi

# rust-sdl2 自带 sdl2-sys 子模块
if [ -d vendor/rust-sdl2/.git ] && [ ! -e vendor/rust-sdl2/sdl2-sys ]; then
    ( cd vendor/rust-sdl2 && git submodule update --init --recursive )
fi

echo
echo "==> 检查"
for d in stb dynarmic openal-soft libxml2 SDL rust-sdl2; do
    [ -e "vendor/$d" ] && echo "OK   vendor/$d" || echo "缺   vendor/$d"
done
[ -e vendor/rust-sdl2/sdl2-sys ] && echo "OK   vendor/rust-sdl2/sdl2-sys" || echo "缺   vendor/rust-sdl2/sdl2-sys"
