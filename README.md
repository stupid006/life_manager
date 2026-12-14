# Life Manager

个人生活管理系统：一款功能丰富但使用轻松的个人生活管理 APP。

## 产品原则

Android 优先、现代 Material 3、本地数据优先、模块化；首页不显示资产或消费金额，不设置技能树或人生评分，不强制打卡，AI 辅助而非强制依赖。

## V0.0.4（开发测试版）

在 Android 基础框架上补充记录详情、编辑、删除确认及 SQLite 持久化自动化测试：五栏导航、浅色/深色/跟随系统、文字快速记录、本地 SQLite、月历与基础回顾。私密空间使用 Android 系统身份验证，失焦锁定；尚未加密数据库。本版本全应用禁止常规截图。财务只提供独立入口，尚未实现真实账本；AI、附件、备份、完整健身/待办/愿望模型均未完成。请勿将测试版作为唯一数据保存位置。

V0.0.3 重构全屏快速记录：日记正文优先、标题选填、心情；训练动作与重量/组次；计划优先级；愿望分类；未保存退出确认。SQLite v2 增量迁移保留旧记录。财务、附件与录音仍未开放。

当前交付状态以 [开发进度](docs/DEVELOPMENT_PROGRESS.md) 和 [Android CI](https://github.com/stupid006/life_manager/actions/workflows/android-ci.yml) 为准，只有分析、测试、构建实际成功后才算通过。

V0.0.4 增加首页 → 查看全部计划：跨日期待办、完成/恢复、搜索与状态筛选。普通列表及计数排除私密计划；私密空间验证后可通过详情修改完成状态。计划状态保存在 SQLite，编辑事项和日期不会清除完成时间。

## 获取 APK

打开 Android CI，选择成功的 V0.0.4 构建，下载 Artifacts 中的 LifeManager-v0.0.4-debug ZIP，解压 APK 后安装。测试包使用 debug 签名，不是正式发布包；构建产物保留 30 天。

## 开发

Flutter 3.32.8 / Dart 3.8 / Java 17 / SQLite。GitHub Actions 提供云端构建，不需要本地环境。开发者如需本地复现：

```bash
bash scripts/bootstrap_android.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Android Gradle 包装器及默认资源由固定 Flutter 版本生成；自定义 Android Manifest 和 Kotlin Activity 已纳入版本管理。

## 目录与文档

- lib/core：主题、日期工具
- lib/domain：记录模型
- lib/data：存储接口和 SQLite
- lib/features：各模块页面
- lib/shared：公共组件
- test：单元与组件测试
- [产品需求](docs/PRD.md) · [界面设计](docs/UI_DESIGN.md) · [数据模型](docs/DATA_MODEL.md) · [AI 设计](docs/AI_DESIGN.md) · [路线图](docs/ROADMAP.md) · [Git 规范](docs/GIT_GUIDE.md)

公开仓库：禁止提交真实生活记录、公司资料、密钥、数据库和个人备份。
