# 第 4 章 升级模式与初始化 · 练习题参考答案

## 概念题

1. 因为代理体系中业务状态保存在 proxy 的 storage，而 implementation 的 constructor 只在实现合约自身部署时运行，只写实现自己的 storage，无法初始化 proxy。initializer 通过 delegatecall 在 proxy 上下文执行，并需要额外的一次性保护。
2. Proxy 是长期稳定的地址和入口，保存状态、接收调用并转发；Implementation 只承载业务逻辑代码，在 delegatecall 下读写 proxy 的 storage。升级只改变 proxy 指向的实现地址，不搬走状态。
3. EVM 按 storage slot 和偏移读写，不按变量名寻址。升级时若在已有变量前插入、删除或调换变量，或改变类型与继承顺序，新代码会把旧数据按错误位置解释，而编译往往不会报错。
4. 二者的共同点是：调用方始终面对固定 Proxy 地址，状态留在 Proxy，通过 delegatecall 执行实现代码，升级须经明确权限控制。区别是 Transparent Proxy 把升级入口放在代理/ProxyAdmin 侧，UUPS 把升级入口和 `_authorizeUpgrade` 放在实现合约中。

## 分析题

1. 升级后余额异常，存储布局变化是首要怀疑对象：
   - 新实现可能把新变量插到旧变量之前，或删除了已占用的槽位，使旧余额被当成别的类型读取；
   - 改继承顺序或变量类型也会改变槽位与打包，原数据仍在链上，只是含义被错位解释；
   - 应先对比新旧实现的 storage layout，确认已有槽位完全一致、新变量只追加，并用线上状态的 fork 测试验证。
2. 实现合约未正确锁住初始化入口时，攻击者可能获得：
   - 抢先调用 `initialize` 并设置 owner、管理员或初始参数，从而取得升级、提款或改配置权限；
   - 若实现自身也允许初始化，还可污染实现地址的状态并造成前端或治理误读；
   - 部署应将 proxy 创建与初始化原子化，并在实现 constructor 中调用 `_disableInitializers()`。
3. “能升级”只说明代码可替换，成熟升级系统还需要：
   - 存储布局兼容、状态语义兼容、ABI 与事件兼容；
   - 初始化版本单调且防重入，实现自身禁用初始化；
   - 升级权由多签、治理或 timelock 控制，并有真实状态测试、监控、公告和可验证的回滚预案。

## 代码题

1. 思路：对比普通版与 Upgradeable 版时抓三处差异。
   - constructor：普通版部署时写自己的 storage；升级版通常为空 constructor 并禁用初始化，业务配置移到 `initialize`。
   - 变量声明：升级版继承 Upgradeable 模块，使用预留 `__gap` 或命名空间，新增变量只能在末尾追加。
   - 初始化逻辑：升级版用 `initializer`，后续升级用 `reinitializer(n)`，并在同一笔交易中完成升级与初始化。
2. 思路：以下示例基于 OpenZeppelin 5.x，状态变量从 slot 0 开始规划，代理部署后由 `initialize` 设置 owner。
   ```solidity
   import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
   import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
   import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";

   contract BankV1 is Initializable, UUPSUpgradeable, OwnableUpgradeable {
       mapping(address => uint256) public balances;
       uint256 public totalDeposited;

       /// @custom:oz-upgrades-unsafe-allow constructor
       constructor() { _disableInitializers(); }
       function initialize(address initialOwner) external initializer {
           __Ownable_init(initialOwner);
           __UUPSUpgradeable_init();
       }
       function deposit() external payable {
           balances[msg.sender] += msg.value;
           totalDeposited += msg.value;
       }
       function _authorizeUpgrade(address) internal override onlyOwner {}
   }
   ```
   上述必须在 `initialize` 中配置的是 owner、升级初始化以及任何初始费率或参数；若使用 4.x，`__Ownable_init()` 的签名不同，必须按所锁定版本调整。
3. 思路：升级检查清单至少按四类逐项勾选。
   - 存储兼容：已有槽位和打包不变，新变量只追加，继承顺序稳定，保留废弃槽位，布局报告通过；
   - 权限：升级函数受多签或 timelock 控制，`_authorizeUpgrade` 不可漏保护，实现自身不能可随意初始化；
   - 初始化：proxy 已初始化、版本号正确，升级新增状态使用 `reinitializer` 且只执行一次；
   - 测试与回滚：在真实状态 fork 上完成升级，验证读写、资金路径、事件与 ABI，并确认旧实现能读懂新状态。

## 实践验收清单

- [ ] 普通版与升级版的结构对比笔记写明了初始化、继承库、状态变量和管理员权限差异。
- [ ] Proxy、Implementation 与 storage 的关系图标出了调用始终进入 Proxy，状态也留在 Proxy。
- [ ] 关系图明确标出升级指针由谁控制，以及 delegatecall 中 `address(this)` 和 `msg.sender` 的含义。
- [ ] 升级前检查清单覆盖存储兼容、权限、初始化和测试与回滚四类。
- [ ] 能说明未初始化 proxy 和未禁用 initialization 的 implementation 各有什么风险。
- [ ] 至少列出一个会无声破坏旧数据的存储布局变更例子。
- [ ] 说明了升级与初始化最好原子执行，并解释为什么指针回退不等于状态回滚。
