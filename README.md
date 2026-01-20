# NaiveProxy 一鍵安裝與管理腳本 (NaiveProxy Manager)

NaiveProxy 服務端自動化部署與管理工具。集成 Go 環境配置、Caddy 編譯及服務管理功能，旨在簡化部署流程。

## 🌟 核心功能

*   **極速一鍵部署**：自動化處理 Go 環境配置、Caddy 編譯 (xcaddy) 及 Systemd 服務配置。
*   **推薦系統支持**：完美支持 **Ubuntu 20.04+ (強烈推薦)**，同時兼容 Debian 10+ 與 CentOS 7+。
*   **智能端口管理**：自動檢測並解決 80 / 443 端口衝突（自動處理 Docker、Nginx、殭屍進程佔用）。
*   **中國網絡優化**：內置國內加速鏡像源 (goproxy.cn)，確保在國內服務器上也能飛速安裝。
*   **移動端友好**：部署完成後直接在終端生成 **二維碼 (QR Code)**，Shadowrocket / NekoBox 掃碼即連。
*   **全架構支持**：自動識別並適配 `amd64` (x86_64) 與 `arm64` (aarch64) 架構。

## 📋 環境要求 (Prerequisites)

*   **操作系統**：推薦使用 **Ubuntu 20.04 LTS** 或更高版本（兼容性最佳，社區支持最完善）。
*   **權限**：需要 `root` 用戶或 `sudo` 權限。
*   **域名**：一個已經解析到您 VPS IP 的域名。

## � 快速開始 (Quick Start)

### 方式一：Shell 腳本 (推薦)

一行命令即可完成安裝與運行：

```bash
curl -sL https://raw.githubusercontent.com/tianrking/NaiveProxy-Manager/main/naiveproxy_manager.sh | sudo bash
```

### 方式二：Python 腳本

如果您偏好使用 Python：

```bash
curl -sL https://raw.githubusercontent.com/tianrking/NaiveProxy-Manager/main/naiveproxy_manager.py | sudo python3
```

## 🎮 使用指南 (Usage)

腳本支持交互式菜單，也支持命令行參數，方便高階用戶快速操作。

| 命令 | 功能描述 |
| :--- | :--- |
| `./naiveproxy_manager.sh` | **進入交互式主菜單** |
| `./naiveproxy_manager.sh install` | 安裝或更新 NaiveProxy |
| `./naiveproxy_manager.sh start` | 啟動服務 |
| `./naiveproxy_manager.sh stop` | 停止服務 |
| `./naiveproxy_manager.sh restart` | 重啟服務 |
| `./naiveproxy_manager.sh status` | 查看運行狀態 |
| `./naiveproxy_manager.sh log` | 查看最近日誌 (排錯用) |
| `./naiveproxy_manager.sh qr` | **重新顯示配置信息與二維碼** |
| `./naiveproxy_manager.sh uninstall` | 徹底卸載並清理殘留 |

## 📱 客戶端配置

安裝完成後，屏幕會顯示 **QUIC 協議** 的連接二維碼。

*   **iOS (Shadowrocket)**: 確保協議選擇 **HTTP2** 或 **Naive**，掃碼即可。
*   **Android (NekoBox)**: 直接掃碼導入。
*   **PC / Mac**: 請參考項目中的 `CLIENT_GUIDE.md` 獲取詳細圖文教程。

## ⚠️ 常見問題 (FAQ)

**Q: 為什麼推薦 Ubuntu？**
A: Ubuntu 擁有最廣泛的軟件包支持和穩定的內核更新，且對 Systemd 的支持最為標準，能確保服務長期穩定運行。

**Q: 安裝時提示 "Bind: address already in use"？**
A: 這是端口被佔用了。本腳本會嘗試自動殺死佔用進程。如果依然失敗，請手動運行 `./naiveproxy_manager.sh stop` 停止舊服務。

**Q: 證書申請失敗？**
A: 請確保您的域名 DNS 已經正確解析到了服務器 IP，並且防火牆開放了 80/443 端口。

## 🧠 技術原理與常見問題 (Core Concepts)

### 1. 為什麼必須佔用 80 和 443 端口？
NaiveProxy 的核心是**「極致偽裝」**。它將自己偽裝成一個標準的 HTTPS 網站服務器：
*   **443 端口 (HTTPS)**：這是所有加密網頁流量的標準端口。只有使用 443，您的代理流量在防火牆眼裡才像是在訪問普通的 Google 或淘寶，從而避免被懷疑和封鎖。
*   **80 端口 (HTTP)**：主要用於自動申請和更新 Let's Encrypt 證書（HTTP-01 驗證），同時將誤訪問的 HTTP 請求自動跳轉到安全的 HTTPS。

### 2. 關於協議選擇：為什麼選擇 HTTP/2？
本腳本默認配置服務端使用 **HTTP/2 (HTTPS)** 協議，這也是 NaiveProxy 的核心優勢所在。

*   **極致偽裝 (Stealth)**：
    *   **原理**：利用 TCP 多路複用 (Multiplexing) 技術，將代理流量隱藏在標準的 HTTPS 連接中。
    *   **優勢**：在防火牆眼裡，您的流量看起來就像是在訪問正常的網站（如 Google 或 淘寶）。現代瀏覽器默認都使用 HTTP/2，因此這種偽裝的隱蔽性最高，最難被識別和封鎖。
*   **Shadowrocket 設置**：
    *   這就是為什麼在客戶端配置時，我們必須選擇 **`HTTP2`** 類型而不是普通的 HTTPS 或其他協議。

**總結**：使用 HTTP/2 能確保您獲得最穩定、最安全、最像正常用戶的上網體驗。


## 📚 深度閱讀 (Deep Dive)

如果您對 NaiveProxy 的底層原理感興趣（例如它是如何復用 Chrome 網絡棧來實現極致偽裝的），請閱讀本項目附帶的深度分析文檔：

*   **[NAIVEPROXY_PRINCIPLES.md](NAIVEPROXY_PRINCIPLES.md)**：詳細解析了 NaiveProxy 的架構、抗探測機制以及為什麼 HTTP/2 是隱藏流量的最佳選擇。

## 🙌 致謝 (Credits)

本項目的誕生離不開以下偉大的開源項目：

*   **[klzgrad/naiveproxy](https://github.com/klzgrad/naiveproxy)**: 
*   **[SagerNet/naiveproxy](https://github.com/SagerNet/naiveproxy)**: 

## 🔗 相關項目 (Related)

*   **[AnyTLS-Go-Script](https://github.com/tianrking/AnyTLS-Go-Script)**: AnyTLS-Go 部署腳本，

## ⚖️ 免責聲明

本腳本僅供技術研究與學習交流使用。請勿用於任何非法用途。用戶在使用本腳本建立連接時，應自行承擔風險並遵守當地法律法規。
