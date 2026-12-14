# 开发进度

## V0.0.1 — Android 基础框架

日期：2026-12-14。开发分支：feature/v0.0.1-android-foundation。

| 项目 | 状态 |
| --- | --- |
| Flutter 项目、模块目录、Android 启动配置 | CI 初始化成功 |
| Material 3、中文、五栏导航、主题 | 已实现，静态分析和组件测试通过 |
| 首页财务隔离 | 首页隐私过滤测试通过 |
| 记录底部面板、日期、文字表单、月历、回顾 | 基础实现，组件测试通过 |
| 本地 SQLite v1、主题设置 | 已实现，待真机持久化验证 |
| GitHub Actions 静态检查、测试、APK | CI 全部通过，APK 已上传 |
| 合并 main、APK 交付 | PR #2 已合并，CI 安装包已上传；真机待验收 |

## 实现取舍

- 使用固定 Flutter 版本在 CI 生成 Android 平台包装器及默认资源；保留自定义 Manifest 和 Activity。
- 记录按钮为中间动作入口，保存后返回原页面；日记、训练、计划、愿望仅支持文字记录，不等同完整模块。
- 财务暂时为占位入口，不保存真实金额。首页排除所有财务及私密条目；日历隐藏其内容，回顾排除。
- 私密标记仅隐藏列表内容，不是加密。私密记录详情暂未开放。本地数据库没有加密；Android 自动备份默认禁用。
- SQLite 仅实现 records 和 settings；时区字段暂存发生时的 UTC 偏移分钟数，未来再增加 IANA 时区和完整模型迁移。
- 未实现编辑删除、计划完成、结构化训练、账本、备份恢复、AI、模块配置。测试版勿存唯一副本。
- APK 使用临时 debug 签名，跨构建更新可能需要先卸载（会丢失本地数据）。正式签名与真机验收留待后续。

## 验证门槛

flutter analyze、flutter test、flutter build apk --debug 全部成功后才可合并。真实安卓设备安装、重启持久化、长文本与不同屏幕尺寸需要额外真机验收。不得将未验证事项标记完成。

## CI 验证记录（2026-12-14）

- 验证提交：`1e38ec34542cd529f081eb161e831fab815d20ca`。
- [PR CI](https://github.com/stupid006/life_manager/actions/runs/49249626773)：初始化、依赖解析、静态分析、3 项自动化测试、debug APK 构建、校验文件生成、产物上传均成功。
- 第一轮修复两处控制流 lint；第二轮修正日历惰性列表测试的滚动操作；第三轮通过。
- [APK 下载 ZIP](https://github.com/stupid006/life_manager/actions/runs/49249626773/artifacts/16732309577)（需登录 GitHub，2027-01-13 到期）。
- [PR #2](https://github.com/stupid006/life_manager/pull/2) 已合并，合并提交 `7e982f680e127d6637e5c02ede3dbdf1ffe0e294`。
- 真机安装、数据库重启持久化、不同屏幕尺寸以及正式签名尚未验证。
