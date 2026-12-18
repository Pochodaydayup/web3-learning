# 第 3 章练习题参考答案

## 概念题

1. 绑定性防承诺者反悔，确保同一个承诺只能打开成原来的值；隐藏性防旁观者提前得知内容。哈希是公开函数，候选值少时可以直接枚举，所以要用随机盐把输入空间拉大，使 `H(m || salt)` 无法靠枚举候选 `m` 匹配。
2. Merkle 承诺证明「某元素属于集合」，证明大小 `O(log n)`，验证只需哈希，适合白名单、交易/状态树；多项式承诺证明「多项式在点 `a` 的值为 y」或更一般的代数关系，承诺和证明大小固定（KZG），适合零知识证明与 blob 数据。Merkle 要打开元素本身，无法在不暴露整张表的情况下高效证明代数关系。
3. `τ` 是可信设置中的秘密点，参考串里只有它的幂次对应的群元素。知道 `τ` 的人可以伪造承诺与求值证明（例如为任何值构造能通过配对的证明），所以它必须销毁。多方仪式中最终秘密由所有参与者的秘密组合而成，只要至少一位参与者诚实地生成随机秘密、公布结果后销毁本地秘密，最终秘密就不可知。
4. `versioned_hash = 0x01 || sha256(kzg_commitment)[1:]`，即先对 48 字节的 KZG 承诺做 SHA-256，取后 31 字节，再接上版本号字节 `0x01`。它不是对 blob 原始数据求哈希，而是对承诺求哈希，目的是让执行层用一个 32 字节引用指向共识层里的承诺。

## 分析题

1. 用户无法从 L1 上公开的数据重建 L2 状态：一旦 sequencer 下线、拒绝服务或作恶，用户可能拿不到自己余额和交易的证明，无法独立生成提款证明；如果桥没有强制退出通道，资金会被卡住。承诺只证明「sequencer 以前承诺过某个状态」，不保证数据可获得；Rollup 必须把数据发布到有 DA 保证的层（如 L1 blob/calldata），或明确披露依赖第三方 DA 的风险。
2. `0x0a` 只检查「`versioned_hash` 与 `commitment` 匹配，并且 `p(z)=y` 的 KZG 证明成立」。它不知道这个 `versioned_hash` 是否真的属于当前交易的 blob。攻击者可以自己构造一个多项式、承诺和证明，把对应的 `versioned_hash` 作为参数传入；如果合约不做「它必须等于交易的 `blobVersionedHashes[i]`」这类检查，就会接受合同自己编造的数据。合约必须把 `versioned_hash` 绑定到交易/批次里已承诺的 blob 引用。
3. 若表有 `n` 个元素，每个元素的 Merkle 证明大小为 `O(log n)`，要证明一个关于整张表的求值结论，要么提交所有 `n` 个元素和证明（`O(n log n)` 数据），要么让验证者自己插值并计算（`O(n)` 计算，且需知道所有元素）。KZG 把承诺和证明都压到 48 字节、验证只需常数次配对，才能支持「在不公开整张表的情况下证明求值」。
4. 错误。KZG 依赖 BLS12-381 上的椭圆曲线离散对数和双线性配对假设；大规模量子计算机上的 Shor 算法会破坏这些假设，也能从公开点反推秘密。因此 KZG 不是后量子方案。基于哈希的承诺、Merkle 树，以及基于哈希的证明系统（如 FRI/STARK）才更接近后量子方向，但也需要审慎评估具体参数。

## 代码题

1. 参考实现：

```js
import { keccak256, toBytes, concat } from "viem";
import { randomBytes } from "node:crypto";
const salt = new Uint8Array(randomBytes(32));
const commit = (msg, s) => keccak256(concat([toBytes(msg), s]));
const verify = (c, msg, s) => commit(msg, s) === c;
// 无盐时，对 ["rock","paper","scissors"] 逐个算 keccak256 即可匹配；
// 加盐后，攻击者不知道 32 字节随机盐，无法枚举出承诺原像。
```

   注意盐必须足够随机并保留到打开阶段；重复使用同一个盐会削弱隐藏性。
2. `versioned_hash` 计算与输入拼装示意：

```js
import { sha256, hexToBytes, concat } from "viem";
const commitment = hexToBytes("0x...");            // 48 字节
const hashBytes = hexToBytes(sha256(commitment));  // 32 字节
const versionedHash = concat([new Uint8Array([0x01]), hashBytes.slice(1)]);
const input = concat([versionedHash, z, y, commitment, proof]); // 共 192 字节
```

   Solidity 里同样要对 `commitment` 做 `sha256`，把结果最高字节替换成 `0x01` 后与 `versionedHash` 比较（不是把 `0x01` 拼在哈希末尾），或直接调用预编译并校验返回值；无论如何都要确认 `versionedHash` 来自可信的 blob 引用。
3. 用 c-kzg-4844 验证时，调用 `verify_kzg_proof(commitment, z, y, proof)` 一类的接口（以所用版本 API 为准），合法向量返回 true；把 `y` 加 1 或翻转 `proof` 的一个字节后返回 false。关键是记录测试向量来源，并注意 `z`、`y` 必须是 32 字节的域元素编码。

## 实践验收清单

- [ ] 哈希承诺的 `commit` 与 `verify` 对同一组输入结果一致
- [ ] 无盐情况下能枚举出承诺原像，加 32 字节随机盐后枚举失败
- [ ] 能从给定 commitment 正确算出 `versioned_hash`，与真实交易字段一致
- [ ] 拼装的 `0x0a` 输入恰好 192 字节，字段顺序与长度正确
- [ ] 合法向量调用 `0x0a` 成功，返回值为 `4096` 和 `BLS_MODULUS`
- [ ] 篡改 `y`、篡改 `proof`、篡改 `versioned_hash` 三个负例都失败
- [ ] 复盘准确区分了 KZG 证明、数据可用性、版本化哈希三者
