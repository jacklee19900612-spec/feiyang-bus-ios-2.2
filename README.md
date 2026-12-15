# 飛揚隨行（iOS 原生 app）

SwiftUI 原生 app，無第三方依賴，功能同 Android 版 v1.7 一致：
左右分欄（左約 52% 建築物相背景＋時間／屯門氣溫／假期倒數／日期，
右約 48% 白色到站板）、雙向巴士實時到站（九巴／城巴／龍運 A33·NA52／
港鐵巴士 K51）、左欄背景按時間同天氣變陽光／陰天／落雨雨絲／夜景、
左欄底部往九龍（旺角）同往屯門（市中心）交通消息同估計行車時間。
主區約佔高度 86%，底部有兩條全寬走馬燈（各約佔高度 7%，自動由右至左連續捲動，唔使撳任何掣；v1.4 改用共用計時器加固捲動，內容更新唔會停低或跳返開頭）：
上面係「股市」條（左邊深藍色「股市」標籤、右邊「＋股票」掣），
下面係交通條（左邊紅色「交通」標籤），顯示香港電台交通消息
（時間＋消息，屯門／青山公路／屯門公路／大欖／小欖／荃灣／九龍相關排前），
兩條都由右至左連續捲動。
每 30 秒自動刷新巴士、每 2 分鐘刷新股市、每 3 分鐘刷新交通、
每 5 分鐘刷新交通走馬燈；交通消息去重、最新排先、最多 12 條，
失敗保留舊消息／舊報價，去背景暫停捲動同刷新。

## 股市走馬燈同自選股票（v1.3 新增）
- 顯示港股／美股**延遲報價**（唔係即時報價，休市時顯示上個交易日收市）：
  名稱、現價、升跌額同升跌百分比。**升紅跌綠**（香港慣例），平手白色；
  港股價錢前有 `HK$`、美股有 `US$`，指數無貨幣符號。
- 預設自選：恒生指數、騰訊控股 0700、阿里巴巴 9988、匯豐控股 0005、
  道瓊斯指數、納斯達克指數、Apple AAPL、NVIDIA NVDA。
- 撳「股市」標籤或者右邊「＋股票」掣，開「自選股票」管理頁：
  輸入號碼撳「加入」，app 會先驗證號碼有效先加入清單；
  清單逐行有「刪除」掣，亦可向左掃刪除。增刪即時保存，
  重開 app 唔會唔見；刪晒所有股票都唔會回復預設清單。
- 號碼格式：港股入號碼（如 `700` 或 `0700`，亦可入 `0700.HK`）、
  美股入代號（如 `AAPL`、`BRK.B`，亦可入 `AAPL.US`）；
  指數可入 `HSI`／`DJI`／`IXIC` 或者 `^HSI` 呢類代號。
  加入咗嘅股票已經喺清單會提示「已在自選清單」；
  搵唔到嘅號碼會提示「找不到此股票號碼，請檢查後再試」。
- 股市報價每 2 分鐘自動刷新，撳「⟳ 更新」亦會一齊刷新；
  個別股票攞唔到報價會保留舊值，全部失敗保留舊報價繼續捲。

## 喜愛路線同聲音提示（v1.6 新增，v1.7 改為提前 5 分鐘）
- 每條路線旁有心形喜愛掣（♡ 未喜愛／♥ 已喜愛紅色，喜愛行淺紅底＋左邊紅線），
  撳一下加入／取消，兩個方向分開儲存（UserDefaults），重開 app 保留。
- 已喜愛路線尚餘 5 分鐘到站時會播提示音＋
  廣東話語音「{路線}往{目的地}尚餘5分鐘到站」（AVSpeechSynthesizer zh-HK，
  無語音就只播提示音），同一班車只提示一次，下一班再提示，
  多條同時觸發排隊逐句播；同一班車到 1 分鐘唔會再播第二次。
  啱啱加入喜愛／開聲而該車已少過 5 分鐘，會即刻提示並講實際尚餘約幾多分鐘；
  5 分鐘內喜愛行會閃爍並標示尚餘分鐘。
- 左欄有「🔊 提示聲開／🔇 提示聲關」開關（預設開，會保存）；
  關聲時只閃爍標示。提示只喺 app 開啟（前台）時有效，
  去背景唔會播，唔使定位／推送權限。

- 最低 iOS 版本：**iOS 16.0**
- Bundle ID：`hk.muse.siusaubus`
- 顯示名：「飛揚隨行」，版本 1.7
- 只用 HTTPS 官方公開 API，唔收集個人資料，唔需要定位權限

## 冇 Mac？用 Windows 電腦裝（GitHub 雲端編譯 + Sideloadly）

冇 Mac 都裝到：項目內置 GitHub Actions workflow
（`.github/workflows/build-ipa.yml`），上載去你自己嘅 GitHub repository 後，
GitHub 嘅 macOS 伺服器會編譯出未簽名 IPA；再喺 Windows 用 Sideloadly
以你自己 Apple ID 簽名裝入 iPhone。完整圖文步驟、免費額度說明、
7 日續簽同常見錯誤排解，見同資料夾嘅 **`WINDOWS-安裝指南.md`**。

## 用 Xcode 裝入自己部 iPhone（免費 Apple 帳戶）

### 準備
- 一部 Mac，安裝最新版 **Xcode**（Mac App Store 免費下載）
- iPhone 系統 iOS 16 或以上，用 USB 線駁 Mac（第一次要用線，之後可 Wi-Fi）
- 一個 Apple 帳戶（Apple ID）就得，唔使俾錢

### 步驟
1. 解壓 `SiuSauBus-iOS.zip`，雙擊入面嘅 **`SiuSauBus.xcodeproj`** 用 Xcode 開啟。
2. 左邊檔案列表最頂揀藍色 **SiuSauBus** 項目 → 中間揀 **TARGETS → SiuSauBus**
   → 上面分頁揀 **Signing & Capabilities**。
3. 剔選 **Automatically manage signing**，**Team** 揀你自己個名
   （寫住「(Personal Team)」嗰個）。
   - 如果 Team 係空嘅：Xcode 選單 **Settings…（或 Preferences）→ Accounts**
     → 左下角 **＋** 登入你嘅 Apple 帳戶，返嚟再揀 Team。
4. 如果出現紅色錯誤話 **Bundle Identifier 已被使用／唔可以用**
   （`hk.muse.siusaubus` 撞咗其他人）：喺同一版面將 **Bundle Identifier**
   改成你自己獨有嘅名，例如 `hk.lee.siusaubus` 或者加啲數字
   `hk.muse.siusaubus123`，改完等 Xcode 自動處理簽名，紅字消失就得。
5. 用 USB 線駁 iPhone，iPhone 彈「信任呢部電腦？」揀**信任**並輸入密碼。
6. Xcode 頂部裝置選單（▶ 掣隔籬）揀你部 **iPhone**（唔好揀模擬器），
   再撳左上角 **▶ Run** 掣。
7. 第一次裝，iPhone 可能彈出要開啟**開發者模式**：
   iPhone **設定 → 私隱與保安 → 開發者模式** → 開啟 → 重新開機 →
   再確認開啟。然後返 Xcode 再撳一次 ▶ Run。
8. 裝好之後，iPhone 主畫面會有「飛揚隨行」圖示，撳開就用到。
   如果撳開彈出「不受信任的開發者」：
   iPhone **設定 → 一般 → VPN 與裝置管理** → 揀你嘅 Apple 帳戶 →
   **信任**，再開 app。

### 免費帳戶限制（重要）
- 用免費 Apple 帳戶自己簽名安裝，app **7 日後會到期**打唔開，
  要駁返 Mac 用 Xcode 再撳 ▶ Run 重裝一次（資料唔會唔見）。
- 每部 iPhone 最多同時裝 3 個呢類自己簽名嘅 app。
- 唔可以俾其他人下載安裝。

### 付費 Apple Developer Program（每年 US$99）分別
- 自己部機安裝有效期變成 **1 年**，唔使每星期重裝。
- 可以用 **TestFlight** 俾其他人用邀請連結安裝（每個版本有效 90 日），
  或者上架 App Store（要經 Apple 審核）。
- 如果你之後加入咗付費計劃，喺 Signing & Capabilities 揀返付費 Team
  再 Run 就得，唔使改程式碼。

## 常見錯誤排解
- **「Signing for SiuSauBus requires a development team」**
  → 未揀 Team，跟上面步驟 3 揀 Personal Team。
- **「Failed to register bundle identifier」／「already in use」**
  → Bundle ID 撞名，跟步驟 4 改一個獨有嘅。
- **Xcode 揀唔到部 iPhone／裝置顯示 Unavailable**
  → 換條原裝／可傳輸數據嘅 USB 線、解鎖 iPhone、撳「信任」；
  等 Xcode 頂部處理裝置完成（Preparing device）先再揀。
- **「Could not launch …」／開發者模式未開**
  → 跟步驟 7 開開發者模式並重開機。
- **裝咗但開唔到，話不受信任**
  → 跟步驟 8 喺「VPN 與裝置管理」信任你嘅帳戶。
- **7 日後 app 打唔開**
  → 免費帳戶到期，駁 Mac 用 Xcode 再 Run 一次就得。
- **app 入面冇巴士資料**
  → 檢查 iPhone 網絡；app 會保留舊資料並喺左欄底部提示，
  撳「⟳ 更新」手動刷新。深夜／非服務時間部分路線會顯示「暫無預計班次」，
  屬正常。

## 資料來源（官方公開 API）
- 九巴／龍運：`data.etabus.gov.hk` stop-eta（小秀上村／小秀村雙向站牌）
- 城巴：`rt.data.gov.hk` Citybus ETA（站 001899 往屯門／001892 往市區）
- 港鐵巴士 K51：`rt.data.gov.hk` MTR Bus getSchedule
- 天氣：香港天文台 rhrread（屯門氣溫、天氣圖示、雨量）
- 公眾假期：政府 1823 iCal
- 交通：運輸署 TDAS 行車時間 API＋特別交通消息（第二代）XML
- 交通走馬燈：香港電台交通消息官方頁 `programme.rthk.hk/channel/radio/trafficnews/index.php`（只用消息文字同時間）
- 股市：Yahoo Finance chart API（`query1.finance.yahoo.com`，備援 `query2.finance.yahoo.com`），延遲報價

預計時間僅供參考，請以巴士公司／運輸署公布為準；股市報價為延遲報價，
僅供參考，唔構成投資建議，請以交易所公布為準。
