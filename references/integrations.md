# 第三方模组集成 API（addon）

OC 本体之外，很多模组会给 OC 注册**额外组件**（AE2、GregTech、IC2、EnderIO、CoFH、Railcraft……）。
这些 API **不属于 OC 本体**，只有目标整合包安装了对应模组、且该模组注册了 OC 驱动时才存在。

本文件依据 [GTNotLeisure/OpenComputers-API-Docs](https://github.com/GTNotLeisure/OpenComputers-API-Docs) 的 `opencomputers-api-zh/integrations/`（35 个模组页）整理，只给"有哪些组件、常用方法、怎么安全用"；精确签名以按需克隆的本地缓存 `api-docs/` 和游戏内 `component.doc` 为准。

- 该仓库持续更新；首次遇到 API 问题时克隆，之后从缓存查询：
  ```powershell
  powershell -File scripts/sync_api_docs.ps1           # 首次/缺失时
  powershell -File scripts/sync_api_docs.ps1 -Update   # 怀疑过期/查不到时
  powershell -File scripts/search_api_docs.ps1 -Query me_interface
  ```
- 缓存：`api-docs/`，总索引 `api-docs/INDEX.md`；详细页 `api-docs/opencomputers-api-zh/`。
- 上游文档采用 **CC BY-NC-SA 4.0**（署名—非商业—相同方式共享）：本技能只按需克隆、不打包/不分发；转载或再分发其内容需遵守上游许可。
- 查不到或与游戏内不一致时，以游戏内 `component.methods()` / `component.doc()` 为准。

## 0. 三条铁律

1. **先探测再调用**：`component.isAvailable(type)` 只说明"有该类型首选组件"，addon 场景更稳的是遍历 `component.list(type, true)`，拿到具体地址。
2. **不要用"首选代理"猜同名组件**：`me_controller` 同时出现在 appeng / ec / thaumicenergistics，`lamp` 在 redlogic / thermalexpansion，`energy_*` 在 cofh / ic2。必须 `component.proxy(address)` 精确绑定。
3. **文档有"审计结论"，不是承诺**：例如 `storagedrawers` 页明确标注"当前源码没有专用 `drawer` 驱动，请运行时确认"；`appendix/coverage-notes.md`、`undocumented.md` 记录未覆盖/未文档化接口。签名以游戏内 `component.methods()` / `component.doc()` 为准。

## 1. 运行时发现与安全调用

```lua
local component = require("component")

-- 列出某类型的全部实例（address -> type）
local function all(type)
  local list, result = component.list(type, true), {}
  for address in pairs(list) do result[#result + 1] = address end
  return result
end

-- 精确绑定 + 方法探测
local function bind(address)
  local proxy = component.proxy(address)
  if not proxy then return nil end
  local methods = component.methods(address) or {}
  return proxy, methods
end

-- 调用前确认方法存在；addon 方法可能抛错
local function call(proxy, method, ...)
  if type(proxy) ~= "table" or type(proxy[method]) ~= "table" then
    return nil, "missing method: " .. tostring(method)
  end
  return pcall(proxy[method], ...)   -- pcall 返回 (ok, ...)
end
```

进游戏先跑一次"发现脚本"，比查文档更可靠：

```lua
for address, kind in pairs(component.list()) do
  if kind:match("me_") or kind:match("gt_") or kind:match("energy") then
    print(address:sub(1, 8), kind)
    for name in pairs(component.methods(address) or {}) do print("  ", name, component.doc(address, name)) end
  end
end
```

## 2. 组件总表（按用途分组）

### 2.1 AE2 / 存储 / 物流

| 模组 | 组件 | 说明 |
|---|---|---|
| AE2 (`appeng`) | `me_controller`、`me_interface`、`me_exportbus`、`me_importbus`、`me_storagebus`、`me_cellworkbench`、`me_interface_terminal`、`upgrade_me` | ME 网络查询/合成/总线配置/样板转移 |
| AE2FC (`ae2fc`) | `fluid_exportbus`、`fluid_importbus`、`fluid_storagebus`、`fluid_interface` | 流体总线/接口 |
| EC | `me_controller`、`me_interface` | AE2 扩展的 ME 控制/接口 |
| Thaumic Energistics | `essentia_exportbus`、`essentia_importbus`、`essentia_storagebus`、`me_controller`、`me_interface` | 源质总线/接口 |
| LogisticsPipes | `logisticspipe`、`logisticssolidblock` | 物流管道读取/控制 |
| Storage Drawers | `drawer` | 抽屉数量/容量（**审计注：专用驱动可能不存在，需运行时确认**） |
| DSU | `deep_storage_unit` | 深度存储单元 |
| BetterStorage | `crate` | 板条箱 |
| EnderStorage | `getFrequency` / `setFrequency` / `getOwner` | 末影箱子/储罐/背包频率 |
| Factorization | `charge_conductor` | 电荷导体 |
| Tinkers Mechworks | `drawbridge` | 吊桥 |

### 2.2 能源 / 机器 / 轨道

| 模组 | 组件 | 说明 |
|---|---|---|
| GregTech / TecTech | `gt_machine`、`me_inputbus`、`me_inputhatch`、`gt_batterybuffer`、`digital_chest`、`tt_machine`、`bec_diode`、`bec_io_node`、`bec_storage` | EU/蒸汽、进度、电路、ME 输入总线、TecTech 参数 |
| IC2 | `mass_fab`、`crop`、`reactor`、`reactor_chamber`、`reactor_redstone_port`、`energy_conductor`、`energy_sink`、`energy_source`、`energy_storage`、`ic2_teleporter` | 质量fab、作物、反应堆、能量网络、传送机 |
| EnderIO | `enderio_machine`、`capacitor_bank`、`power_monitor`、`power_storage`、`io_config_tile`、`redstone_tile`、`experience_tile`、`telepad`、`dimensional_transceiver`、`vacuum_chest`、`weather_obelisk` | 机器状态、电容库、能量监控、传送 |
| CoFH / TE | `ender_energy`、`ender_fluid`、`ender_item`、`energy_handler`、`energy_info`、`redstone_control`、`secure_tile` | 能量/流体/物品互通、红石控制、权限 |
| Railcraft | `anchor`、`boiler_firebox`、`electric_tile`、`steam_turbine`、`routing_*`、`locomotive_*`、`*_track`、`digital_*_box`、`ticket_machine` | 锚、锅炉、轨道/路由、机车、数字控制盒 |
| BuildCraft | `bc_pipe`、`heatable_tile`、`docking`、`bc_controllable` | 管道、热机、对接 |
| Mekanism | `mekanism_machine` | 机器状态 |
| Thermal Expansion | `lamp` | 灯 |
| RedLogic | `lamp` | 灯 |
| FSP | `steam_transporter` | 蒸汽运输 |

### 2.3 魔法 / 冒险 / 其他

| 模组 | 组件 | 说明 |
|---|---|---|
| Thaumcraft | `arcane_crafting`、`infusion_matrix`、`aspect_container` | 奥术合成、注魔、要素容器 |
| Blood Magic | `blood_altar`、`master_ritual_stone` | 血祭坛、仪式石 |
| Draconic Evolution | `particle_generator`、`draconic_rf_storage`、`flux_gate`、`fluid_gate`、`draconic_reactor` | 能量存储/门/反应堆 |
| Forestry | `forestry_analyzer`、`bee_housing`、`beekeeper` | 分析仪、蜂箱、养蜂 |
| Galacticraft | `world_sensor` | 世界环境 |
| SGCraft / StargateTech2 | `stargate` / `abstract_bus` | 星门/抽象总线 |
| OpenModularTurrets | `tierOneTurretBase` … `tierFiveTurretBase` | 炮塔基座（同接口） |
| OCGlasses | `glasses` | AR 眼镜 widget/聊天 |
| TIS-3D | `serial_port` | 串口 |
| Flamingo | `flamingo` | — |
| Avaritia Addons | `extreme_autocrafter` | 极端自动合成 |
| Armourers Workshop | `mannequin` | 人偶 |
| Vanilla | `inventory`、`fluid_handler`、`fluid_tank`、`furnace`、`brewing_stand`、`beacon`、`command_block`、`comparator`、`note_block`、`jukebox`、`mob_spawner` | 原版方块适配 |

### 2.4 非 OC 系统 / 生态（也在同一套文档里，但不是"组件集成"）

| 文档页 | 内容 |
|---|---|
| `systems/openos`、`opencomputers` | OpenOS / OC 本体 |
| `systems/plan9k` | Plan9k 系统：49 个库页、56 个命令页 |
| `systems/opensecurity`、`secureos` | OpenSecurity / SecureOS：22 个库页、58 个命令页、`os_*` 组件 |
| `systems/computronics`、`computronics-tape` | Computronics：17 个组件 + 磁带 |
| `systems/openprinter`、`openloader`、`datablock`、`cardwriter`、`network` | OpenPrinter、OpenLoader、DataBlock、CardWriter、Network 组件 |

这些属于"另一套系统/生态"，只有在服务器装了对应模组时才有意义。

## 3. 重点 API 速查

### 3.1 AE2（`me_interface` / `me_controller`）

```lua
local me = component.proxy(addr)          -- 先确认 type == "me_interface"
local items  = me.getItemsInNetwork({name = "minecraft:iron_ingot"})
local fluids = me.getFluidInNetwork("water")
local crafts = me.getCraftables({name = "minecraft:diamond"})
local cpus   = me.getCpus()               -- AECpuMetadata 列表

local total = 0
for _, stack in ipairs(me.getItemsInNetwork({name = "minecraft:iron_ingot"})) do
  total = total + (stack.size or 0)       -- 单次全网络扫描，别每 tick 调
end

local job = crafts[1].request(64)         -- 返回 AECraftingJob
while not job.isDone() do os.sleep(1) end
```

- 常用：`getItemsInNetwork(filter)`、`getFluidInNetwork(name)`、`getCraftables(filter)`、`getCpus()`、`getStoredPower()`、`getMaxStoredPower()`、`getAvgPowerUsage()`、`getAvgPowerInjection()`。
- 总线：`getConfiguration()` / `setConfiguration()` / `getExportConfiguration()` / `getImportOreFilter()` 等。
- 事件订阅：要先 `setItemEventSubscription(...)` / `setFluidEventSubscription(...)`，才会收到 AE 物品/流体变化事件。
- 数据结构：AE 物品表在标准 ItemStack 上多 `isCraftable`；槽位是 **1 基**（文档审计修正过）。
- 性能：全网络查询很重，按需缓存、限制频率（≥1～2 秒），列表分页。

### 3.2 GregTech / TecTech

```lua
local gt = component.proxy(addr)          -- type == "gt_machine"
local eu, maxEu = gt.getEUStored(), gt.getEUMaxStored()
local steam, maxSteam = gt.getSteamStored(), gt.getSteamMaxStored()
```

- `gt_machine` 是**多个 GT 驱动共用的组件名**，具体暴露哪些方法取决于方块匹配的驱动；用 `component.methods(addr)` 确认。
- 其他：`gt_batterybuffer.getBatteryCharge()/getMaxBatteryCharge()`；`digital_chest.getContents()`；`tt_machine.getParameters()/setParameters()`；`bec_*` 是 TecTech 组件（二极管/IO 节点/存储）。
- ME 输入总线/仓：`getSlotSize`、`get/setConfiguration`、`get/setAutoStock`、`getMinAutoPullStackSize`、`getRefreshTime`。

### 3.3 IC2

```lua
local reactor = component.proxy(addr)     -- type == "reactor"
local heat, maxHeat = reactor.getHeat(), reactor.getMaxHeat()
if reactor.getHeat() > reactor.getMaxHeat() * 0.8 then
  -- 降温/停机逻辑
end
```

- 反应堆系列：`getHeat`、`getMaxHeat`、`getReactorEUOutput`、`producesEnergy`、`getSlotInfo(x, y)`（槽位 1 基）。
- 能量：`energy_storage.getStored/getCapacity`、`energy_source.getOfferedEnergy`、`energy_conductor.getConductionLoss`。
- 其他：`mass_fab.getProgress`、`crop.getGrowth/getGain/getResistance`、`ic2_teleporter.setCoords`。

### 3.4 EnderIO / CoFH

```lua
local machine = component.proxy(addr)     -- enderio_machine
local active  = machine.isActive()
local power   = machine.getPowerPerTick()

local monitor = component.proxy(addr2)    -- power_monitor
local inConc  = monitor.getPowerInConduits()
```

- EnderIO：`enderio_machine.isActive/getProgress/getPowerPerTick`；`capacitor_bank` 输入/输出/平均；`power_monitor` 各段能量；`io_config_tile.get/setIOMode`。
- CoFH：`energy_handler.getEnergyStored/getMaxEnergyStored/isEnergyProvider/isEnergyReceiver`；`energy_info.getEnergy/getEnergyPerTick`；`ender_energy/fluid/item` 的频率与频道。

### 3.5 Railcraft / Forestry / Thaumcraft / Blood Magic / Draconic

- Railcraft：`anchor.getFuel/getOwner/isDisabled`；`boiler_firebox.getTemperature/getMaxHeat`；`routing_switch/track` 路由表；`electric_tile.getCharge`。
- Forestry：`forestry_analyzer.isWorking/getProgress`；`bee_housing.getQueen/getDrone/canBreed`；`beekeeper.swapQueen/analyze`。
- Thaumcraft：`arcane_crafting.craft/craftNormal/craftArcane`；`infusion_matrix.isActive/getInstability`；`aspect_container.getAspects/getAspectCount`。
- Blood Magic：`blood_altar.getCapacity/getCurrentBlood/getTier`；`master_ritual_stone.getOwner/getCurrentRitual`。
- Draconic：`draconic_rf_storage.getEnergyStored/getMaxEnergyStored`；`flux_gate/fluid_gate` 流量与信号；`draconic_reactor.getReactorInfo/chargeReactor/activateReactor/stopReactor`。

### 3.6 OCGlasses / OpenModularTurrets / Vanilla

- `glasses`：`getBindPlayers`、`addRect/addTextLabel/addCube3D/...`（返回 widget，可 `.setPosition/.setText/.setColor` 等）、`removeObject/removeAll`、`sendChatAs/sendMessageTo`。
- 炮塔：`getOwner`、`isAttacksMobs/setAttacksMobs`、`getTrustedPlayers/addTrustedPlayer/removeTrustedPlayer`、`getCurrentEnergyStorage/getMaxEnergyStorage`。
- 原版：`inventory`（容器）、`fluid_handler`（流体容器）、`furnace`、`beacon`、`command_block`、`comparator`、`mob_spawner` 等。

## 4. 数据结构与常见坑

- **物品表**：`name/label/damage/size/maxSize/maxDamage/hasTag/tag`；AE 额外 `isCraftable`。
- **流体表**：`name/label/amount/hasTag/tag`；AE 额外 `size/isCraftable`。
- **槽位编号**：多数 addon 用 1 基；文档审计记录过 AE 槽位/事件负载的一基修正，写代码前用文档页确认。
- **事件**：AE 物品/流体事件要先订阅；普通 OC 事件仍是 `event.pull("modem_message")` 那套。
- **能量单位不同**：EU（GT/IC2）、RF（CoFH/EnderIO/Draconic）、OC 内部能量，不能直接比较或相加。
- **方法可能抛错**：addon 回调常因目标失效抛异常，务必 `pcall`，并把 `nil, reason` 映射成可读状态。
- **性能**：AE 全网络扫描、GT 大型机器参数、NBT 表都可能很重；缓存结果、限制频率、分页显示，别每 tick 全量拉。

## 5. 怎么查准确签名

1. 文档目录：`OpenComputers-API-Docs-master/opencomputers-api-zh/integrations/<mod>.md`，每页有"组件名 / 依赖 / 回调"。
2. 附录：`appendix/component-list.md`（全组件名）、`coverage-notes.md`、`undocumented.md`。
3. 游戏内（最可靠）：
   ```lua
   local component = require("component")
   local addr = component.list("me_interface", true)()
   for name in pairs(component.methods(addr) or {}) do
     print(name, component.doc(addr, name))
   end
   ```
4. GTNH 整合包：用 GTNH 自带 OC 分支时，addon 版本可能与文档快照不同；**以目标存档内 `component.methods/doc` 为最终依据**。

## 6. GTNH 常见组合（按需启用）

GTNH 整合包常见可用的 OC 集成包括 AE2/AE2FC、GregTech/TecTech、IC2、EnderIO、Railcraft、Forestry、Thaumcraft/Thaumic Energistics、Blood Magic、Draconic Evolution、Storage Drawers、LogisticsPipes、OpenModularTurrets、OCGlasses、Computronics、OpenSecurity 等（**以实际安装模组为准**）。

建议策略：

- 技能模板/通用程序**只依赖 OC 本体**；
- 需要 addon 时，用本文件的"探测 + 绑定 + pcall"封装，先确认组件与方法，再写业务；
- 同一功能优先用 OC 本体组件（如通用 `inventory`/`transposer`）实现，addon 只做本体做不到的部分。

## 7. 反模式

| 反模式 | 后果 | 替代 |
|---|---|---|
| 硬编码 `component.me_interface` 并假设存在 | 没装 AE 时启动即崩 | `isAvailable`/`list` + 降级 |
| 用 `component.me_controller` 操作多个 ME 网络 | 拿到错误网络 | 按地址 `proxy`，逐个绑定 |
| 每 tick 调 `getItemsInNetwork()` | 服务器卡顿、预算超支 | 缓存 + ≥1 秒节流 |
| 把 AE/GT 的 addon 当 OC 本体写进"必备 API" | 换整合包失败 | 本文件单独标注 `integration-required` |
| 直接比较 EU/RF/OC 能量数值 | 逻辑错误 | 分别读取、分别判断 |
