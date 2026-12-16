# Life Manager

个人生活管理系统：功能丰富，但使用轻松。Android 优先、Material 3、本地数据优先、模块化；首页不显示资产或消费金额，不设技能树、人生评分或强制打卡，AI 不作为核心功能依赖。

## V0.0.7 — 独立财务账本

- 人民币账户：名称、期初日期与余额、编辑、归档/恢复；归档保留历史。
- 收入、支出、同币种转账，金额以整数分保存；转账只改变两账户余额，不计入收支。
- 月度收入/支出、按账户及备注/分类筛选流水，支持编辑与删除后余额重算。
- 余额快照独立保存，显示实测余额及与当日账面差额，不重复累加；可以只定期记快照。
- SQLite v2 → v3 增量创建独立财务表，旧记录和设置保留。备份 v2 包含账本，仍可导入 v1 旧备份。
- 首页、普通日历和普通回顾不读取财务表；快记财务入口跳转独立账本。
- 完整 CI 与固定签名 APK 验证通过，PR #8 已合并 main；使用说明见 [财务账本](docs/FINANCE.md)。

### 已有提醒与重复计划

- 每条计划默认不提醒，可单独设置当天提醒时间；每天/每周/每月重复与提醒开关互相独立。
- 完成本次后以事务生成下一次，逾期不堆积；每月短月取月末，后续恢复原日期。历史完成记录仍保留。
- 通知只显示通用提示；完成、删除、关闭提醒后取消。手机重启、升级及时间/时区变化后恢复未来提醒。
- 系统通知未允许会明确提示，保存计划不受影响。采用系统普通定时通知，省电策略可能延迟，不承诺准点闹钟。
- 已通过完整 CI 和固定签名发行验证，PR #7 已合并 main；真机通知与覆盖安装待验收。

### 已有功能

- 愿望清单：想做 / 进行中 / 已实现、分类和搜索；实现时间、状态随编辑及备份保留。
- 训练回顾：月度记录、训练天数、组数与训练量，按动作筛选；仅汇总完整数据，排除私密记录。
- 继承五栏导航、浅深色主题、全屏分类记录、SQLite、月历、回顾及设备验证私密空间。
- 首页待办勾选、独立计划页、按日期分组、搜索、待办/已完成筛选、恢复待办。编辑已完成计划保留完成时间。
- 我的 → 备份与恢复：设备验证后导出 JSON；整包校验后事务合并，已有 ID 保留本机版本。备份包含私密记录且未加密，请妥善保存。
- 改为固定签名的 release APK；发行包名永久固定为 `com.lifemanager.app`。旧版随机 debug 签名导致无法覆盖安装，已停止将临时 debug APK 作为交付版本。

## 已有旧版记录？先不要卸载

V0.0.1–V0.0.3 使用旧包名 `com.lifemanager.life_manager`，CI 未留存每轮临时签名私钥。没有旧私钥无法原地升级，也不能从 APK 的公钥证书还原私钥。

V0.0.4 显示为“Life Manager 新版”，与旧版并存，安装不会删除旧记录。旧数据仍在旧 APP，不会自动出现在新版。方便连接 Windows 电脑时，使用 [旧版只读导出工具](scripts/export_legacy_data.py)，随后在新版“我的 → 备份与恢复”导入 JSON。详细说明见 [升级与数据保留](docs/UPGRADE_AND_BACKUP.md)。不要在核对导入完成前卸载旧版。

从 V0.0.4 新包开始，后续使用相同包名、相同持久化签名及递增 versionCode 覆盖升级。安卓真机升级验证仍需实际设备。

V0.0.7 沿用 V0.0.4–V0.0.6 的 `com.lifemanager.app` 包名和同一签名，versionCode 增至 7。正常应覆盖“Life Manager 新版”，不要卸载；真实手机升级尚需验收。

## 获取 APK

下载实际签名并校验的 `LifeManager-v0.0.7.apk`，交付记录见 [开发进度](docs/DEVELOPMENT_PROGRESS.md)。GitHub Actions 中 `*-unsigned` 是未签名中间产物，不能安装，也不作为最终交付。签名和后续发布规则见 [签名发布](docs/RELEASE_SIGNING.md)。

V0.0.7 已于 2026-12-16 完成签名交付并合并 main：58 项 Flutter 测试、5 项 Python 测试、2 项 Android 原生时间测试及静态分析通过；已核验与实际 V0.0.6 APK 包名、证书一致，versionCode 6 → 7。

## 验证与开发

Flutter 3.32.8 / Dart 3.8 / Java 17 / SQLite。现有 CI 进行静态分析、Flutter 测试、Python 迁移/签名工具测试、Android 提醒时间单测和 release APK 编译。

```bash
bash scripts/bootstrap_android.sh
flutter pub get
flutter analyze
flutter test
python -m unittest discover -s scripts/tests -v
flutter build apk --release
```

Android Gradle 包装器及资源由固定 Flutter 版本生成；Manifest、Kotlin Activity、app/build.gradle.kts 纳入版本管理。release 不回退至 debug 签名。

## 当前限制

数据库及 JSON 备份未加密；私密空间主要保护界面访问，全应用防常规截屏。财务预算、多币种、自动银行同步尚未实现；附件、录音、精确闹钟、自定义重复星期、训练计划、体重趋势、愿望附件和 AI 尚未完成。真实手机安装、文件选择器、系统验证及跨版本升级仍需真机验收。测试版不要作为唯一数据保存位置。

## 目录与文档

`lib/core` 主题与日期；`lib/domain` 模型；`lib/data` SQLite 与备份；`lib/features` 页面；`lib/shared` 公共组件；`test` 测试；`scripts` 构建、签名和迁移。

[产品需求](docs/PRD.md) · [界面设计](docs/UI_DESIGN.md) · [数据模型](docs/DATA_MODEL.md) · [AI 设计](docs/AI_DESIGN.md) · [路线图](docs/ROADMAP.md) · [Git 规范](docs/GIT_GUIDE.md)

公开仓库禁止提交真实记录、公司资料、私钥、密码、数据库及个人备份。
