## Tommi for macOS 1.1.20 Preview (unreleased)

Matches Windows 1.1.31's hanging-tomato workflow: 96-point pickup, short-pull rebound, one-minute editing idle return, perspective vine motion and the stem-biting bud. Active timers, reminders and preferences keep their existing behavior. Reduced Motion uses immediate transitions, and settled fruit stops requesting frames.

Preferences now offers System / English / 简体中文. Switching preserves the timer, position, hidden state and active reminder, and the selection persists. Includes all 1.1.19 fixes below. Public Mac downloads remain at 1.1.18; this source update does not publish a release.

Cross-platform model samples compare the actual C# and Swift implementations. Native UI checks and physical-device limits are recorded separately in [platform parity](../docs/PLATFORM-PARITY.md) and [Mac validation](VALIDATION.md); matching trajectories do not establish pixel-identical output or universal frame-rate stability.

### 简体中文

对齐 Windows 1.1.31 的挂枝流程：96 点下拉摘取、短拉回弹、编辑闲置一分钟自动挂回、透视枝条运动与芽头咬合。计时、提醒和偏好设置保留原行为；减少动态效果时直接切换，停稳后停止逐帧绘制。

偏好设置新增跟随系统／English／简体中文，切换保留计时、位置、隐藏状态和提醒，并保存选择。包含下方 1.1.19 修复。公开 Mac 下载仍为 1.1.18，本次源码更新尚未发布。跨端样本对照与实机验收边界见[双端功能对照](../docs/PLATFORM-PARITY.md)。

## Tommi for macOS 1.1.19 Preview (unreleased)

Reminders and preview timeouts continue while menus are open. Preferences shows Stop preview throughout playback, including after reopening the window. Saved deadlines retain fractional seconds, so relaunching does not shorten the last second. Existing ISO 8601 settings remain readable; new deadlines use fractional Unix timestamps. Cancel an active timer before downgrading to 1.1.18.

Regression checks cover menu tracking, actual Preferences button actions, automatic preview cleanup, repeated relaunches and legacy settings. Platform results and remaining physical-device checks are in [validation notes](VALIDATION.md).

Quit the running app before replacing Tommi.app. macOS 13+, universal Apple Silicon and Intel; ad-hoc signed preview.

## 简体中文

修复菜单打开时提醒延后、设置页无法停止预览、重启计时提前不足一秒的问题。预览按钮随真实状态更新，重新打开设置和自动停止后仍正确。旧 ISO 8601 设置可以直接读取；新版截止时刻使用带小数的 Unix 时间戳，降回 1.1.18 前请先取消进行中的计时。

已补充菜单追踪、实际预览按钮操作、自动清理、连续重启和旧设置迁移验证。平台结果与实机验收边界见[验证记录](VALIDATION.md)。替换应用前请正常退出旧版；支持 macOS 13+、Apple Silicon 和 Intel，仍为临时签名预览版。
