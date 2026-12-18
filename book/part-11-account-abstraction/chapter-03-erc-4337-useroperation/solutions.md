# 第 3 章练习题参考答案

## 概念题

1. UserOperation 是应用层结构，不是协议层交易：它没有 EOA 签名，不能直接广播进 mempool，也没有协议级的 gas 与 nonce 规则；它由 Bundler 模拟并打包成一笔调用 EntryPoint 的普通交易。它的 nonce 由 EntryPoint 校验，签名对象是 userOpHash。
2. `validationData` 由账户在 `validateUserOp` 中返回，用来表达：签名是否有效、`validUntil` 与 `validAfter` 时间窗（是否在有效期内），以及是否把签名验证委托给某个 Aggregator（具体打包格式随版本变化）。
3. 模拟：Bundler 在提交前用 `eth_call` 等方式跑一遍验证和执行，估算 gas 并拒绝会失败的操作；验证：链上 EntryPoint 调 `validateUserOp` 与 Paymaster 的验证函数，检查签名、nonce、prefund 和存款；执行：EntryPoint 执行账户 `callData`，随后结算 gas、发事件。
4. `validatePaymasterUserOp` 在验证阶段调用，决定是否愿意为这笔操作付款，返回 context 和有效期；`postOp` 在执行之后调用，用实际 gas 成本做结算（如扣 ERC-20 或记账），必须小心重入与回滚。

## 分析题

1. 因为地址在部署前是反事实地址，任何人都可能往这个地址发交易。如果部署与首次验证不在同一笔操作里完成，攻击者可以先调用 Factory 或初始化函数，抢先把账户所有者设成自己，再等用户往该地址转入资产。
2. `waitForTransactionReceipt` 查的是链上交易哈希，userOpHash 不会在节点里对应一笔交易，因此会一直查不到或报错。正确流程：记录 userOpHash → 轮询 `eth_getUserOperationReceipt` → 从回执中取 `receipt.transactionHash` → 再按需要查交易回执；同时处理 Bundler 拒绝、超时和切换 Bundler。
3. 可能原因：模拟之后链上状态变了（余额、nonce、授权额度被其他交易改动）；Bundler 模拟时的 gas 限额与链上实际消耗不一致；Paymaster 在链上验证/结算时条件不满足。排查顺序：看 AA 错误码定位验证还是执行 → 查 `UserOperationEvent` 的 success → 对该 tx 做 trace → 对比模拟与上链之间的状态变化。

## 代码题

1. 参考结构：
   ```solidity
   struct PackedUserOperation {
       address sender;
       uint256 nonce;
       bytes initCode;
       bytes callData;
       bytes32 accountGasLimits;   // verificationGasLimit | callGasLimit
       uint256 preVerificationGas;
       bytes32 gasFees;            // maxPriorityFeePerGas | maxFeePerGas
       bytes paymasterAndData;
       bytes signature;
   }
   ```
   打包的目的是减少 calldata 长度、降低 gas；两个 128 位数值拼进一个 32 字节字。具体位布局以对应版本接口为准。
2. 伪代码：
   ```ts
   const gas = await bundler.request("eth_estimateUserOperationGas", [userOp, entryPoint])
   const hash = await bundler.request("eth_sendUserOperation", [userOp, entryPoint])
   const receipt = await poll(() =>
     bundler.request("eth_getUserOperationReceipt", [hash])
   )
   ```
   参数与返回值以 Bundler 文档为准，注意不同 Bundler 的方法前缀可能不同。
3. 骨架：
   ```solidity
   function validateUserOp(
       PackedUserOperation calldata userOp,
       bytes32 userOpHash,
       uint256 missingAccountFunds
   ) external returns (uint256 validationData) {
       if (msg.sender != address(entryPoint)) revert Unauthorized();
       if (!_isValidSignature(userOpHash, userOp.signature)) {
           return 1; // SIG_VALIDATION_FAILED
       }
       if (missingAccountFunds > 0) {
           (bool ok,) = msg.sender.call{value: missingAccountFunds}("");
           if (!ok) revert PrefundFailed();
       }
       return 0; // 可选：打包 validUntil / validAfter / aggregator
   }
   ```

## 实践验收清单

- [ ] 记录了 EntryPoint 版本与地址，且与 SDK、Bundler 配置一致。
- [ ] 保存了至少一笔成功 UserOperation 的 userOpHash、tx hash 与区块号。
- [ ] 能从 `eth_getUserOperationReceipt` 中读出 `actualGasCost` 与 `UserOperationEvent`。
- [ ] 能说清账户的 nonce 变化和是否在本次操作中部署。
- [ ] 记录了 gas 由谁支付（账户存款、Paymaster 或赞助方）。
- [ ] 至少解释过一个 AA 错误码或一次回滚的定位过程。
- [ ] 能区分「Bundler 拒绝」「验证失败」「执行失败」三类状态。
