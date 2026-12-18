# 第 1 章练习题

## 概念题

1. 哈希函数的抗原像、抗第二原像、抗碰撞分别是什么意思？
2. 为什么说 Merkle 证明只能证明「叶子属于某个根」，不能证明「根是可信的」？
3. 以太坊区块头里的 stateRoot、transactionsRoot、receiptsRoot 分别承诺了什么？
4. EIP-4844 为什么用 KZG 承诺而不是普通 Merkle 根来承诺 blob？

## 分析题

1. 一个空投合约允许调用者自己传入 `root` 和 `proof`，会发生什么？
2. 某前端用 `keccak256(abi.encodePacked(domain, address))` 生成叶子，合约用 `keccak256(abi.encode(domain, address))` 验证，为什么所有用户都验证失败？
3. 如果只信任某个 RPC 返回的 `stateRoot`，再委托它做 `eth_getProof`，这样的「状态验证」安全吗？为什么？
4. 为什么普通 Merkle 树不容易直接证明「某个地址不在白名单里」？可以改用哪些结构？

## 代码题

1. 用 JavaScript（`viem`、`ethers` 或你熟悉的 keccak 库）把 8 个地址建成一棵排序配对 Merkle 树，输出根和其中一个叶子的证明。
2. 写一段 Solidity（可以用 OpenZeppelin 的 `MerkleProof`）验证第 1 题生成的证明，并补充一条负例测试。
3. 调用一次 `eth_getProof` 或读取一个真实区块的 `stateRoot`，解释返回字段里哪些部分对应状态 trie 的证明。
