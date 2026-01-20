# NaiveProxy 客戶端配置指南

本指南將幫助您配置各個平臺的客戶端，連接到您剛剛搭建的 NaiveProxy 服務器。

## 1. iOS: Shadowrocket (小火箭) - 強烈推薦

Shadowrocket 對 NaiveProxy 的支持非常完善。

1.  **掃碼添加 (推薦)**：
    *   在服務器上運行 `./naiveproxy_manager.sh qr` 顯示二維碼。
    *   打開 Shadowrocket，點擊左上角掃瞄圖標，掃瞄屏幕上的二維碼。
    *   **注意**：如果掃碼後類型顯示不正確，請手動將類型修改為 **`HTTP2`**。

2.  **手動配置**：
    *   **類型 (Type)**: `HTTP2` (或新版中的 `Naive`)，**切勿選擇 HTTPS**。
    *   **地址 (Address)**: 您的域名 (例如 `example.com`)
    *   **端口 (Port)**: `443`
    *   **用戶 (User)**: 安裝時設置的用戶名
    *   **密碼 (Password)**: 安裝時設置的密碼
    *   **TLS**: `開啟 (Enable)`
    *   **允許不安全 (Allow Insecure)**: `關閉` (因為我們使用的是正規 Let's Encrypt 證書)

## 2. Android: NekoBox / SagerNet

1.  **掃碼添加**：
    *   與 iOS 類似，直接掃瞄腳本生成的二維碼。

2.  **手動配置**：
    *   新建配置，類型選擇 `Naive`。
    *   服務器：填寫域名。
    *   端口：`443`。
    *   用戶名/密碼：填寫您的賬號。
    *   服務器名稱 (SNI)：填寫域名。
    *   網絡協議：選擇 `HTTPS` 或保持默認。

## 3. PC / Mac (桌面端)

桌面端通常使用官方的 `naive` 命令行客戶端。

1.  **下載客戶端**：
    *   前往 [NaiveProxy GitHub Releases](https://github.com/klzgrad/naiveproxy/releases) 下載對應系統的版本。

2.  **創建配置文件 (`config.json`)**：
    在 `naive` 程序同級目錄下創建 `config.json`，內容如下：

    ```json
    {
      "listen": "socks://127.0.0.1:1080",
      "proxy": "https://用戶名:密碼@您的域名.com",
      "log": ""
    }
    ```

3.  **運行程序**：
    *   **Windows**: 雙擊 `naive.exe` (會彈出一個黑框，不要關閉)。
    *   **Mac/Linux**: 在終端運行 `./naive config.json`。

4.  **配置瀏覽器/系統代理**：
    *   此時您的電腦本地 `127.0.0.1:1080` 已經開啟了一個 SOCKS5 代理。
    *   推薦在 Chrome 中安裝 **SwitchyOmega** 插件，新建一個情景模式，選擇 `SOCKS5`，地址 `127.0.0.1`，端口 `1080`。

## 🚀 這就是為什麼要選 HTTP/2

*   **極致穩定 (Stability)**：
    *   HTTP/2 是現代互聯網的基石。使用它，您的流量在運營商看來就是最普通的網頁瀏覽。
*   **拒絕被 Q (Anti-QoS)**：
    *   相比於基於 UDP 的 QUIC 容易被運營商針對性限速，基於 TCP 的 HTTP/2 享受著和正常商業網站一樣的網絡優先級，速度更穩定。
