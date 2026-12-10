/// 内置零依赖 Pi 联网搜索扩展脚本源码。
///
/// 在 [PiRuntimeService.start] 启动 `pi --mode rpc` 时自动写入应用支持目录
/// `pi-agent/extensions/dontchat_web_search.js`，并通过 `-e` 加载。
/// 所有 API Key 均通过子进程环境变量传入，不落盘明文密钥。
const String kDontChatWebSearchExtensionSource = r'''
// DontChat 内置联网搜索 Pi 扩展（零外部依赖，依赖 Bun 内置 fetch）
// 环境变量：
//   DONTCHAT_WEB_SEARCH_PROVIDER : duckduckgo | tavily | brave | serper | searxng
//   DONTCHAT_WEB_SEARCH_API_KEY  : 对应搜索引擎 API Key（仅需 Key 引擎使用）
//   DONTCHAT_WEB_SEARCH_BASE_URL : SearXNG 自建地址

const DEFAULT_TIMEOUT_MS = 15000;
const MAX_FETCH_CHARS = 12000;
const USER_AGENT =
  "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

function clampInt(value, min, max, fallback) {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(min, Math.min(max, Math.round(n)));
}

function decodeHtmlEntities(text) {
  return String(text || "")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&#x27;/gi, "'")
    .replace(/&nbsp;/g, " ")
    .replace(/&#(\d+);/g, (_, dec) => {
      const code = Number(dec);
      return Number.isFinite(code) ? String.fromCharCode(code) : "";
    });
}

function stripHtmlTags(html) {
  return decodeHtmlEntities(
    String(html || "")
      .replace(/<script[\s\S]*?<\/script>/gi, " ")
      .replace(/<style[\s\S]*?<\/style>/gi, " ")
      .replace(/<noscript[\s\S]*?<\/noscript>/gi, " ")
      .replace(/<svg[\s\S]*?<\/svg>/gi, " ")
      .replace(/<\/(p|div|li|h1|h2|h3|h4|h5|h6|tr|br|article|section)>/gi, "\n")
      .replace(/<br\s*\/?>/gi, "\n")
      .replace(/<[^>]+>/g, " ")
  )
    .replace(/[ \t]+\n/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .replace(/[ \t]{2,}/g, " ")
    .trim();
}

function normalizeDuckDuckGoUrl(rawHref) {
  const href = decodeHtmlEntities(rawHref || "").trim();
  if (!href) return "";
  try {
    const full = href.startsWith("//")
      ? `https:${href}`
      : href.startsWith("/")
      ? `https://duckduckgo.com${href}`
      : href;
    const parsed = new URL(full);
    const uddg = parsed.searchParams.get("uddg");
    if (uddg) return uddg;
    return full;
  } catch {
    return href;
  }
}

async function fetchWithTimeout(url, options = {}, outerSignal) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), DEFAULT_TIMEOUT_MS);
  const onOuterAbort = () => controller.abort();
  if (outerSignal) {
    if (outerSignal.aborted) {
      clearTimeout(timer);
      throw new Error("请求已取消");
    }
    outerSignal.addEventListener("abort", onOuterAbort, { once: true });
  }
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } finally {
    clearTimeout(timer);
    if (outerSignal) {
      outerSignal.removeEventListener("abort", onOuterAbort);
    }
  }
}

// 免 Key 引擎：DuckDuckGo HTML 轻解析，失败时补充 Instant Answer
async function searchDuckDuckGo(query, maxResults, signal) {
  const endpoint = `https://html.duckduckgo.com/html/?q=${encodeURIComponent(query)}`;
  const res = await fetchWithTimeout(
    endpoint,
    {
      method: "GET",
      headers: {
        "User-Agent": USER_AGENT,
        Accept: "text/html,application/xhtml+xml",
        "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
      },
    },
    signal
  );

  if (!res.ok) {
    throw new Error(`DuckDuckGo HTTP ${res.status}`);
  }
  const html = await res.text();
  const results = [];

  // 解析主结果块中的标题链接与摘要
  const blockRegex = /<div[^>]*class="[^"]*result__body[^"]*"[^>]*>([\s\S]*?)<\/div>\s*<\/div>/gi;
  let match;
  while ((match = blockRegex.exec(html)) !== null && results.length < maxResults) {
    const block = match[1];
    const linkMatch = block.match(
      /<a[^>]*class="[^"]*result__a[^"]*"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/i
    );
    if (!linkMatch) continue;
    const url = normalizeDuckDuckGoUrl(linkMatch[1]);
    const title = stripHtmlTags(linkMatch[2]);
    if (!url || !title) continue;
    const snippetMatch = block.match(
      /<a[^>]*class="[^"]*result__snippet[^"]*"[^>]*>([\s\S]*?)<\/a>|<div[^>]*class="[^"]*result__snippet[^"]*"[^>]*>([\s\S]*?)<\/div>/i
    );
    const snippet = snippetMatch
      ? stripHtmlTags(snippetMatch[1] || snippetMatch[2] || "")
      : "";
    results.push({ title, url, snippet });
  }

  // 若 HTML 结构变化未命中主块，尝试直接提取 result__a 链接
  if (results.length === 0) {
    const linkOnlyRegex =
      /<a[^>]*class="[^"]*result__a[^"]*"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/gi;
    while ((match = linkOnlyRegex.exec(html)) !== null && results.length < maxResults) {
      const url = normalizeDuckDuckGoUrl(match[1]);
      const title = stripHtmlTags(match[2]);
      if (url && title) {
        results.push({ title, url, snippet: "" });
      }
    }
  }

  return results;
}

async function searchTavily(query, maxResults, apiKey, signal) {
  const res = await fetchWithTimeout(
    "https://api.tavily.com/search",
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        api_key: apiKey,
        query,
        max_results: maxResults,
        search_depth: "basic",
        include_answer: false,
      }),
    },
    signal
  );
  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`Tavily HTTP ${res.status}: ${errText.slice(0, 200)}`);
  }
  const data = await res.json();
  const items = Array.isArray(data?.results) ? data.results : [];
  return items.slice(0, maxResults).map((item) => ({
    title: String(item.title || "").trim(),
    url: String(item.url || "").trim(),
    snippet: String(item.content || "").trim(),
  }));
}

async function searchBrave(query, maxResults, apiKey, signal) {
  const url = `https://api.search.brave.com/res/v1/web/search?q=${encodeURIComponent(
    query
  )}&count=${maxResults}`;
  const res = await fetchWithTimeout(
    url,
    {
      method: "GET",
      headers: {
        Accept: "application/json",
        "X-Subscription-Token": apiKey,
      },
    },
    signal
  );
  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`Brave HTTP ${res.status}: ${errText.slice(0, 200)}`);
  }
  const data = await res.json();
  const items = Array.isArray(data?.web?.results) ? data.web.results : [];
  return items.slice(0, maxResults).map((item) => ({
    title: String(item.title || "").trim(),
    url: String(item.url || "").trim(),
    snippet: String(item.description || "").trim(),
  }));
}

async function searchSerper(query, maxResults, apiKey, signal) {
  const res = await fetchWithTimeout(
    "https://google.serper.dev/search",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-API-KEY": apiKey,
      },
      body: JSON.stringify({ q: query, num: maxResults }),
    },
    signal
  );
  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`Serper HTTP ${res.status}: ${errText.slice(0, 200)}`);
  }
  const data = await res.json();
  const items = Array.isArray(data?.organic) ? data.organic : [];
  return items.slice(0, maxResults).map((item) => ({
    title: String(item.title || "").trim(),
    url: String(item.link || "").trim(),
    snippet: String(item.snippet || "").trim(),
  }));
}

async function searchSearxng(query, maxResults, baseUrl, signal) {
  const normalizedBase = String(baseUrl || "").replace(/\/+$/, "");
  if (!normalizedBase) throw new Error("未配置 SearXNG Base URL");
  const url = `${normalizedBase}/search?q=${encodeURIComponent(query)}&format=json`;
  const res = await fetchWithTimeout(
    url,
    {
      method: "GET",
      headers: { Accept: "application/json", "User-Agent": USER_AGENT },
    },
    signal
  );
  if (!res.ok) {
    const errText = await res.text().catch(() => "");
    throw new Error(`SearXNG HTTP ${res.status}: ${errText.slice(0, 200)}`);
  }
  const data = await res.json();
  const items = Array.isArray(data?.results) ? data.results : [];
  return items.slice(0, maxResults).map((item) => ({
    title: String(item.title || "").trim(),
    url: String(item.url || "").trim(),
    snippet: String(item.content || "").trim(),
  }));
}

async function runSearch(query, maxResults, signal) {
  const provider = (process.env.DONTCHAT_WEB_SEARCH_PROVIDER || "duckduckgo")
    .trim()
    .toLowerCase();
  const apiKey = (process.env.DONTCHAT_WEB_SEARCH_API_KEY || "").trim();
  const baseUrl = (process.env.DONTCHAT_WEB_SEARCH_BASE_URL || "").trim();

  let usedProvider = provider;
  let fallbackNote = "";
  let results = [];

  try {
    if (provider === "tavily" && apiKey) {
      results = await searchTavily(query, maxResults, apiKey, signal);
    } else if (provider === "brave" && apiKey) {
      results = await searchBrave(query, maxResults, apiKey, signal);
    } else if (provider === "serper" && apiKey) {
      results = await searchSerper(query, maxResults, apiKey, signal);
    } else if (provider === "searxng" && baseUrl) {
      results = await searchSearxng(query, maxResults, baseUrl, signal);
    } else {
      usedProvider = "duckduckgo";
      results = await searchDuckDuckGo(query, maxResults, signal);
    }
  } catch (primaryErr) {
    if (provider !== "duckduckgo") {
      // 配置的外部引擎失败时，自动回落到免 Key 检索，保障可用性
      fallbackNote = `（${provider} 调用失败：${primaryErr.message}，已自动回落至 DuckDuckGo）`;
      usedProvider = "duckduckgo";
      results = await searchDuckDuckGo(query, maxResults, signal);
    } else {
      throw primaryErr;
    }
  }

  return { usedProvider, fallbackNote, results };
}

function formatSearchOutput(query, usedProvider, fallbackNote, results) {
  if (!results || results.length === 0) {
    return `未搜索到与「${query}」相关的结果（引擎：${usedProvider}）${fallbackNote}。请尝试更换更简洁的关键词。`;
  }
  const lines = [
    `搜索关键词：${query}`,
    `搜索引擎：${usedProvider}${fallbackNote}`,
    `共返回 ${results.length} 条结果：`,
    "",
  ];
  results.forEach((item, idx) => {
    lines.push(`${idx + 1}. ${item.title || "(无标题)"}`);
    if (item.url) lines.push(`   URL: ${item.url}`);
    if (item.snippet) lines.push(`   摘要: ${item.snippet}`);
  });
  return lines.join("\n");
}

export default function registerDontChatWebSearch(pi) {
  pi.registerTool({
    name: "web_search",
    label: "联网搜索",
    description:
      "Search the web for up-to-date information, news, documentation, or facts. Use concise search queries and cite source URLs in your final answer.",
    promptSnippet: "Search the web for real-time information and documentation",
    promptGuidelines: [
      "When the user asks about recent events, live data, or unfamiliar libraries/APIs, use web_search before answering.",
      "Prefer concise keywords; include source links when citing search results.",
    ],
    parameters: {
      type: "object",
      properties: {
        query: {
          type: "string",
          description: "Search query keywords.",
        },
        max_results: {
          type: "integer",
          description: "Maximum number of results to return (1-10, default 5).",
          minimum: 1,
          maximum: 10,
        },
      },
      required: ["query"],
    },
    execute: async (_toolCallId, params, signal) => {
      const query = String(params?.query || "").trim();
      if (!query) {
        return {
          content: [{ type: "text", text: "搜索关键词不能为空。" }],
          isError: true,
        };
      }
      const maxResults = clampInt(params?.max_results, 1, 10, 5);
      const { usedProvider, fallbackNote, results } = await runSearch(
        query,
        maxResults,
        signal
      );
      return {
        content: [
          {
            type: "text",
            text: formatSearchOutput(query, usedProvider, fallbackNote, results),
          },
        ],
        details: { provider: usedProvider, count: results.length },
      };
    },
  });

  pi.registerTool({
    name: "web_fetch",
    label: "抓取网页",
    description:
      "Fetch and extract readable plain text from a specific HTTP/HTTPS webpage URL (e.g. a result returned by web_search).",
    promptSnippet: "Fetch readable text content from a webpage URL",
    parameters: {
      type: "object",
      properties: {
        url: {
          type: "string",
          description: "The HTTP or HTTPS URL to fetch.",
        },
        max_chars: {
          type: "integer",
          description: "Maximum text length to return (default 8000, max 12000).",
          minimum: 500,
          maximum: 12000,
        },
      },
      required: ["url"],
    },
    execute: async (_toolCallId, params, signal) => {
      const rawUrl = String(params?.url || "").trim();
      if (!/^https?:\/\//i.test(rawUrl)) {
        return {
          content: [{ type: "text", text: "仅支持 http:// 或 https:// 协议的网页链接。" }],
          isError: true,
        };
      }
      const maxChars = clampInt(params?.max_chars, 500, MAX_FETCH_CHARS, 8000);
      const res = await fetchWithTimeout(
        rawUrl,
        {
          method: "GET",
          headers: {
            "User-Agent": USER_AGENT,
            Accept: "text/html,application/xhtml+xml,text/plain,application/json",
            "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
          },
          redirect: "follow",
        },
        signal
      );
      if (!res.ok) {
        return {
          content: [{ type: "text", text: `抓取网页失败：HTTP ${res.status} (${rawUrl})` }],
          isError: true,
        };
      }
      const contentType = (res.headers.get("content-type") || "").toLowerCase();
      const rawBody = await res.text();
      const text = contentType.includes("html") ? stripHtmlTags(rawBody) : rawBody.trim();
      const truncated =
        text.length > maxChars
          ? `${text.slice(0, maxChars)}\n\n...[内容过长，已截断，原长 ${text.length} 字符]`
          : text;
      return {
        content: [
          {
            type: "text",
            text: `URL: ${rawUrl}\n\n${truncated || "(页面未提取到有效文本)"}`,
          },
        ],
        details: { url: rawUrl, length: text.length },
      };
    },
  });
}
''';
