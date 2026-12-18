# 第 1 章延伸阅读

## 必读

- [Ethereum 开发者文档：Merkle Patricia Trie](https://ethereum.org/en/developers/docs/data-structures-and-encoding/patricia-merkle-trie/)：解释执行层状态树、交易树与收据树的结构。
- [EIP-4844: Shard Blob Transactions](https://eips.ethereum.org/EIPS/eip-4844)：blob 交易、版本化哈希和 KZG 点求值预编译的规范。
- [EIP-1186: eth_getProof](https://eips.ethereum.org/EIPS/eip-1186)：账户与存储 Merkle 证明的 RPC 接口。

## 进阶

- [OpenZeppelin MerkleProof 文档](https://docs.openzeppelin.com/contracts/5.x/api/utils#MerkleProof)：合约侧 Merkle 证明验证的约定与安全提示。
- [Merkle Proofs for Offline Data Integrity](https://ethereum.org/en/developers/tutorials/merkle-proofs-for-offline-data-integrity/)：以太坊官方教程，手写 Merkle 证明的工程视角。
- [Ethereum consensus-specs](https://github.com/ethereum/consensus-specs)：SSZ Merkle 化与共识层数据结构的规范来源。

## 实战

- [Helios：以太坊轻客户端](https://github.com/a16z/helios)：用 Rust 实现的轻客户端，观察它如何验证区块头和状态证明。
- [c-kzg-4844](https://github.com/ethereum/c-kzg-4844)：EIP-4844 KZG 承诺与证明的 C 实现，对照第 3 章阅读。
- [viem 文档](https://viem.sh/docs/)：前端常用哈希、签名与证明工具的实际 API。
