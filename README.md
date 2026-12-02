<div align="center">
  <img src="docs/images/app-icon.png" width="104" alt="一屋账事应用图标">

  <h1>一屋账事</h1>
  <p><strong>在一间小屋里，看见每笔开销的去向。</strong></p>
  <p>HarmonyOS 原生应用 · v2.2.1 · 模拟器离线测试版</p>
</div>

「一屋账事」把账单分类放进一间 2.5D 小屋。点餐桌能核对餐饮明细，点书架能查看学习开销。从家具直接记一笔，房间金额、账单、图表和预算随同一份账本更新。应用无需账号和后端服务，账单保存在设备内。

## 界面预览

| 消费房间 | 房间时光机 | 消费决策实验室 | 资金流向 |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/29-contrast-home.jpeg" width="185" alt="模拟器截图，房间首页"> | <img src="docs/screenshots/31-contrast-history.jpeg" width="185" alt="模拟器截图，消费房间时光机"> | <img src="docs/screenshots/33-contrast-decision.jpeg" width="185" alt="模拟器截图，消费决策实验室"> | <img src="docs/screenshots/32-contrast-fund-flow.jpeg" width="185" alt="模拟器截图，资金流向"> |

画面来自 Pura 90 Pro 模拟器，金额为测试数据。[离线项目展示页](docs/index.html) 可在下载仓库后用浏览器直接打开。

## 可以做什么

- **记账与预算**　新增、查询、编辑和删除收支。按月设定预算，在小屋内分配或调剂分类额度。
- **房间时光机**　拖动时间轴回看开销变化，比较不同周期，再从家具追溯到账单。
- **消费决策实验室与愿望清单**　输入一笔计划支出，查看对预算和目标进度的影响，再记录自己的储蓄目标。试算数据与实际账本分开保存。
- **消费诊断与资金流向**　查看由本地规则生成的消费提示、关联账单以及按分类展开的收支去向。

## 在模拟器上运行

1. 将仓库克隆或解压到英文路径，用 DevEco Studio 打开包含 `build-profile.json5` 的目录并同步依赖。工程使用 HarmonyOS API 26、ArkTS、ArkUI 与 ArkData。
2. 选择支持该 SDK 的手机模拟器。需要签名时，在本机配置调试签名，然后运行 `entry` 模块。
3. 从首页打开「示例体验」，用测试数据浏览主要流程。退出后可进入自己的空账本。

本机已配置 DevEco CLI 时，可以从工程目录运行以下命令。构建工具和依赖下载可能需要联网，应用运行不需要服务器。

```powershell
devecocli build
node --test tests/*.test.mjs
```

Node.js 24 用于本地业务和 UI 参数回归。原生运行包为 HAP。仓库使用可复现的无签名工程配置，签名材料应在各自的开发机上配置。

[v2.2.1 测试构建](https://github.com/weikangzeng07-ops/WhereDidMoneyGo/releases/tag/v2.2.1-simulator) 提供无签名 HAP。若模拟器要求签名，请按上面的 DevEco Studio 流程配置本机调试签名后重新构建。

## 工程与验证

| 位置 | 内容 |
| --- | --- |
| `entry/src/main/ets/pages` | 账本状态协调、页面入口 |
| `entry/src/main/ets/components` | 房间热点、分类详情、账单与可视化组件 |
| `entry/src/main/ets/data` | 本地持久化、消费诊断、预算和试算 |
| `tests` | 账本迁移、统计口径、房间几何和对比度回归 |

DevEco CLI 已成功生成无签名 HAP，23 项自动化测试均已通过。上面的模拟器截图来自 v2.2.1 实测。 [技术架构与创新点](docs/技术架构与创新点.md) · [数据库迁移](docs/database-migration.md) · [本地诊断规则](docs/diagnosis-rules.md)
