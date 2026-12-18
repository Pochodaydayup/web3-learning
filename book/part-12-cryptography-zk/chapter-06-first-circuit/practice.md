# 第 6 章项目实践

## 实践目标

从零完成一个带负例测试的 Circom Merkle 成员证明电路，并用 Solidity 验证器在本地跑通；再用 Noir 完成一个最小程序。目标不是写大电路，而是亲手体验「约束、witness、证明、链上验证」的闭环。

## 操作步骤

1. 记录你的工具链版本：`circom --version`、`snarkjs --version`、`nargo --version`、Node 版本，全部写进笔记。
2. 先用 Circom 写乘法电路，完成编译、witness、证明、验证四步，确认输出 `OK`。
3. 写 `MerkleProof2` 电路：4 个叶子（2 层），用 circomlibjs 的 Poseidon 建树并生成兄弟哈希与方向。
   - 把已知 root 作为公开输入 `expectedRoot` 传入，并在电路里约束 `computedRoot === expectedRoot`。
4. 生成一份合法 witness 与证明并验证通过；记录 public.json 里有哪些公开输入。
5. 构造 4 个负例：改叶子、改兄弟哈希、把 `pathIndices` 改成 2、把 `expectedRoot` 改成别的值；确认证明或验证失败。
6. 临时删掉 `pathIndices[i] * (pathIndices[i] - 1) === 0`，重复第 5 步里「索引为 2」的负例，观察它是否还能通过，理解约束不足的危害。
7. 用 snarkjs 导出 Groth16 的 Solidity 验证合约，部署到本地 anvil 或用 Foundry 测试；用合法 proof 调用通过，用篡改的公开输入调用失败。
8. 用 Noir 写乘法程序并添加 `#[test]`，运行 `nargo test` 与 `nargo execute`；若环境可安装 Barretenberg，再完成一次 prove/verify。
9. 写一页复盘：三件最容易漏约束的地方、你的负例如何发现它们、部署验证合约时公开输入顺序如何对齐。

## 交付物

1. Circom 电路源码、建树与证明脚本、witness/证明文件。
2. Solidity 验证合约测试日志：合法证明通过，篡改公开输入或索引的负例失败。
3. Noir 项目与 `nargo test` / `nargo execute` 输出。
4. 一页复盘：工具链版本、公开输入顺序表、约束不足实验记录。
