# gracesplit（工作区）

本仓库原本用 Theos 构建（`make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless`）。本机没有 Theos，
本工作区为外部构建，**目前不产出 .deb**，只做源码级修改与本机 toolchain 的编译验证。

## 源码地图

- `gracesplit/` —— SpringBoard 侧 `gracesplit.dylib`（本次任务未改动）
- `gracesplit-app/` —— 应用/键盘侧 `gracesplit-app.dylib`，注入进程由 `gracesplit-app.plist` 决定
- `gracesplitprefs/` —— 设置面板
- `control`、`layout/` —— 打包描述与文件布局
- `tools/fixups.py`、`tools/objc_isa.py`、`tools/pac.py` —— 原 build 的 `before-package` 步骤使用

## 本机可用的验证方式（不含打包）

用当前 toolchain 直接编译应用侧源码（无需 Theos）：

```
clang -c -fobjc-arc -Wall -Werror -arch arm64e -miphoneos-version-min=16.0 \
      -Igracesplit-app gracesplit-app/gracesplit-app.m -o .analysis/gs-app.o
clang -dynamiclib -arch arm64e -miphoneos-version-min=16.0 -fobjc-arc \
      -Wl,-install_name,gracesplit-app.dylib .analysis/gs-app.o -o .analysis/gs-app.dylib \
      -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics
```

第二条能把所有外部符号（`notify_*`、`NSMapGet`、`objc_msgSendSuper` 等）都链接解析掉，
是「代码引用无误」的最强验证；仍不能证明运行期行为。

## 已知限制

- 没有 `otool-classic` / `llvm-objdump`，无法对已有二进制做反汇编级别的核对。
- 不能安装、不能 respring（任务要求），也没有在 iOS 17.2.1 真机上跑过 SafariViewService 场景。
- `Makefile` 的 `before-package` 依赖 `$THEOS` 与 `ldid`/`codesign`，本机跑不通；需要打包时在带 Theos 的机器上执行。