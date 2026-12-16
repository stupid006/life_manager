# 固定签名发布

## 不可变约定

- 从 V0.0.4 起正式测试交付包名 `com.lifemanager.app`，namespace/Kotlin 类仍为 `com.lifemanager.life_manager`。
- `pubspec.yaml` 的 build number 必须递增：V0.0.4 为 `0.0.4+4`，V0.0.5 为 `0.0.5+5`，V0.0.6 为 `0.0.6+6`，V0.0.7 为 `0.0.7+7`，V0.0.8 为 `0.0.8+8`。
- 证书 SHA256 固定在 `docs/signing-certificate.sha256`。后续不能为图方便重新生成私钥、改包名或回退临时 debug 签名。
- 首个持久化 PKCS12 密钥已私下保存为 `LifeManager-private-signing-backup.zip`，内含密钥、密码文件与证书；绝不能上传至公开 Git 仓库或 GitHub Actions artifacts。后续开发会话在用户私有已保存文件中按此文件名检索并恢复；若无法取得，停止发行签名步骤，不能自动新建替代密钥。

## 构建与交付

CI 构建无签名 release APK，`*-unsigned` artifact 仅用于内部交接。当前 GitHub 连接器不能配置 Actions secrets，浏览器未登录；没有假装配置成功。最终发行在受控工作环境完成签名并私下交付，签名之前不得将中间 APK 提供给用户安装。

```bash
python scripts/sign_apk.py \
  --apk input-unsigned.apk --output dist/LifeManager-v0.0.8.apk \
  --key /private/life-manager-release.p12 --password /private/password.txt \
  --tools /path/to/android-sdk/build-tools/35.0.0 \
  --previous-apk /private/releases/LifeManager-v0.0.7.apk
```

脚本在签名前校验密钥证书、固定包名和非 debug 构建；执行 16 KB 对齐、apksigner 签名及校验，并输出 APK SHA256 与签名验证报告。证书不匹配直接失败，输出文件存在时拒绝覆盖。

后续可由用户把同一密钥配置为 GitHub Actions secrets，实现 CI 内签名；该步骤尚未完成，不影响当前私下签名交付。不能把缓存当成唯一密钥保管位置，缓存失效会再次导致签名改变。

## 旧版本

旧包名及随机签名无法与新签名直接兼容。V0.0.4 采用一次性并行安装，保留旧 APP 与数据，待备份验证后迁移。新包未来不再换包名；不得要求用户通过卸载来进行常规升级。

## 已验证实现

2026-12-15 已完成 V0.0.4 实际签名：v1/v2/v3 验证通过，固定证书与包名检查通过。PKCS12 的私钥密码沿用 keystore 密码，脚本仅传一次 `--ks-pass file:`；不能对同一个单行密码文件再传 `--key-pass file:`，否则 apksigner 会读取下一行导致失败。错误证书和覆盖已有发行文件均已实测拒绝。

从 V0.0.5 起发行时传入上一版已签名 APK，额外校验新旧包名和证书一致、versionCode 严格递增；同版本、降级、改包名及证书变化都会拒绝。此检查不能替代真实安卓设备安装验证。

2026-12-15 已用实际 V0.0.4 发行文件作为 `--previous-apk`，成功签名 V0.0.5 并通过上述检查：同包名、同证书、versionCode 4 → 5，v1/v2/v3 与 16 KB 对齐验证通过。最终 APK 校验值及 CI 记录见 [开发进度](DEVELOPMENT_PROGRESS.md)。

2026-12-15 已完成 V0.0.6 同签名发行，并以实际 V0.0.5 APK 核验包名、证书一致与 versionCode 5 → 6；签名 v1/v2/v3 及 16 KB 对齐检查通过，真机升级仍待验收。

2026-12-16 已完成 V0.0.7 同签名发行，以实际 V0.0.6 APK 核验包名、证书一致及 versionCode 6 → 7；v1/v2/v3 签名与 16 KB 对齐验证通过。最终文件大小及 SHA256 见开发进度，真实手机覆盖安装待验收。

2026-12-16 已完成 V0.0.8 同签名发行，以实际 V0.0.7 APK 核验包名、证书一致及 versionCode 7 → 8；非 debuggable、v1/v2/v3 签名与 16 KB 对齐验证通过。真实手机覆盖安装仍待验收。
