# Hiddify (Official sing-box)

简体中文 | [English](README_en.md)

基于 Hiddify UI 精简改造的**官方上游 `sing-box` 图形客户端**，移除魔改内核与非必要外联，专注开箱即用的代理体验（支持 Windows / Linux / Android）。

## 核心特性

- **官方 `sing-box` 双核心**：基于官方上游 `sing-box`，Windows / Linux 内置 **Stable (`v1.14.12`) + Beta (`v1.15.0-beta.7`)** 双核心，支持一键切换与独立更新（来源：[duanyunlun/hiddify-core](https://github.com/duanyunlun/hiddify-core)）。
- **开箱即用默认配置**：默认中国大陆（`cn`）黑名单分流、桌面端系统代理 / 移动端 TUN、标准 DNS（`223.5.5.5` + `https://1.1.1.1/dns-query`）。
- **快捷分流与规则市场**：保留原有路由规则，新增「快捷规则（直连 / 走代理）」与「规则市场（MetaCubeX / SagerNet）」。
- **隐私与外联精简**：已移除免费节点、Sentry 遥测、设备信息上报、上游自动更新/推广弹窗、GeoIP 探测与失效功能入口；除用户订阅与手动更新外无额外后台外联。
- **简洁节点管理**：支持节点图标/国旗识别与分组并发延迟测速。

## 下载

前往 [Releases](https://github.com/duanyunlun/hiddify-app/releases/latest) 下载：

| 平台 | 文件 |
|---|---|
| Windows x64 | `Hiddify-Windows-Portable-x64.zip`（便携版）、`Hiddify-Windows-Setup-x64.exe`（安装包） |
| Linux x64 | `Hiddify-Linux-x64.AppImage`、`Hiddify-Debian-x64.deb`、`Hiddify-rpm-x64.rpm` |
| Android | `Hiddify-Android-arm64.apk`、`Hiddify-Android-arm7.apk`、`Hiddify-Android-x86_64.apk`、`Hiddify-Android-universal.apk` |

> 说明：当前仓库暂不打包 macOS / iOS；Android APK 使用 debug 签名，可直接侧载安装；Release 附带 `SHA256SUMS.txt` 校验文件。

## 本地开发

```bash
make common-prepare
flutter test
flutter build linux --debug
```

## 相关仓库与许可

- 配套核心：[duanyunlun/hiddify-core](https://github.com/duanyunlun/hiddify-core)
- 上游项目：[hiddify/hiddify-app](https://github.com/hiddify/hiddify-app) · [SagerNet/sing-box](https://github.com/SagerNet/sing-box)
- 许可证：GPL-3.0
