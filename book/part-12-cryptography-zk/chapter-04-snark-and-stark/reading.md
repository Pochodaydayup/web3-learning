# 第 4 章延伸阅读

## 必读

- [Groth16 原始论文（eprint 2016/260）](https://eprint.iacr.org/2016/260)：最小证明尺寸的配对式 SNARK。
- [PLONK 原始论文（eprint 2019/953）](https://eprint.iacr.org/2019/953)：通用可信设置与多项式承诺的证明系统。
- [FRI 原始论文（eprint 2017/1347）](https://eprint.iacr.org/2017/1347)：Fast Reed-Solomon Interactive Oracle Proof of Proximity。

## 进阶

- [STARK 原始论文（eprint 2018/046）](https://eprint.iacr.org/2018/046)：透明证明系统与 AIR 的理论基础。
- [Vitalik：An approximate introduction to how zk-SNARKs are possible](https://vitalik.eth.limo/general/2021/01/26/snarks.html)：从多项式承诺到 SNARK 的直觉入门。
- [Vitalik：STARKs, Part I: Proofs with Polynomials](https://vitalik.eth.limo/general/2017/11/09/starks_part_1.html)：用多项式解释 STARK 与低度测试。
- [Why and how zk-SNARK works（arXiv:1906.07221）](https://arxiv.org/abs/1906.07221)：从零构造 SNARK 的长文教程。
- [Proofs, Arguments, and Zero-Knowledge（Thaler）](https://people.cs.georgetown.edu/jthaler/ProofsArgsAndZK.pdf)：系统教材，适合作为长期参考书。

## 实战

- [snarkjs](https://github.com/iden3/snarkjs)：Circom 生态的 Groth16 / PLONK 证明工具链。
- [gnark](https://github.com/Consensys/gnark)：Go 语言的 zk-SNARK 库，可读 Groth16/PLONK 实现。
- [RISC Zero](https://github.com/risc0/risc0)：zkVM 实现，观察 STARK 到链上验证的包装流程。
