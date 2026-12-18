# 第 7 章练习题参考答案：阅读 MakerDAO

## 概念题

1. **因为 Maker 是货币系统，核心是资产、债务与盈余的关系，而不是一条函数调用链。** `Vat` 是唯一账本，记录每个 `ilk` 的 `Art` / `rate`、每个 `urn` 的 `ink` / `art`、内部 `dai` 与 `sin` / `vice`；先画“抵押 → 债务 → 发行 → 费用 → 清算 → 盈余/坏账”的关系，外围模块才有位置。
2. **因为稳定币的信用来自超额抵押、稳定费、清算罚金和坏账吸收，风险控制就是发行约束本身。** 没有 `spot` / `mat` 的安全边际、`Dog` / `Clipper` 的拍卖、`chop` 罚金与 `Vow` 的盈余赤字机制，Dai / USDS 就无法在波动中维持锚定，它不是附属功能。
3. **功能型协议关注单一动作的入口与状态变化，系统级协议关注制度与稳态。** 后者要同时看核心账本、参数旋钮（`line`、`dust`、`mat`、`duty`、`chop`）、时间累计（`rate`）、治理权限、延迟执行与紧急关停（`End`），以及模块之间的信任边界。
4. **因为术语脱离结构就只是名词，挂回结构图才能变成可检索的理解。** 例如 `art` 属于仓位层、`rate` / `duty` 属于时间费用层、`spot` / `mat` 属于价格清算层；知道它属于哪一层、由谁读写，才不会把 `art` 当实际债务或把用户钱包当 `urn`。

## 分析题

1. **他缺少一套“账本优先”的阅读骨架，直接按文件名线性阅读。**
   - 没有先读 `Vat` 的核心账本，不知道 `ink`、`art`、`rate`、`spot`、`line`、`dust`、`dai`、`sin` 的关系；
   - 没有区分 WAD（1e18）、RAY（1e27）、RAD（1e45）三种精度，换算容易差出十几个数量级；
   - 没有画外围模块职责图（`Jug`、`Spotter`、`Dog` / `Clipper`、`Vow`、Join、管理器），模块一多就丢方向；
   - 没有把治理与权限表（`wards`、`DSPause`、`End`）和版本变化（Maker → Sky，Dai → USDS）纳入地图。
2. **会把“稳定币由抵押自动支撑”当成全部，低估极端行情与制度风险。**
   - 忽略稳定费通过 `Jug.drip` 与 `rate` 累积，债务会随时间增长，借款人不操作也会欠得更多；
   - 忽略清算拍卖、罚金 `chop` 与 keeper 激励，以为价格下跌系统会自动无损处理；
   - 忽略 `Vow` 的盈余与坏账路径（`sin` / `vice`、`flap` / `flop`），不知道资不抵债时由谁吸收；
   - 忽略债务上限、清算上限、治理调参和紧急关停，无法判断系统在压力下能否保持稳态。
3. **因为很多参数直接写在稳态公式里，改参数就等于改系统状态。**
   - 例如 `mat` 从 150% 提高到 170%，同一价格下 `spot = price / mat` 下降，原本安全的仓位可能立刻变成可清算；
   - 提高 `duty` 会加速 `rate` 增长，所有存量债务实际金额上升；调整 `line` 限制或放开扩张；
   - `chop`、`hole` 改变清算成本与单次清算规模，影响拍卖和坏账；
   - 这些动作由治理通过带权限的 `file` 和 spell 执行，所以参数、治理与延迟本身就是风险面。

## 代码题

1. MakerDAO 阅读骨架图：

   ```mermaid
   graph TD
     G["GemJoin：抵押品进入"] --> V["Vat 核心账本：ilks[ilk]、urns[ilk][urn]（ink、art）、dai、debt、sin / vice、wards"]
     V --> DJ["DaiJoin：内部 Dai ↔ ERC20 Dai / USDS"]
     P["Pip / Spotter：price → spot = price / mat"] --> V
     J["Jug.drip：duty → rate ↑；Vat.fold → Vow 盈余"] --> V
     V --> D["Dog.bark → Clipper 荷兰式拍卖：chop 罚金、keeper take"]
     D --> W["Vow：盈余 heal / flap，坏账 sin → flop 拍卖 MKR / SKY"]
     GOV["治理：wards、file、DSPause、End"] --> V
     GOV --> J
     GOV --> D
   ```
2. 系统级协议阅读清单（货币 / 稳定系统）：

   ```markdown
   1. 核心账本与单位：唯一账本合约是什么？各变量是 WAD、RAY 还是 RAD？
   2. 资产与债务流：抵押如何进入、稳定币如何发行与赎回？用户管理器与账本层的 urn 关系？
   3. 价格与风险参数：预言机来源？mat / spot / line / dust / chop 各约束什么？
   4. 时间与费用：稳定费如何累计（rate / duty / rho）？费用流向谁？
   5. 清算与坏账：谁触发、如何拍卖、罚金与清算上限？资不抵债由谁吸收？
   6. 治理与紧急控制：谁能改参数或升级？有无延迟？紧急关停后用户如何退出？
   7. 版本与命名：Maker / Sky、Dai / USDS 等品牌变化是否影响账本结构？
   ```
3. 用本章方法重写一个未读懂的协议第一轮阅读方案（以 Aave 为例）：

   ```text
   第一步（不读实现）：画三张图——资产/债务关系图（Reserve、aToken、debtToken）、
     风险控制旋钮图（LTV、清算阈值、bonus、caps、reserve factor）、模块职责图。
   第二步：找唯一账本与核心对象（Reserve 配置、索引、用户缩放余额），确认单位（RAY、8 位价格）。
   第三步：用视图函数（getReserveData、getUserAccountData）验证自己的图。
   第四步：只追一条主流程 supply → borrow → HF 变化 → liquidationCall。
   第五步：列出当前最不懂的三个点，标注属于账本、参数、清算还是治理层。
   ```

## 实践验收清单

- [ ] 阅读了 MakerDAO / Sky 的官方文档与核心仓库，并记录版本与代币命名。
- [ ] 有一张资产与债务关系图，标出 `Vat`、`urn`、`ink`、`art`、`rate`、`dai`。
- [ ] 有一张风险控制旋钮图，列出 `mat`、`spot`、`line`、`dust`、`chop`、`duty` 各自作用。
- [ ] 有一张模块职责图，覆盖 `Jug`、`Spotter`、`Dog` / `Clipper`、`Vow` 与 Join / 管理器。
- [ ] 有一页稳定系统骨架说明，讲清稳定币如何被创造、计费与约束。
- [ ] 写清了清算与治理如何参与维持稳态，以及至少一个参数变化带来的连锁影响。
- [ ] 有一份待继续阅读的问题清单，每条标注属于账本、参数、清算、治理还是实现层。
