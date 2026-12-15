# 数据模型（目标设计）
SQLite，版本化迁移；UUID 主键，时间戳 UTC，另存发生地本地日期与时区，日历按本地日期查询。
- records(id, kind, local_date, occurred_at, timezone, title, note, privacy, created_at, updated_at)
- accounts(id, name, currency, opening_minor, archived)
- transactions(record_id, direction, amount_minor, currency, account_id, destination_account_id, category_id)
- balance_snapshots(id, account_id, local_date, balance_minor)
- workouts(record_id, exercise, weight_grams, sets, reps)
- tasks(record_id, due_at, completed_at)
- attachments(id, record_id, local_path, mime_type)
- settings(key, value)
金额使用整数最小货币单位；转账不计入收支，账户不同且同币种，原子写入。余额快照是独立观察值，不与流水重复累计。外键及日期索引；删除、备份恢复使用事务。备份包含 schema_version、数据与附件清单，恢复先校验。禁止真实数据进入 Git。


## V0.0.3 实现约定
SQLite schema v2 为 records 增加 details TEXT NOT NULL DEFAULT '{}'（JSON），增量 ALTER TABLE 保留 v1 数据。日记 mood/auto_title、训练 weight_grams/sets/reps、计划 priority、愿望 category 按类型保存；训练三项可全部留空，填写则完整校验。此字段为过渡模型，不替代后续独立结构化表；财务未开放。

## V0.0.4 计划完成状态

沿用 schema v2：计划的 `details.completed_at` 为可选 UTC ISO 8601 字符串，存在有效时间表示已完成，缺失表示待办（兼容旧数据）。恢复待办删除此字段；完成/恢复仅改变 details 和 updated_at，保留 ID、创建时间、发生日期和隐私标记。编辑同类型计划保留完成时间，转换为其他类型时不带入完成状态。`local_date` 当前表示计划安排日期，不是精确截止时刻。正式 tasks 表、截止时间和提醒留待后续迁移。

## V0.0.4 备份格式

JSON 根对象 `format: life_manager_backup`、`version: 1`、`created_at`、`records`。records 使用 SQLite 映射字段，details 仍为 JSON 字符串，兼容旧版导出工具补齐空 details。整包校验 ID 唯一、枚举、日期、时间戳、时区和详细字段类型后才写入。恢复为 SQLite 事务合并，已有 ID 不覆盖；写入失败整批回滚。不备份主题、附件，备份包含私密记录且未加密。
