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

## V0.0.5 愿望状态与训练汇总

- `details.wish_status`：`wishlist` / `active` / `fulfilled`，旧记录缺失字段默认 `wishlist`。
- `details.fulfilled_at`：实现时的 UTC ISO 8601 时间，离开已实现状态时移除；编辑同类愿望保留两项，转换为其他记录类型时不带入。
- SQLite 仍为 schema v2；备份格式仍为 version 1，新增愿望字段校验，不重建旧库。
- 训练统计按记录的 local_date 所属月份计算，训练天数按日期去重。仅 weight_grams 为非负整数、sets/reps 为正整数的记录参与组数和训练量汇总；训练量先以整数克乘组次累加，显示 kg·次。没有填写的数据不推断。
- 汇总与愿望模块在计数和分组前排除私密记录。训练动作按去首尾空白、压缩连续空白、英文小写合并，原始标题不变。


## V0.0.6 计划提醒与重复

仍使用 schema v2 的 details：`repeat` 为 none/daily/weekly/monthly（缺省 none）；`reminder_minute` 为 0–1439，当天本地分钟，缺失代表不提醒；`repeat_day` 保存月度原始日号；`next_id` 标记本次已创建的下一条计划，重试及恢复后完成不重复生成。

完成重复计划：事务更新本次 completed_at 和 next_id，同时插入下一次；插入失败整体回滚。下一次保留提醒、重复、隐私与备注，清除 completed_at / next_id。日期变化或重复规则变化后重新取日号，月末压缩不丢原始日号。备份仍为 format version 1，严格验证新字段，旧版无字段仍不提醒、不重复。通知缓存仅存 ID、日期、分钟及已投递标志，不含标题或备注。


## V0.0.7 实际财务模型

SQLite schema v3 通过增量迁移新增 accounts / money_entries / balance_snapshots，不删除、不重建 records 或 settings。

- accounts：id、name、currency（固定 CNY）、opening_date、opening_minor、archived。名称不可重复；期初日期为该日流水前余额基准。归档保留历史，恢复后可继续录入。
- money_entries：id、direction（income / expense / transfer）、account_id、destination_id、local_date、amount_minor、category、note、created_at、updated_at。金额为正整数分（最多 999999999999 分），输入不接受科学计数法、逗号或超过两位小数。转账来源目标必须不同，引用受外键约束；一条转账原子保存，双方余额由同一行推导。
- balance_snapshots：id、account_id、local_date、balance_minor、note、created_at、updated_at；每账户每天唯一。实测余额可为零或负数，仅做观察；不改变期初或流水。
- 账面余额 = 期初 + 收入 - 支出 - 转出 + 转入。快照差额 = 实测余额 - 截止快照日期的账面余额。转账不进入收支统计；归档账户仍计入月份历史收支，账户总览合计仅含未归档账户。
- 所有财务日期不得早于对应账户期初或晚于今天。调整期初日期会验证已存流水/快照；不允许把已有条目留在基准日前。无自动资金流水导入或真实银行接口。
- 财务数据不写入普通 records，因此首页/日历/普通回顾不会显示金额。

备份 version 2 在原 records 外新增 finance（accounts、entries、snapshots）。旧 version 1 可导入；旧版 APP 会拒绝 v2，不会悄悄丢弃财务内容。恢复在单一事务合并四类数据，已有 ID 保留本机版本；先验证合并后的账户引用、日期及同日快照唯一性，冲突拒绝整包。最大 10 MB / 合计 20000 条；仍未加密，不包含附件与设置。

## V0.0.8 预算与统计

SQLite schema v4 增量创建 monthly_budgets（month TEXT PRIMARY KEY，amount_minor INTEGER），每月一个人民币总支出预算。月份格式 YYYY-MM、1900–2100，金额为正整数分且不超出现有金额上限。既有表不改动。统计从流水按自然月重新汇总，归档历史仍计入，转账/期初/快照排除；不持久化容易过时的统计结果。

备份 version 3 的 finance 新增必填 budgets 数组；v1/v2 仍可导入，旧版会拒绝 v3。预算条目计入总数上限，按 month 去重保留本机值，与记录及其他财务数据同事务恢复。
