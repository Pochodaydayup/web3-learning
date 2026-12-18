# 第 3 章练习题参考答案：Trie 与 State Root

## 概念题

1. **`stateRoot` 是 Merkle Patricia Trie 根节点的哈希，不是扁平哈希。** 它按半字节路径组织账户和存储，并通过哈希嵌套支持局部更新、子树复用和局部证明。
2. **区块头空间固定且必须让全网快速比对，不能塞入完整状态。** 根哈希只需 32 字节就能承诺整棵状态树，节点可共享底层数据，轻客户端也能凭根验证证明。
3. **`storageRoot` 是该合约存储树的根，并嵌在账户叶子中。** 任意存储槽变化都会改变 `storageRoot`，进而改变账户叶子和全局 `stateRoot`，因此读存储需要两层证明。
4. **RPC 返回值只是节点的一家之言，proof 能绑定到可信根。** 验证者用账户证明和存储证明逐层重算到区块头 `stateRoot`，还能验证不存在；若根也由同一个节点给出，则只是转移了信任。

## 分析题

1. 只给最终值无法证明它属于区块 N 的状态承诺：
   - 需要可信区块头中的 `stateRoot`，先用 `accountProof` 验证合约账户叶子，解出其中的 `storageRoot`；
   - 再用 `storageProof` 与目标槽位、声称的值重算存储树，确认结果等于该 `storageRoot`；
   - 缺少任一层，节点都可以给出与真实状态无关但看似合理的数值；证明还必须绑定区块哈希、区块号和链 ID，避免被旧快照或另一条链复用。
2. 普通大对象哈希缺少局部能力：
   - 每次改一个余额都要重新序列化并哈希全部状态，更新成本随状态总量线性增长；
   - 证明一个键值需要提供或重算全部数据，无法只给一条短路径；
   - MPT 只需重算叶子到根的路径，未变化子树继续共享，并允许按路径验证包含或非包含。
3. 桥接协议依赖“根同步 + 证明验证”的组合：
   - 桥先在目标链接收或同步权威根，例如 L1 区块头或已最终化的 L2 状态承诺；
   - 用户或中继提交账户证明、存储证明和业务事件证明，桥合约重算到已接受根；
   - 只有证明成立才锁定、释放或铸造资产，因而不必盲信单个中继者，但仍必须处理根新鲜度、最终性、重放与合约升级风险。

## 代码题

1. 读取指定区块的 `stateRoot`，并记录对应区块哈希：
   ```ts
   const block = await publicClient.getBlock({ blockNumber: 21_000_000n });
   console.log({
     number: block.number,
     hash: block.hash,
     stateRoot: block.stateRoot,
     parentHash: block.parentHash,
   });
   // stateRoot 承诺的是该区块执行完成后的账户与 storage 状态；
   // 后续每个改变状态的区块都会产生新的 stateRoot，旧根只对应历史快照。
   ```
2. 调用 `eth_getProof` 并解释返回结构：
   ```ts
   const proof = await publicClient.getProof({
     address: tokenAddress,
     storageKeys: [slot],
     blockNumber: 21_000_000n,
   });
   console.log({
     accountProof: proof.accountProof, // 世界状态树路径节点
     balance: proof.balance,           // 账户 ETH 余额
     nonce: proof.nonce,
     codeHash: proof.codeHash,         // 字节码承诺
     storageHash: proof.storageHash,   // 存储树根，须由账户证明验证
     storageProof: proof.storageProof, // 每项含 key、value、proof
   });
   ```
   返回解释：`accountProof` 负责把账户叶子接到可信 `stateRoot`，`storageHash`（即账户叶子里的 `storageRoot`）是两层证明的桥梁，`storageProof[0].proof` 负责把槽位键值接到该存储根，`value` 只有在两层都验证通过后才可信。
3. 关系图可按自上而下结构绘制：
   ```mermaid
   graph TD
     H["区块头 stateRoot"] --> W["世界状态树：key=账户地址"]
     W --> A["账户叶子：nonce/balance/codeHash/storageRoot"]
     A --> S["存储树根：storageRoot"]
     S --> T["存储 Trie：key=storage slot"]
     T --> V["槽位值 value"]
     P1["accountProof：把账户叶子接回 stateRoot"] -.-> W
     P2["storageProof：把槽位接回 storageRoot"] -.-> T
   ```

## 实践验收清单

- [ ] 选定了普通账户余额、ERC-20 余额或简单合约槽位中的一个明确目标。
- [ ] 固定了区块号与区块哈希，并记录了该区块头中的 `stateRoot`。
- [ ] 保存了一组真实的 `eth_getProof` 返回样例，至少包含 `accountProof`、`storageHash`、`storageProof`。
- [ ] 说明中区分了全局状态树、账户叶子和合约存储树，并给出两层的连接关系。
- [ ] 配有关系图，能把“区块头到状态根、再到槽位值”的路径直观串起来。
- [ ] 能向会写 dApp 的开发者讲清“为什么只信 RPC 返回值不够”和“根必须来自可信区块头”。
- [ ] 若使用历史区块，已确认节点具备归档或历史证明能力，而不是默认普通全节点可用。
