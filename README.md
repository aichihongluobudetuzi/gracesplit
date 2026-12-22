# 优雅分屏

分屏插件：浮窗、收纳条、上下分屏、组卡片（可存到主屏幕）；配合 GraceScript 可在浮窗里后台跑脚本。

仅在iOS17.0简单试了一下，有问题自行解决

## 编译

需要 Theos

    make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless

roothide 需要 roothide 版 Theos：

    make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
