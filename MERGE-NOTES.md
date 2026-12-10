# 这次合并到底改了什么

一句话：**内核换成了 HyperHLE-Reborn trunk（2026-12-10），外壳仍是 Applesauce 的。**

## 为什么是 Reborn，不是 touchHLE 0.3.0

把 Applesauce 的 C ABI 和两个候选内核逐一核对过，结论很干脆：

| 项 | Applesauce | touchHLE 0.3.0 | HyperHLE-Reborn |
|---|---|---|---|
| `platform/ios/rust-entry` 这个 crate | 有 | **没有** | 有 |
| `dynamic-sdl` feature | 有 | 没有 | 有 |
| 导出 C 符号 | 12 个 | — | **12 个，完全一致** |
| `[lib] name = "touchHLE"` | 是 | 是 | 是 |

Reborn 和 Applesauce 同源（都是 HyperHLE 血脉），iOS 移植层两边的 `rust-entry` 调的是
同样那 5 个函数（`main` / `request_host_exit` / `clear_host_exit_request` / `host_fps` /
`inspect_host_app`），12 个 `#[no_mangle]` 导出符号逐个比对，一个不多一个不少。

**这就是能直接换内核的依据。** touchHLE 0.3.0 那边缺 rust-entry，连 `build-rust.sh` 第一道
检查都过不去。

## 具体做了什么

1. **基底**：整个 Applesauce 仓库（含 `platform/ios/Sources`、`TouchHLEHost.xcodeproj`、
   `scripts/build-*.sh`、`vendor/rust-sdl2` 的 iOS fork）
2. **替换 `src/`**：换成 Reborn 的 527 个 `.rs`（原来是 416 个）
3. **替换 `Cargo.toml` / `Cargo.lock` / `build.rs`**：用 Reborn 的
4. **改回 SDL 依赖**：Reborn 用的是上游 git 版 `rust-sdl2`，iOS 上跑不了。
   已改回 Applesauce 的本地 fork：
   ```
   sdl2     = { path = "vendor/rust-sdl2", features = ["hidapi"] }
   sdl2-sys = { path = "vendor/rust-sdl2/sdl2-sys" }
   ```
5. **补 Reborn 独有依赖**：`vendor/symphonia-codec-aac`（Cargo.toml 里有 `[patch.crates-io]`，
   漏了直接编译失败）
6. **补 Reborn 运行时资源**：`HyperHLE_options.txt`、`HyperHLE_default_options.txt`、
   `HyperHLE_apps/README.txt`、`res/lock_thumb.png` 等 6 个图标。
   这些是被 `include_str!` / `include_bytes!` 写死在代码里的，缺一个就编译不过。
7. **`OPTIONS_HELP.txt` 换成 Reborn 的**：Reborn 的 `options.rs` 用它，且新增了选项说明

## 已经核对过的（静态层面）

- `include_str!` / `include_bytes!` 共 18 处引用，全部指向存在的文件（0 缺失）
- 12 个 `#[no_mangle]` 导出符号与 Applesauce 的 Swift 宿主完全匹配
- `platform/ios/rust-entry/Cargo.toml` 的 `touchHLE = { path = "../../.." }` 指向正确
- `Cargo.toml` 的 `workspace.members = ["platform/ios/rust-entry"]` 目录存在
- `src/bin.rs` 存在（`[[bin]] name = "HyperHLE"` 需要它）

## 没核对、也不敢说“已验证”的部分

- **没有编译过。** 沙箱是 Linux，没有 Rust 工具链、没有 Xcode、没有 iOS SDK。
- `Cargo.lock` 里 sdl2 的来源还是 git，第一次 `cargo build` 会要求更新，
  跑一次 `cargo update -p sdl2 -p sdl2-sys` 即可。
- Reborn 新增了几个模块（`env_flags`、`crash_handler`、`android_jni`…），
  其中 `crash_handler` 在 iOS 上的行为没验证过。
- 字体（`HyperHLE_fonts/`）和 dylib（`HyperHLE_dylibs/`）没打进来 —— 共 38MB。
  编译不需要，**运行需要**，跑之前从原仓库补，或者从你现有的 Applesauce 包里拷。

## 编译步骤（Mac）

```sh
sh init-submodules.sh                      # 先把 vendor/ 补全，这一步别跳
brew install cmake ninja boost python3 ldid
rustup target add aarch64-apple-ios
export TOUCHHLE_BOOST_ROOT="$(brew --prefix boost)/include"

sh platform/ios/scripts/build-sdl-shared.sh iphoneos
sh platform/ios/scripts/build-rust.sh aarch64-apple-ios Release
sh platform/ios/scripts/build-host.sh iphoneos Release
sh platform/ios/scripts/package-ipa.sh
```

产物：`dist/Applesauce-iOS-unsigned.ipa`

## 如果编译报错，先看这三个

1. `vendor/` 没补全 —— 跑 `init-submodules.sh`
2. `sdl2` 版本冲突 —— 跑 `cargo update -p sdl2 -p sdl2-sys` 后重来
3. Reborn 的某个新模块引用了不在 iOS 上存在的 API —— 报错会给出文件名，按
   `#[cfg(target_os = "ios")]` 加条件编译兜住

## 另外两个我没法排除的编译风险（点名说）

Reborn 的 `Cargo.toml` 比 Applesauce 多了两个需要编译原生代码的依赖，它们以前没在 iOS 上验证过：

1. **`openh264`（features = ["source"]）** —— 自带 C++ 源码，要靠 cmake 交叉编译到 arm64-apple-ios。
   `build-rust.sh` 有 iOS toolchain 文件，理论上能过，但 openh264 自己的 CMakeLists 未必认。
   过不去的话，最小改法是把 `openh264` 相关 feature 关掉（视频解码降级，游戏不依赖）。
2. **`mimalloc`（features = ["v2"]）** —— 全局分配器替换。iOS 上 mimalloc 需要额外确认
   是否用了 `mmap` 的非常规页大小。报错的话，删掉 `src/lib.rs` 里的 `#[global_allocator]` 段即可回退到系统分配器。

这两个报错的共同特征是：错误发生在 `build-script-build`，而不是 `.rs` 文件里。
看到那类错误不要怀疑合并本身，按上面两条处理。
