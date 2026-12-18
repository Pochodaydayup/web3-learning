# 第 3 章延伸阅读

## 必读

- [EIP-4844: Shard Blob Transactions](https://eips.ethereum.org/EIPS/eip-4844)：blob 交易、版本化哈希、KZG 证明与点求值预编译的权威规范。
- [EIP-7594: PeerDAS](https://eips.ethereum.org/EIPS/eip-7594)：Fusaka 引入的数据可用性采样与 blob 列证明。
- [KZG 原始论文（eprint 2020/500）](https://eprint.iacr.org/2020/500)：Constant-Size Commitments to Polynomials and Their Applications。

## 进阶

- [Vitalik：Trusted Setup](https://vitalik.eth.limo/general/2022/03/14/trustedsetup.html)：可信设置与多方仪式的直觉解释。
- [Dankrad Feist：KZG Polynomial Commitments](https://dankradfeist.de/ethereum/2020/06/16/kate-polynomial-commitments.html)：从多项式到配对的推导式讲解。
- [EIP-7918: Blob base fee bounded by execution cost](https://eips.ethereum.org/EIPS/eip-7918)：blob 费用下限与费用市场设计。

## 实战

- [c-kzg-4844](https://github.com/ethereum/c-kzg-4844)：以太坊官方 KZG 库，可对照测试向量阅读。
- [go-kzg-4844](https://github.com/crate-crypto/go-kzg-4844)：Go 实现，适合对照以太坊客户端代码。
- [Ethereum KZG Ceremony](https://github.com/ethereum/kzg-ceremony)：EIP-4844 可信设置仪式的实现与验证代码。
