# 自动化与通信：事实、边界与反模式

游戏内 OC 的最短闭环是"周期探测一个条件，满足时执行一个动作"（红石、机器人、物品/流体、GT 机器、AE 查询）。
复杂调度、持久化、多端协调、鉴权、可视化放**外部**（桌面程序或外部服务）；游戏内只保留能跑通的那一段。

本文件只记事实与边界，不规定代码结构。

## 1. 自动化的事实与边界

- **组件代理要在启动时取一次**：`component.list()` 每次调用都会新建并填充一张表；放进循环 = 每 tick 建表，预算和内存双耗。
- **每轮循环都要有阻塞让出点**：`event.pull(interval)`、`os.sleep`、`computer.pullSignal`。单次不让出超过 5 秒会被杀；机器人多步移动时每一步都要让出。
- **写操作有频率上限**：红石 `setOutput` / `setBundledOutput` 每秒能产生的变化有限（约每 tick 一次）；机器配置同理。目标值没变就不写，高频翻转只会耗电。
- **外部操作会失败**：机器人 `forward/turn*/place/suck/drop`、`transposer.transfer*`、AE 合成请求都返回 `(bool, reason?)`。不检查返回值就无从知道撞墙、物品丢失或请求被拒。
- **失败重试必须有界**：退避 1/2/4/8 … 上限 30 秒；无限重试会让进程卡死并持续耗能。
- **长任务要留电量余量**：机器人移动、物品/流体转运、网络收发都耗能，电量不足时操作返回 `nil, "not enough energy"`。
- **有事件时优先事件**：`redstone_changed`、`component_added` / `component_removed`、`modem_message`、`touch`、`timer` 都能直接等；只有没有事件可用时才轮询。
- **额外结构只在需求需要时才有必要**：
  - 状态机：需要断点恢复或有多阶段流程；
  - 持久化：需要重启后继续；
  - 日志轮转：会长期运行并持续写日志；
  - 看门狗 / deadline：会长时间等待外部事件。

## 2. 常见场景（方法名以运行时 `component.methods()` 为准）

| 场景 | 探测 | 动作 | 注意 |
|---|---|---|---|
| 红石开关 | `redstone.getInput(side)` | `redstone.setOutput(side, v)` | 只在目标值变化时写 |
| 机器人搬运 | `robot.detect/count` | `robot.forward/suck/drop` | 每步让出并检查返回值 |
| 物品 / 流体 | `transposer.getStackInSlot/getFluidInTank` | `transferItem/transferFluid` | 先查容量再批量传 |
| GT 机器 | `gt_machine.getEUStored/getProgress` | 控制 / 停机 | 同名组件按地址 `proxy` |
| AE 查询 / 合成 | `me_interface.getItemsInNetwork/getCraftables` | `job.request(n)` | 全网络扫描重，节流 ≥1s |
| 周期性任务 | — | `event.timer` | 心跳类间隔 ≥5s |

## 3. 反模式（后果对照）

| 反模式 | 后果 | 替代 |
|---|---|---|
| 循环里 `component.list()` | 每 tick 建表 + 遍历 | 启动时缓存 |
| 每 tick 拉 AE/GT 全量参数 | 卡服、预算超支 | 缓存 + 节流 |
| 机器人移动不查返回值 | 撞墙 / 卡死 / 物品丢失 | 每步检查 `ok` |
| 红石每 tick 翻转 | 耗电、无意义 | 只写变化 |
| 无限重试无退避 | 死循环 | 有界退避 + 停止/告警 |
| 主循环里同步做重活 | 超过 5 秒被杀 | 每步让出，重活转外部 |

## 4. 通信的边界

- **固定端点**：端口固定、地址可配置；广播只用于"找一下对端"。对端地址会变（重装、换网卡），所以要缓存 + 超时重连，不能写死。
- **低频心跳**：`event.timer(≥5s)` 一次即可；每秒广播属于反模式。
- **超时即断线**：每次等待都带 timeout，超时按断线处理并退避重连（1/2/4… 上限 30 秒）。
- **外部输入不可信**：网络和文件读入的值可能不是预期类型/长度；直接运算会崩，需要 `tonumber`/类型/长度校验。
- **单包有上限**：`modem.maxPacketSize()` 是硬上限，长数据要分片。
- **表要有界**：客户端表、待确认表、历史缓存都必须有上限，否则内存持续增长。
- **重活不在主循环**：复杂协议、持久化、多端协调、鉴权、可视化放外部。

## 5. 验证事实

- 本技能只做语法检查（`scripts/check_lua.ps1`），**不做 mock/烟测**：组件、事件和预算在模拟环境里不准，运行行为只能在游戏内实测。
- 实测时观察这些信号：`not enough energy`、`too many open files`、`not enough memory`、单次 5 秒超时、屏幕卡顿或撕裂。
