# 第 4 章练习题参考答案：低级调用、返回数据与回滚

## 概念题

1. **低级调用只返回 EVM 协议结果 `(success, returndata)`，不附带业务语义。** 它不自动检查目标有无代码、不自动解码返回值，也不因为 `success == false` 自动 revert。
2. **`CALL` 切到目标 storage 并以当前合约为 `msg.sender`，可附带 value；`DELEGATECALL` 用目标代码但保留当前 storage、地址、sender 和 value；`STATICCALL` 只读且 `msg.value` 为 0。** 三者的状态归属与写权限不同。
3. **revert data 保留失败的结构化原因，例如 `Error(string)`、`Panic(uint256)` 和自定义错误。** 调试、前端提示、代理冒泡和集成方处理都依赖它，换成一句泛化字符串会丢失根因。
4. **`success == true` 只表示这一帧没有 revert。** 调用无代码地址、ERC20 返回 `false` 或返回格式错误都可能成功结束，业务是否完成必须由调用方检查。

## 分析题

1. **代理把实现回滚统一改成 `"proxy failed"`，会切断最外层与根因之间的诊断信息。**
   - 前端和用户无法区分余额不足、权限失败、算术 panic 或自定义错误，只能看到模糊失败。
   - 集成方无法按错误类型做重试或提示，排障只能依赖深入 trace 或源码猜测。
   - 多层代理和路由器会层层覆盖原始原因，最外层反而看不到内层真实失败点。
   - 正确做法是失败时保留原始 returndata 并原样冒泡，除非明确要映射业务错误并记录原数据。
2. **对外部合约返回直接 `abi.decode`，可能在长度、格式、成本和语义四个层面出错。**
   - 数据过短、偏移越界或布尔值非法时，`abi.decode` 会直接 revert，调用方丢掉原始调用结果。
   - 数据长度够但内容的业务值是 `false` 或错误类型时，可能被解成看似有效的结果。
   - 恶意合约可返回超长数据制造返回炸弹，拷贝和内存扩展消耗大量 gas 甚至 OOG。
   - 应先检查 `success`、目标代码与返回长度，限制拷贝大小，再按接口定义解码并校验业务值。
3. **低级调用是安全审查重点，因为它绕过了编译器的全部护栏并把责任交给业务代码。**
   - 忽略 `success` 会把失败当成功，调用无代码地址也会「成功」。
   - `delegatecall` 目标可被控制时会直接改写当前合约 storage，造成权限或代理劫持。
   - 未限制 value、gas、返回数据或重入顺序，会引入资金损失、OOG 和状态不一致。
   - 它常用于代理、路由、批量执行和资产适配层，一旦边界处理错误，影响往往波及全部用户资金。

## 代码题

1. **对比普通接口调用与低级调用在失败处理上的差异。**
   ```solidity
   interface ITarget { function ping(uint256 x) external returns (uint256); }

   function viaInterface(address target) external returns (uint256) {
       return ITarget(target).ping(1); // 失败会自动向上 revert
   }
   function viaLowLevel(address target) external returns (bool ok, bytes memory ret) {
       (ok, ret) = target.call(abi.encodeWithSelector(ITarget.ping.selector, 1));
       // 不检查 ok 时，调用失败只会得到 ok == false，本函数仍会继续
   }
   ```
2. **包装函数应在失败时原样冒泡 revert data。**
   ```solidity
   function callAndBubble(address target, bytes calldata data)
       external
       returns (bytes memory ret)
   {
       bool ok;
       (ok, ret) = target.call(data);
       if (!ok) {
           assembly { revert(add(ret, 32), mload(ret)) }
       }
   }
   ```
   若业务要求目标必须是合约，还应在调用前检查 `target.code.length > 0`；若要兼容 ERC20，成功时还要按业务接口检查空返回或 `bool`。
3. **审查一处代理 `delegatecall` 的上下文假设与风险点。**
   ```solidity
   fallback() external payable {
       address impl = _implementation(); // 必须来自受保护槽，不能由用户任意传入
       (bool ok, bytes memory ret) = impl.delegatecall(msg.data);
       if (!ok) assembly { revert(add(ret, 32), mload(ret)) }
       assembly { return(add(ret, 32), mload(ret)) }
   }
   ```
   审查要点：执行实现代码但读写代理 storage，所以实现布局必须兼容；`msg.sender` 与 `msg.value` 会保留，实现不能把代理当成普通调用方；返回值与错误需原样冒泡；升级入口、初始化函数和实现地址必须受权限保护。

## 实践验收清单

- [ ] 已写最小示例合约，包含正常返回、回滚外部调用和低级 `call` 包装函数。
- [ ] 已分别观察成功时的 `ok/returndata` 与失败时的 `ok/revert data`。
- [ ] 已为成功与失败路径写 Foundry 测试，断言具体错误选择器或原始数据。
- [ ] 已查看失败 trace，定位最深回滚点以及上层是否包装了错误。
- [ ] 一份调用成功/失败路径说明写清状态回滚范围与 gas 仍被消耗。
- [ ] 低级调用审查清单覆盖目标代码、`success`、返回长度、解码、错误冒泡和重入。
- [ ] 清单明确区分 `call`、`delegatecall`、`staticcall` 的适用场景与风险边界。
- [ ] 至少给出一种改进：原样冒泡、限制返回大小或调用前确认目标有代码。
