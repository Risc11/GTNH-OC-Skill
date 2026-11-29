# 自动化：约束与骨架

游戏内 OC 的主要用途是**简单自动化**：周期探测一个条件，满足时执行一个动作（红石、机器人、物品/流体、GT 机器、AE 查询）。复杂调度/编排尽量放到外部系统，游戏内只做"最短的闭环"。

模板见 `templates/automation.lua`；第三方组件签名见 `references/integrations.md` 与 `api-docs/`。

## 1. 骨架：轮询 + 状态机

```lua
-- 启动缓存组件 → 主循环 event.pull(interval) 让出 → tick() 里读条件/执行动作
```

要点（每一条都是红线）：

- **启动时缓存组件**：`component.list()` / `component.proxy()` 只在启动做一次；循环里不要再查。
- **每个循环/每步都有让出点**：`event.pull(interval)` 或 `os.sleep`；机器人多步移动每步都要让出，单次不超 5 秒。
- **只写变化**：红石 `setOutput` / `setBundledOutput`、机器配置，只在目标值变化时才写，不要高频翻转。
- **检查返回值**：机器人 `forward/turn*/place/suck/drop`、`transposer.transfer*`、AE 合成请求都返回 `(bool, reason?)`，不要假设成功。
- **有界重试 + 退避**：失败退避 1/2/4/8… 上限 30 秒，连续失败超过 N 次就停/告警，不要无限重试。
- **电量余量**：机器人移动/物品/流体/网络都耗能，长任务先查 `computer.energy()`，低电量暂停。
- **状态机优于线性脚本**：`idle → working → error → recover`；断点可恢复，而不是从第 1 步重来。
- **看门狗/超时**：每个任务设 deadline，超时放弃并告警，防止卡死在等待某事件。

## 2. 常见场景速查

| 场景 | 探测 | 动作 | 注意 |
|---|---|---|---|
| 红石开关 | `redstone.getInput(side)` | `redstone.setOutput(side, v)` | 只变才写 |
| 机器人搬运 | `robot.detect/count` | `robot.forward/suck/drop` | 每步让出 + 查返回 |
| 物品/流体 | `transposer.getStackInSlot/getFluidInTank` | `transferItem/transferFluid` | 先查容量再批量传 |
| GT 机器 | `gt_machine.getEUStored/getProgress` | 控制/停机 | 同名组件按地址 proxy |
| AE 查询/合成 | `me_interface.getItemsInNetwork/getCraftables` | `job.request(n)` | 全网络扫描重，节流 ≥1s |

## 3. 反模式

| 反模式 | 后果 | 替代 |
|---|---|---|
| 循环里 `component.list()` | 每 tick 建表 + 遍历 | 启动缓存 |
| 每 tick 拉 AE/GT 全量参数 | 卡服、预算超支 | 缓存 + 节流 |
| 机器人移动不查返回值 | 撞墙/卡死/物品丢失 | 每步判 `ok` |
| 红石每 tick 翻转 | 耗电、无意义 | 只写变化 |
| 无限重试无退避 | 死循环 | 有界退避 + 告警 |
| 线性脚本无状态机 | 断电从头来 | 状态机 + 持久化 |
