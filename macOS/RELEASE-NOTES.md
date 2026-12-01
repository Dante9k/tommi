## Tommi for macOS 1.1.19 Preview (unreleased)

Reminders and preview timeouts continue while menus are open. Preferences shows Stop preview throughout playback, including after reopening the window. Saved deadlines retain fractional seconds, so relaunching does not shorten the last second. Existing ISO 8601 settings remain readable; new deadlines use fractional Unix timestamps. Cancel an active timer before downgrading to 1.1.18.

Regression checks cover menu tracking, actual Preferences button actions, automatic preview cleanup, repeated relaunches and legacy settings. Platform results and remaining physical-device checks are in [validation notes](VALIDATION.md).

Quit the running app before replacing Tommi.app. macOS 13+, universal Apple Silicon and Intel; ad-hoc signed preview.

## 简体中文

修复菜单打开时提醒延后、设置页无法停止预览、重启计时提前不足一秒的问题。预览按钮随真实状态更新，重新打开设置和自动停止后仍正确。旧 ISO 8601 设置可以直接读取；新版截止时刻使用带小数的 Unix 时间戳，降回 1.1.18 前请先取消进行中的计时。

已补充菜单追踪、实际预览按钮操作、自动清理、连续重启和旧设置迁移验证。平台结果与实机验收边界见[验证记录](VALIDATION.md)。替换应用前请正常退出旧版；支持 macOS 13+、Apple Silicon 和 Intel，仍为临时签名预览版。
