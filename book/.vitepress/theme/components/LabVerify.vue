<script setup lang="ts">
import { computed, onMounted, ref } from "vue";

const OWNER = "Pochodaydayup";
const REPO = "web3-learning";
const WORKFLOW = "foundry.yml";
const ACTIONS_URL = `https://github.com/${OWNER}/${REPO}/actions/workflows/${WORKFLOW}`;
const API_RUNS = `https://api.github.com/repos/${OWNER}/${REPO}/actions/workflows/${WORKFLOW}/runs?per_page=1`;
const API_DISPATCH = `https://api.github.com/repos/${OWNER}/${REPO}/actions/workflows/${WORKFLOW}/dispatches`;
const TOKEN_KEY = "web3-learning-actions-token";

const token = ref("");
const run = ref<any>(null);
const loading = ref(false);
const message = ref("");
const error = ref("");
let pollTimer: number | undefined;

onMounted(() => {
  try {
    token.value = localStorage.getItem(TOKEN_KEY) ?? "";
  } catch {
    // ignore storage errors
  }
  refresh();
});

function authHeaders(): Record<string, string> {
  const headers: Record<string, string> = { Accept: "application/vnd.github+json" };
  const value = token.value.trim();
  if (value) headers.Authorization = `Bearer ${value}`;
  return headers;
}

async function refresh() {
  try {
    const res = await fetch(`${API_RUNS}&t=${Date.now()}`, { headers: authHeaders() });
    if (!res.ok) throw new Error(`GitHub API ${res.status}`);
    const data = await res.json();
    run.value = data.workflow_runs?.[0] ?? null;
    error.value = "";
  } catch (e: any) {
    error.value = `读取状态失败：${e?.message ?? e}（可能是 GitHub API 匿名限流；可点「打开 Actions 页面」直接查看）`;
  }
}

function saveToken() {
  try {
    localStorage.setItem(TOKEN_KEY, token.value.trim());
  } catch {
    // ignore storage errors
  }
  message.value = token.value.trim()
    ? "Token 已保存在本机浏览器；只会用于向 GitHub API 发起请求。"
    : "已清空 Token。";
  refresh();
}

function clearPoll() {
  if (pollTimer) {
    window.clearTimeout(pollTimer);
    pollTimer = undefined;
  }
}

async function runWorkflow() {
  error.value = "";
  message.value = "";
  if (!token.value.trim()) {
    window.open(ACTIONS_URL, "_blank", "noopener");
    return;
  }

  loading.value = true;
  message.value = "已请求 GitHub Actions 运行验证，等待进入队列…";

  try {
    const res = await fetch(API_DISPATCH, {
      method: "POST",
      headers: { ...authHeaders(), "Content-Type": "application/json" },
      body: JSON.stringify({ ref: "main" })
    });
    if (res.status !== 204) {
      const text = await res.text();
      throw new Error(`HTTP ${res.status} ${text.slice(0, 140)}`);
    }
    startPolling();
  } catch (e: any) {
    loading.value = false;
    message.value = "";
    error.value = `触发失败：${e?.message ?? e}（Token 需要该仓库的 Actions 读写权限）`;
  }
}

function startPolling() {
  clearPoll();
  let ticks = 0;
  const tick = async () => {
    ticks++;
    await refresh();
    const status = run.value?.status;
    if (status === "completed" || ticks >= 40) {
      loading.value = false;
      message.value =
        status === "completed" ? "验证完成，结果见下方。" : "运行时间较长，可稍后点「刷新状态」或直接打开 Actions 页面查看。";
      return;
    }
    message.value = status === "in_progress" ? "GitHub Actions 正在运行 forge test…" : "排队中…";
    pollTimer = window.setTimeout(tick, 5000);
  };
  pollTimer = window.setTimeout(tick, 4000);
}

const statusLabel = computed(() => {
  const status = run.value?.status;
  if (!status) return "暂无运行记录";
  if (status === "completed") {
    const conclusion = run.value?.conclusion;
    if (conclusion === "success") return "✅ 全部通过";
    if (conclusion === "failure") return "❌ 有测试/构建失败";
    if (conclusion === "cancelled") return "已取消";
    if (conclusion === "skipped") return "已跳过";
    return `已结束（${conclusion ?? "未知结果"}）`;
  }
  if (status === "in_progress") return "⏳ 运行中";
  if (status === "queued") return "⏳ 排队中";
  return status;
});

const statusClass = computed(() => {
  const status = run.value?.status;
  if (!status) return "is-idle";
  if (status !== "completed") return "is-running";
  return run.value?.conclusion === "success" ? "is-success" : "is-failure";
});

function formatTime(value?: string) {
  if (!value) return "—";
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? value : date.toLocaleString();
}
</script>

<template>
  <div class="lab-verify">
    <div class="lab-verify__actions">
      <button class="lab-verify__run" :disabled="loading" @click="runWorkflow">
        {{ loading ? "运行中…" : "▶ 运行验证（forge build + forge test）" }}
      </button>
      <button class="lab-verify__ghost" @click="refresh">刷新状态</button>
      <a class="lab-verify__link" :href="ACTIONS_URL" target="_blank" rel="noopener">打开 Actions 页面</a>
    </div>

    <div class="lab-verify__token">
      <label for="lab-verify-token">GitHub Token（可选，用于在页面内一键触发；不填则按钮会打开 Actions 页面手动点 Run workflow）</label>
      <div class="lab-verify__token-row">
        <input
          id="lab-verify-token"
          v-model="token"
          type="password"
          autocomplete="off"
          placeholder="github_pat_... 或 ghp_..."
          @change="saveToken"
        />
        <button class="lab-verify__ghost" @click="saveToken">保存到本机</button>
      </div>
      <p class="lab-verify__hint">
        建议用 fine-grained PAT，只授予本仓库的 <code>Actions: Read and write</code> 权限；Token 只保存在你的浏览器
        localStorage，请求只发往 <code>api.github.com</code>。不填 Token 时「运行验证」会打开发布在 GitHub 的 Actions
        页面（登录后点 <em>Run workflow</em>）。
      </p>
    </div>

    <div class="lab-verify__status" :class="statusClass">
      <div class="lab-verify__status-main">
        <strong>{{ statusLabel }}</strong>
        <span v-if="run"> · Run #{{ run.run_number }} · 更新于 {{ formatTime(run.updated_at) }}</span>
        <span v-else> · 还没有运行记录</span>
      </div>
      <div v-if="run" class="lab-verify__status-links">
        <a :href="run.html_url" target="_blank" rel="noopener">查看日志与详情 ↗</a>
      </div>
    </div>

    <p v-if="message" class="lab-verify__message">{{ message }}</p>
    <p v-if="error" class="lab-verify__error">{{ error }}</p>
  </div>
</template>

<style scoped>
.lab-verify {
  border: 1px solid var(--vp-c-divider);
  border-radius: 12px;
  padding: 16px 18px;
  margin: 16px 0 24px;
  background: var(--vp-c-bg-soft);
}
.lab-verify__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  align-items: center;
}
.lab-verify__run {
  background: var(--vp-c-brand-1);
  color: #fff;
  border: none;
  border-radius: 8px;
  padding: 8px 14px;
  font-weight: 600;
  cursor: pointer;
}
.lab-verify__run:disabled {
  opacity: 0.6;
  cursor: wait;
}
.lab-verify__ghost {
  border: 1px solid var(--vp-c-divider);
  background: transparent;
  color: var(--vp-c-text-1);
  border-radius: 8px;
  padding: 8px 12px;
  cursor: pointer;
}
.lab-verify__link {
  font-size: 14px;
}
.lab-verify__token {
  margin-top: 12px;
}
.lab-verify__token label {
  display: block;
  font-size: 14px;
  margin-bottom: 6px;
}
.lab-verify__token-row {
  display: flex;
  gap: 8px;
}
.lab-verify__token-row input {
  flex: 1;
  min-width: 0;
  border: 1px solid var(--vp-c-divider);
  border-radius: 8px;
  padding: 7px 10px;
  background: var(--vp-c-bg);
  color: var(--vp-c-text-1);
}
.lab-verify__hint {
  font-size: 12px;
  color: var(--vp-c-text-2);
  margin-top: 6px;
}
.lab-verify__status {
  margin-top: 14px;
  padding: 10px 12px;
  border-radius: 8px;
  border: 1px solid var(--vp-c-divider);
  font-size: 14px;
}
.lab-verify__status.is-success {
  border-color: #22c55e;
}
.lab-verify__status.is-failure {
  border-color: #ef4444;
}
.lab-verify__status.is-running {
  border-color: #f59e0b;
}
.lab-verify__status-links {
  margin-top: 4px;
  font-size: 13px;
}
.lab-verify__message {
  margin-top: 8px;
  font-size: 13px;
  color: var(--vp-c-text-2);
}
.lab-verify__error {
  margin-top: 8px;
  font-size: 13px;
  color: #ef4444;
}
</style>
