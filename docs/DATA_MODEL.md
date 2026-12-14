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
