# gracesplit（工作区）

本仓库用 Theos 构建（`make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless`）。本机没有 Theos，
本工作区为外部构建，deb 有两条产出路线：

- **本机**：`apelin_project_build` 跑 `apelin/build.sh`，用 Apelin 的 toolchain（Apple clang，会签 arm64e 的 objc isa）
  编 roothide（仅 arm64e）或 rootless（arm64 + arm64e）包，再用 `apelin_package_install` 装。
- **GitHub Actions**：`.github/workflows/build.yml` 在 `ubuntu-22.04` 上用 Theos + L1ghtmann Linux toolchain
  出 **arm64 单架构** rootless 包，产物直接挂到 `latest-ci` 这个 prerelease，下载地址形如
  `https://github.com/aichihongluobudetuzi/gracesplit/releases/download/latest-ci/com.iosdump.gracesplit_1.0.0_iphoneos-arm64.deb`。

## 为什么 CI 只出 arm64

- 该 Linux clang 不接受 `-fptrauth-objc-isa`，arm64e 代码里没有 `pacda`，`tools/pac.py` 会以
  `pacda (0) < block-isa loads (N)`（或 `loads-without-nearby-pacda`）中止 —— 这是正确判定，这种切片运行期必崩。
- macOS runner 在这个账号上拿不到：作业排队十几分钟后被取消，`runner_id: 0`。
- 因此 CI 传 `ARCHS=arm64`，`control` 的 `Architecture` 也是 `iphoneos-arm64`；工作流会核对 deb 的架构字段、
  并确认包内没有 arm64e 切片。要 arm64e 就用本机 `apelin/build.sh` 那条路线。
- 两个 Makefile 里的 `ARCHS := arm64 arm64e` 只是默认值，`make ARCHS=arm64` 会覆盖它。

## 源码地图

- `gracesplit/` —— SpringBoard 侧 `gracesplit.dylib`（本次任务未改动）
- `gracesplit-app/` —— 应用/键盘侧 `gracesplit-app.dylib`，注入进程由 `gracesplit-app.plist` 决定
- `gracesplitprefs/` —— 设置面板
- `control`、`layout/` —— 打包描述与文件布局
- `tools/fixups.py`、`tools/objc_isa.py`、`tools/pac.py` —— `before-package` 步骤使用：改写 arm64e 的
  isa / superclass / 常量对象 isa 槽位为 AUTH 形式，再校验 `pacda` 与 `0x6ae1` 判别子。

## 编译告警上的坑

这套 clang 不认识 `-Wno-unused-but-set-variable`、`-Wno-unused-but-set-global`，而构建带 `-Werror`，
所以两个 Makefile 里这两项换成了 `-Wno-unknown-warning-option`。再加 GCC 专有 `-Wno-*` 时要留意同样的问题。

## 本机可用的验证方式

```
clang -c -fobjc-arc -Wall -Werror -arch arm64e -miphoneos-version-min=16.0 \
      -Igracesplit-app gracesplit-app/gracesplit-app.m -o .analysis/gs-app.o
clang -dynamiclib -arch arm64e -miphoneos-version-min=16.0 -fobjc-arc \
      -Wl,-install_name,gracesplit-app.dylib .analysis/gs-app.o -o .analysis/gs-app.dylib \
      -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics
```

第二条能把所有外部符号（`notify_*`、`NSMapGet`、`objc_msgSendSuper` 等）都链接解析掉，
是「代码引用无误」的最强验证；仍不能证明运行期行为。arm64 单切片下 `tools/objc_isa.py` 与
`tools/pac.py` 都会直接通过（它们只看 arm64e 切片），可用 `.analysis/ci/*.dylib` 复现 CI 的 `before-package`。

## 已知限制

- 没有 `otool-classic` / `llvm-objdump`，无法对已有二进制做反汇编级别的核对。
- 设备上没装这个包、也没 respring，SafariViewService 崩溃与键盘功能都还没有实机回归。
- 仓库里随附的两个旧 deb 与本仓库的新构建无关。