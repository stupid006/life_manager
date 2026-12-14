# 升级与数据保留

## 当前用户已有记录，暂时无法连接电脑

保持旧 APP 安装，不清除数据，不卸载。V0.0.4“Life Manager 新版”使用新包名并行安装，不会读取或删除旧 APP 的数据。旧记录暂留旧版，新记录可写入新版，之后导入会合并而非覆盖。

## 方便连接 Windows 电脑时

1. 从 Google 官方下载 [Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools)，解压；安装 Python 3（若已有则无需再装）。
2. 手机开启开发者选项中的 USB 调试，连接自己的电脑，解锁手机并确认该电脑的调试授权。仅连接一台手机。
3. 下载 `scripts/export_legacy_data.py`，在电脑执行（adb.exe 路径替换成自己的位置）：

   ```powershell
   py export_legacy_data.py --adb "C:\platform-tools\adb.exe"
   ```

4. 工具只暂停旧 APP 写入，然后通过 debug 包的 run-as 读取数据库及 WAL；保留原始 TAR，校验 SQLite 完整性，再生成新版支持的 JSON 和 SHA256。不会卸载、清除或写回手机数据库，不打印记录正文。
5. 成功时显示记录数和输出位置。若失败，停止迁移并保持旧 APP 安装，不要尝试卸载修复。
6. 把 `LifeManager-legacy-backup.json` 复制到手机。在新版“我的 → 备份与恢复 → 从文件恢复”完成设备身份验证，选择该文件并确认合并导入。
7. 核对日记、日期、私密记录、训练等内容，再决定是否移除旧版。保留原始 TAR 和 JSON 的独立副本；本流程不自动卸载旧 APP。

本机厂商若禁用 run-as 或 USB 调试，需要单独确认方案。工具已用合成 SQLite+WAL 测试；真实手机导出与导入仍待用户执行验收。

## 新版日常备份

“我的 → 备份与恢复 → 导出备份”，通过设备验证并确认后选择文件保存位置。包含所有记录（含私密记录），JSON 未加密；不包含主题设置或附件。使用安卓系统文件选择器，不申请全盘存储权限。最大 10 MB / 20,000 条。

恢复先校验整个文件，确认后 SQLite 事务合并：新增不存在的 ID，相同 ID 跳过并保留本机内容；任一写入失败回滚整批。不能把恢复描述为覆盖所有现有数据。
