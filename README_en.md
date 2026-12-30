# Hiddify (Official sing-box)

[简体中文](README.md) | English

A streamlined **official upstream `sing-box` GUI client** adapted from Hiddify UI, removing the forked core and unnecessary outbound calls for an out-of-the-box proxy experience (Windows / Linux / Android).

## Key Features

- **Dual Official `sing-box` Cores**: Built directly on upstream `sing-box`. Windows and Linux ship with both **Stable (`v1.14.12`) + Beta (`v1.15.0-beta.7`)** bundled for one-click switching and independent per-channel updates (from [duanyunlun/hiddify-core](https://github.com/duanyunlun/hiddify-core)).
- **Out-of-the-Box Defaults**: Mainland China (`cn`) blacklist routing, desktop system proxy / mobile TUN, and standard DNS (`223.5.5.5` + `https://1.1.1.1/dns-query`).
- **Quick Rules & Rule Market**: Retains route rules while adding Quick Rules (Direct / Proxy) and a Rule Market (MetaCubeX / SagerNet).
- **Minimal Outbound Traffic**: Removes free profiles, Sentry telemetry, device info reporting, upstream auto-update/promo dialogs, GeoIP probing, and dead-RPC UI entries. No background requests beyond user subscriptions and manual updates.
- **Simple Node Management**: Supports proxy icon/flag detection and concurrent group latency testing (`URLTest`).

## Downloads

Download packages from [Releases](https://github.com/duanyunlun/hiddify-app/releases/latest):

| Platform | Files |
|---|---|
| Windows x64 | `Hiddify-Windows-Portable-x64.zip` (portable), `Hiddify-Windows-Setup-x64.exe` (installer) |
| Linux x64 | `Hiddify-Linux-x64.AppImage`, `Hiddify-Debian-x64.deb`, `Hiddify-rpm-x64.rpm` |
| Android | `Hiddify-Android-arm64.apk`, `Hiddify-Android-arm7.apk`, `Hiddify-Android-x86_64.apk`, `Hiddify-Android-universal.apk` |

> Note: macOS / iOS are not packaged in this fork; Android APKs are debug-signed for direct sideloading; checksums are provided in `SHA256SUMS.txt`.

## Local Development

```bash
make common-prepare
flutter test
flutter build linux --debug
```

## Related Repositories & License

- Companion Core: [duanyunlun/hiddify-core](https://github.com/duanyunlun/hiddify-core)
- Upstream: [hiddify/hiddify-app](https://github.com/hiddify/hiddify-app) · [SagerNet/sing-box](https://github.com/SagerNet/sing-box)
- License: GPL-3.0
