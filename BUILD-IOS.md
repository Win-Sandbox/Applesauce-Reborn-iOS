# 用 GitHub Actions 打 iOS 包

这个仓库可以直接在 GitHub 的 macOS runner 上编译出 iOS 用的 `.ipa`，不需要你自己的 Mac，也不需要 Apple 开发者账号、证书或描述文件 —— 产物是**未签名**的，装机时由 AltStore / Sideloadly / StikDebug 在设备侧签名。

## 怎么跑

1. 打开仓库 **Actions** 页 → 左侧 **Build iOS IPA** → 右侧 **Run workflow**。
2. `trollstore_builds` 默认勾选：会额外产出两个 TrollStore 假签名包（只影响是否多打两个包，不影响主包）。
3. 等 30–60 分钟，进这次 run 的 **Artifacts** 下载 `Applesauce-iOS-ipa`。

推一个 `v*` 标签（例如 `git tag v0.4.1 && git push origin v0.4.1`）时，除了 Artifacts，还会把这些 IPA 直接挂到 GitHub Release 上。

## 产物

| 文件 | 用途 |
| --- | --- |
| `Applesauce-iOS-unsigned.ipa` | iOS 17.4+，装好后用 StikDebug 的闪电按钮开 JIT |
| `Applesauce-iOS-trollstore.ipa` | iOS 15.0–17.0 + TrollStore，每次启动前在 TrollStore 里 **Enable JIT** |
| `Applesauce-iOS-trollstore-permanent-jit.ipa` | iOS 15.0–17.0 + TrollStore + A11 及更老芯片，JIT 常开 |

每个包旁边都有一份 `.sha256`。`platform/ios/scripts/verify-ipa.sh` 在打包后会校验每个包的结构、架构和 entitlements，校验失败会让这次 run 直接失败，所以能下载到手上的包都是验过的。

## 工作流做了什么

对应 `platform/ios/README.md` 里那套手动步骤：

1. `actions/checkout` 递归拉取子模块（`vendor/` 下 6 个第三方库）
2. 装 `ldid`（只给 TrollStore 包假签名用），`rustup target add aarch64-apple-ios`
3. 下载并缓存 Boost 1.81.0 头文件
4. `build-sdl-shared.sh iphoneos` — SDL2 编成共享库
5. `build-rust.sh aarch64-apple-ios Release` — 模拟器内核编成 dylib
6. `build-host.sh iphoneos Release` — Xcode 编宿主 App（`CODE_SIGNING_ALLOWED=NO`）
7. `package-ipa.sh` + `verify-ipa.sh` — 装包、校验、出校验和

## 已知需要盯的地方

- **`openh264`（`features = ["source"]`）和 `mimalloc`（`features = ["v2"]`）** 这两个依赖以前没在 iOS 上编译验证过，见 `MERGE-NOTES.md`。如果 run 挂在 `build-script-build` 上，先按那两条建议处理（关掉 openh264 的 source feature；或去掉 `src/lib.rs` 里的 `#[global_allocator]`）。
- **`Cargo.lock` 里 sdl2 的来源还是 git**，本地第一次 `cargo build` 会要求更新。CI 里直接 `cargo build` 时如果报 lock 不一致，跑一次 `cargo update -p sdl2 -p sdl2-sys` 再提交。
- **字体和 dylib 没进仓库**（`HyperHLE_fonts/`、`HyperHLE_dylibs/`，约 38MB）：编译不需要，运行需要。要出门能玩的包，得在 `build-host.sh` 之前把这些资源放进仓库或用 workflow 里的步骤下载。
- 子模块锁定的是写这个仓库时的提交（见 `git ls-tree HEAD vendor/`）；上游分支以后变了不会自动跟。

## 本地对比

想在自己 Mac 上复现同一套流程，看 `platform/ios/README.md` 和 `init-submodules.sh`（手动补齐 `vendor/`）；CI 里这一步由 `actions/checkout` 的 `submodules: recursive` 完成，两者等价。
