# 实验台：在浏览器里跑 Foundry

`forge` 是原生命令行程序，GitHub Pages 只是静态托管，没法在网页里直接执行它。不过页面上的按钮可以**触发 GitHub Actions**，让 GitHub 的云端 runner 替你运行 `forge build` 和 `forge test`，并把结果显示在页面里。

## 点击按钮在线验证

<LabVerify />

- 没有填写 Token 时，点击「运行验证」会打开发布在 GitHub 的 Actions 页面，登录后点 **Run workflow** 即可；
- 填写一个有该仓库 Actions 权限的 GitHub Token 后，可以在当前页面一键触发并轮询运行结果（Token 只存在你本机浏览器的 localStorage，不会上传到别处）。

## 一键在浏览器里打开实验台

1. 点击下面的链接，在浏览器中创建 Codespace（会自动按 `.devcontainer/devcontainer.json` 安装 Foundry 和 forge-std）：

   👉 [在 Codespaces 中打开实验台](https://codespaces.new/Pochodaydayup/web3-learning?quickstart=1)

2. 等终端出现提示符后，直接输入：

```bash
cd code/contracts-lab
forge test -vvv
```

3. 想单步看某个测试的执行过程、调用栈和状态变化，用：

```bash
forge test --match-test test_DepositUpdatesBalance -vvvv
```

Codespace 是 GitHub 提供的云端容器（免费账户每月有一定额度），打开的就是一个完整的网页版 VS Code，终端里可以运行所有 `forge` / `cast` / `anvil` 命令，和本地体验一致。

## 其他可用方式

### 1. GitHub Actions 自动跑测试

每次修改 `code/contracts-lab/` 并 push，`.github/workflows/foundry.yml` 会自动执行 `forge build --sizes` 和 `forge test -vvv`。在仓库的 **Actions → Foundry Lab Tests** 里可以看日志和失败原因。

### 2. 在自己的电脑上运行

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup
cd code/contracts-lab
forge install foundry-rs/forge-std
forge test -vvv
```

### 3. 只想在浏览器里试单个合约？

[Remix IDE](https://remix.ethereum.org) 可以编译、部署、调试单个 Solidity 文件——把 `code/contracts-lab/src/*.sol` 贴进去即可；但 Remix 跑不了 Foundry 的测试，完整实验仍请用 Codespaces。

## 常用 `forge` 命令

| 命令 | 作用 |
|---|---|
| `forge build` | 编译合约 |
| `forge test` | 跑测试；`-vvv` 看失败原因，`-vvvv` 看完整 trace |
| `forge test --match-test <名字>` | 只跑匹配的测试 |
| `forge test --gas-report` | 看每个函数的 gas 消耗报告 |
| `forge coverage` | 看测试覆盖率 |
| `forge fmt` | 格式化 Solidity 代码 |
| `forge inspect <Contract> abi` | 查看合约 ABI / storage layout / bytecode |
| `forge script script/Deploy.s.sol` | 运行部署脚本 |
| `anvil` | 启动本地测试链（在 Codespaces 中也可以开第二个终端运行） |

> 提示：`forge` 的版本迭代较快，个别子命令或参数可能随版本调整；遇到 `unknown command` 时先看 `forge --help`。

## 为什么不能直接在 GitHub Pages 里跑？

GitHub Pages 只提供静态文件托管，没有执行后端程序的服务器。要在页面里执行 `forge`，执行环境必须放在某个容器或服务器里：

- **GitHub Codespaces**（推荐）：免费额度内、免运维，浏览器直接使用；
- **自建容器**：在 VPS / Fly.io / Render 等部署 `code-server` 或 `ttyd` 终端，再在页面里用 iframe 嵌入——可以做到「完全内嵌在书站页面中」，但需要额外维护一台服务器。

本页采用 Codespaces 方案：不增加运维成本，也能在浏览器里直接用 `forge`。
