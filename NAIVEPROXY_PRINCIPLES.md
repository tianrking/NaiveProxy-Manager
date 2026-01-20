# NaiveProxy 技術原理白皮書 (Technical Principles)

## 1. 核心設計理念 (Core Philosophy)

NaiveProxy 的核心理念是：**如果無法隱藏流量，那就讓流量看起來和正常流量一模一樣。**

傳統的代理工具（如 Shadowsocks, VMess）使用自定義協議，雖然加密了內容，但其流量特徵（包長度、握手時序、TLS 指紋）容易被識別。NaiveProxy 選擇了一條不同的路：直接使用 Chrome 瀏覽器的網絡棧（Chromium Network Stack）來發送流量，使其在已知的各類指紋特徵上與標準 Chrome 瀏覽器完全一致。

### 1.1 Chrome 網絡棧復用
NaiveProxy 本質上是 **Chromium 的一個定製化構建**。
*   **真實的 TLS 指紋**：直接調用 Chromium 的 `net` 庫，TLS Client Hello 中的 Cipher Suites、Extensions、JA3 指紋與 Chrome 瀏覽器完全相同且自動跟隨版本更新。
*   **完整的 HTTP/2 支持**：利用 Chromium 強大的 HTTP 協議棧，原生支持多路複用（Multiplexing）、流量控制（Flow Control）和頭部壓縮（HPACK）。

---

## 2. 抗主動探測機制 (Anti-Active Probing)

“主動探測”是指防火牆偽裝成客戶端向可疑服務器發送請求，看服務器是否響應代理協議。NaiveProxy 採用 **"Application Fronting" (應用前置)** 架構來防禦此類攻擊。

### 防禦邏輯：
*   **隱藏在正常網站後**：服務器端部署標準的反向代理（本項目使用 Caddy）。
*   **分流策略**：
    *   **有憑證**：如果請求帶有正確的 Proxy 認證頭部（HTTP Basic Auth），Caddy 將流量轉發給 `forward_proxy` 處理。
    *   **無憑證（探測）**：如果請求沒有認證頭部，Caddy 將其視為普通的網頁訪問，返回一個正常的 `index.html` 頁面。

**結果**：探測者看到的永遠只是一個普通的靜態網站。

---

## 3. 流量特徵消除 (Traffic Obfuscation)

即使使用了標準 TLS，加密流量的**包長度（Packet Length）**分佈仍然可能洩露信息。NaiveProxy 引入了填充機制。

### 3.1 流量填充協議 (Padding Protocol)
*   **握手填充**：對於雙向流的前 **8 個數據包**，啟用填充模式，覆蓋 TLS 握手等特徵明顯的交互。填充長度為 0-255 字節的隨機數。
*   **協議協商**：通過 HTTP 頭部 `padding: 1` 確認雙方支持填充。

### 3.2 特殊幀偽裝
*   **RST_STREAM 偽裝**：在 RST_STREAM 前面偽造一個 PADDING 幀，使其看起來像是一個正常的 HEADERS 幀。
*   **HEADERS 幀填充**：在 HTTP HEADERS 中插入隨機長度的廢棄頭部（Padding Header），打亂請求長度特徵。

---

## 4. 全鏈路架構圖 (Architecture)

```mermaid
graph TD
    User[用戶瀏覽器 (Chrome/Edge)] --"1. HTTP/SOCKS5 請求"--> LocalClient[本地 NaiveProxy 客戶端]
    
    subgraph "互聯網 (加密隧道)"
        LocalClient --"2. HTTPS (HTTP/2) 流量"--> CloudServer[境外 VPS 服務器]
    end
    
    subgraph "服務器端 (Caddy + ForwardProxy)"
        CloudServer --"3. 接收請求"--> Frontend[Caddy 前端]
        Frontend --"4a. 認證失敗 / 探測"--> FakeSite[偽裝網站 (index.html)]
        Frontend --"4b. 認證成功"--> Backend[ForwardProxy 插件]
    end
    
    Backend --"5. 訪問目標"--> TargetWebsite[目標網站 (Google/YouTube)]
```

---

## 5. 實現細節 (Implementation)

*   **代碼庫**：Chromium 源碼樹的補丁集（Patchset）。
*   **關鍵路徑**：`src/net/tools/naive/` 包含核心邏輯。
*   **構建系統**：使用 Google GN (Generate Ninja)，裁剪了 UI 和 V8 引擎，只保留 `net` 組件以減小體積。
*   **安全性**：完全繼承 Chromium 的證書驗證機制（CT 檢查, OCSP Stapling），具備瀏覽器級別的安全性。
