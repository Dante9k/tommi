# Tommi 1.1.31 for Windows (unreleased preview)

The idle-return animation starts its clock at the first composition frame, so window setup and trajectory preparation no longer consume its opening. Repeated callbacks for the same composition time are ignored, and vine samples/normals are reused to reduce temporary allocations. The stem-biting bud from 1.1.30 is retained.

Native regressions include rendering, focus, preferences, language switching, mouse capture/pickup with system animations disabled, and the inactivity deadline. Three real animation runs are measured against the PR base on the same Windows runner; see [validation notes](VALIDATION.md) for results and remaining device coverage.

Build `Tommi-1.1.31-Setup.exe` or the portable ZIP. Quit the old app before upgrading. Windows 10/11 x64 and .NET Framework 4.8; installer and application remain unsigned. macOS 1.1.20 aligns the hanging interaction and in-app language choices; see [platform parity](PLATFORM-PARITY.md). This preview has not been released or deployed to the website.

## 简体中文

挂回动画从第一帧开始计时，窗口准备和轨迹计算不再消耗开头的播放时间。同一合成时刻的重复回调只处理一次，枝条取样和法线复用，减少临时数组；保留 1.1.30 的芽头咬合交互。

验证包含渲染、专注、设置、语言切换、关闭系统动画时的真实鼠标摘取和一分钟闲置期限。同一 Windows 测试机执行三轮动画并对照原版，结果与设备边界见[验证记录](VALIDATION.md)。

构建 `Tommi-1.1.31-Setup.exe` 或便携 ZIP，升级前正常退出旧版。支持 Windows 10/11 x64、.NET Framework 4.8；程序和安装器尚未签名。Mac 1.1.20 对齐枝条交互与应用内语言切换，详见[双端功能对照](PLATFORM-PARITY.md)。本预览版尚未发布或部署到官网。
