---
applyTo: '**/*.ts, **/*.js, **/*.mjs, **/*.cjs'
description: 'BullMQ 标识约束——queue name / job name / jobId / Job Scheduler id 的跨进程契约与生命周期'
---

# BullMQ 约束

> 只记录 BullMQ 的机制约束，不绑定业务与目录形状。新增约束追加到规则表，不改写已有条目。
> 指令无法按 import 匹配，故 applyTo 覆盖全部 JS/TS 文件；在涉及队列、作业或调度器时生效。

## 1. 四个标识，四个命名空间

| 标识 | 作用域 | 进 Redis 键 | 改名后果 |
| --- | --- | --- | --- |
| queue name | 同一 Redis + prefix 内唯一 | `<prefix>:<queue>:*` | 等于新建队列 |
| job name | 队列内标签 | 否（作业 hash 字段） | 打断按 name 的查询与看板 |
| jobId | 队列内唯一 | `<prefix>:<queue>:<jobId>` | 只影响新作业 |
| Job Scheduler id | 队列内调度器主键 | 调度器键的一部分 | 旧 id 继续投递 |

不要用同一个变量表示其中两种标识。

## 2. 规则

| # | 规则 | 机制依据 |
| --- | --- | --- |
| R1 | 自定义 jobId 只用 `-` 分隔 | bullmq 仅放行「恰好三段」的冒号 id，其余抛 `Custom Id cannot contain :` |
| R2 | jobId = `<job-name>-<entity-id>-<run-id>`，必须含轮次段 | 队列内唯一，重复添加静默丢弃；缺轮次则下一轮无法重跑 |
| R3 | id 源值经有损变换（替换字符、截断）时附原值短哈希 | 不同实体坍缩成同一 id 会静默丢作业 |
| R4 | 不用随机数或时间戳兜底 jobId 重复 | 放弃幂等，重试会重复写入 |
| R5 | 需要不同并发、限流或重试的作业拆成独立队列 | worker 消费整个队列，`@Processor` 绑定队列名，job name 不参与路由 |
| R6 | job name 由共享常量导出 | 名字是跨进程契约，生产端与消费端不得各写字面量 |
| R7 | job name 用工作单元命名（`fetch-page`、`positions`），不用流水线词汇（`crawl`、`sync`） | 后者对排查没有信息量 |
| R8 | 改 scheduler id 前先 `removeJobScheduler(旧 id)`，再 upsert 新 id | 换 id 不会删除旧调度器，双调度器会重复投递 |
| R9 | scheduler id 跨部署不变，且与 job name 分开取值 | 两者生命周期不同 |
| R10 | 改 queue name 按「停 worker → 部署新名 → 清理旧键」 | 键空间不迁移，旧队列作业滞留且无人消费 |
| R11 | queue name 不含 `:`、版本号、环境名 | `:` 与键分隔符同形；环境由 prefix 或独立实例区分 |
| R12 | 共享 Redis 的应用统一 prefix，且只在一处配置 | prefix 是同一 Redis 上唯一的隔离手段 |
| R13 | 队列级 `defaultJobOptions` 必须重述 attempts / backoff | 浅合并的封装层（如 `@nestjs/bullmq`）会截断根级默认值 |
| R14 | 死信队列 `attempts: 1` | 已耗尽重试的作业不应再重试 |

```ts
// BAD — legal only while the id happens to have exactly three segments
await queue.add('detail', data, { jobId: `detail:${entityId}:${runId}` });

// GOOD
await queue.add('detail', data, { jobId: `detail-${entityId}-${runId}` });

// GOOD — lossy rewrites carry a hash so distinct entities never collide
const slug = rawId.replace(/[^a-zA-Z0-9_-]/g, '-');
const suffix = slug === rawId ? '' : `-${hash(rawId).slice(0, 8)}`;
await queue.add('orders', data, { jobId: `orders-${slug}${suffix}-${runId}` });
```

## 3. 命名模板

| 项 | 形态 | 示例 |
| --- | --- | --- |
| queue name | `<domain>-<stage>[-<entity>]` | `settlement-fetch`, `settlement-fetch-orders` |
| job name | 工作单元，kebab-case 或复数实体名 | `fetch-page`, `positions` |
| jobId | `<job-name>-<entity-id>-<run-id>`，只用 `-` | `fetch-page-42-run7` |
| scheduler id | `<subject>-<cadence>`（与 job name 分开取值） | `settlement-fetch-daily` |
| 常量 | `<SUBJECT>_QUEUE` / `<SUBJECT>_JOB_NAME` | `SETTLEMENT_FETCH_QUEUE` |

命名只表达业务语义：不嵌版本号、来源实现、环境或实例名。

## 4. 提交前检查

- [ ] jobId 只用 `-`、非纯数字、含轮次段
- [ ] 队列改名或 scheduler 改 id 时，旧键清理与 `removeJobScheduler` 已排入部署步骤
- [ ] 队列名、job name 在生产端与消费端引用同一份常量
- [ ] 队列级 `defaultJobOptions` 已重述 attempts / backoff

## 参考

- [BullMQ — Job IDs](https://docs.bullmq.io/guide/jobs/job-ids)（唯一性、不能含 `:`、不能为纯数字）
- [BullMQ — Job Schedulers](https://docs.bullmq.io/guide/job-schedulers)（scheduler id 与 job name 分离、upsert 语义）
- `bullmq` 源码 `src/classes/job.ts`（冒号 id 的三段豁免校验）
