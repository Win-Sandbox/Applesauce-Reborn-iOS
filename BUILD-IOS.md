# 用 GitHub Actions 打 iOS 包

这个仓库可以直接在 GitHub 的 macOS runner 上编译出 iOS 用的 `.ipa`，不需要你自己的 Mac，也不需要 Apple 开发者账号、证书或描述文件 —— 产物是**未签名**的，装机时由 AltStore / Sideloadly / StikDebug 在设备侧签名。

包里带两个模拟器内核，游戏设置里可以逐个切换：

| 内核 | 来源 | dylib |
| --- | --- | --- |
| HyperHLE（Reborn trunk） | 本仓库的 `src/` | `libhyperhle_core.dylib` |
| touchHLE 0.3.0 | 子模块 [`cores/touchhle`](https://github.com/Win-Sandbox/touchHLE-iOS-core)，upstream trunk + iOS 补丁 | `libtouchhle_core.dylib` |

两个内核都是各自上游的最新代码，iOS 适配层（动态 SDL、`touchhle_ios_*` 导出、按内核分文件读取默认选项）是我在 `touchHLE-iOS-core` 里合成的，补丁清单见该仓库的 `README-IOS.md`。

## 怎么跑

1. 打开仓库 **Actions** 页 → 左侧 **Build iOS IPA** → 右侧 **Run workflow**。
2. 等 20–40 分钟（第二次起有缓存会快很多），进这次 run 的 **Artifacts** 下载 `Applesauce-iOS-ipa`。

推一个 `v*` 标签（例如 `git tag v0.4.1 && git push origin v0.4.1`）时，除了 Artifacts，还会把这些 IPA 直接挂到 GitHub Release 上。

## 产物

| 文件 | 用途 |
| --- | --- |
| `Applesauce-iOS-unsigned.ipa` | 未签名包，用 AltStore / Sideloadly / Sidestore 自签安装；iOS 17.4+ 装好后用 StikDebug 的闪电按钮开 JIT |
| `Applesauce-iOS-unsigned.ipa.sha256` | 上面那个包的校验和 |

每个包旁边都有一份 `.sha256`。`platform/ios/scripts/verify-ipa.sh` 在打包后会校验每个包的结构、架构和 entitlements，校验失败会让这次 run 直接失败，所以能下载到手上的包都是验过的。

## 工作流做了什么

对应 `platform/ios/README.md` 里那套手动步骤：

1. `actions/checkout` 递归拉取子模块（`vendor/` 下 6 个第三方库）
2. 装 `ldid`（只给 TrollStore 包假签名用），`rustup target add aarch64-apple-ios`
3. 下载并缓存 Boost 1.81.0 头文件
4. `build-sdl-shared.sh iphoneos` — SDL2 编成共享库
5. `build-rust.sh aarch64-apple-ios Release` — 本仓库的 HyperHLE 内核编成 dylib
6. `build-host.sh iphoneos Release` — 先编本仓库内核，再按 `TOUCHHLE_CORE_REPO=cores/touchhle` 编 touchHLE 内核，然后 Xcode 编宿主 App（`CODE_SIGNING_ALLOWED=NO`）
7. `package-ipa.sh` + `verify-ipa.sh` — 装包、校验、出校验和

只出未签名包。TrollStore 假签名包（`--trollstore` / `--trollstore-permanent-jit`）这套流程不再产出，需要时在本地跑 `package-ipa.sh` 的对应参数即可。

## 已知需要盯的地方

- **`openh264`（`features = ["source"]`）和 `mimalloc`（`features = ["v2"]`）** 这两个依赖以前没在 iOS 上编译验证过，见 `MERGE-NOTES.md`。如果 run 挂在 `build-script-build` 上，先按那两条建议处理（关掉 openh264 的 source feature；或去掉 `src/lib.rs` 里的 `#[global_allocator]`）。
- **`Cargo.lock` 里 sdl2 的来源还是 git**，本地第一次 `cargo build` 会要求更新。CI 里直接 `cargo build` 时如果报 lock 不一致，跑一次 `cargo update -p sdl2 -p sdl2-sys` 再提交。
- **字体和 dylib 没进仓库**（`HyperHLE_fonts/`、`HyperHLE_dylibs/`，约 38MB）：编译不需要，运行需要。要出门能玩的包，得在 `build-host.sh` 之前把这些资源放进仓库或用 workflow 里的步骤下载。
- 子模块锁定的是写这个仓库时的提交（见 `git ls-tree HEAD vendor/`）；上游分支以后变了不会自动跟。

## 本地对比

想在自己 Mac 上复现同一套流程，看 `platform/ios/README.md` 和 `init-submodules.sh`（手动补齐 `vendor/`）；CI 里这一步由 `actions/checkout` 的 `submodules: recursive` 完成，两者等价。
