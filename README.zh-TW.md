# 乖乖 Kuai Kuai TW（AWTRIX／Ulanzi TC002）

[English](README.md)

台灣科技業的傳統：機房、伺服器、網站主機旁邊擺一包**綠色乖乖**，機器就會乖乖的，不出 bug。這個 app 把乖乖放上 AWTRIX 終端（如 Ulanzi TC002，52×16）。

![實機畫面](assets/preview_device_1130b.png)

過期時（實機）：

![過期](assets/preview_device_expired_1130.png)

> 非官方粉絲作品，pixel art 參考乖乖造句包（奶油椰子）的包裝：紅色徽章、戴藍帽的小男孩、白色造句框。乖乖商標與角色屬原公司所有。

## 畫面

- **左邊**：綠色乖乖造句包（16×16，紅色徽章、藍帽小男孩、白色造句框），外框有淡淡的綠色「保佑光」在呼吸，偶爾眨眼，旁邊有小星星閃。
- **右上**：你的造句，例如「設備乖乖」「上線乖乖」。「乖」字一律是綠色；超過 4 個中文字會自動捲動，多句會輪播。
- **右下**：狀態列輪播
  - 心跳監視器＋`OK`
  - 已擋下幾隻 Bug（打叉的蟲＋`x3`＋灰色小字 `BUG`）
  - 有效期限倒數「剩 45 天」（30 天內變橘色）

## 互動

- **抓蟲**：每隔一段時間會有一隻紅色 Bug 從右邊爬進來，乖乖眼睛盯著牠，然後雷射眼把牠打成星星，計數加一。
- **拜拜**：按旋鈕（或中間鍵）→ 包裝跳兩下、放出金光，造句變金色，下面顯示「拜拜 +N」。
- **轉旋鈕**：手動切換造句。

## 過期就沒效

傳說乖乖過期就失效。在設定填上包裝上的有效期限，過了那天：

- 包裝變灰、小男孩皺眉
- 心跳變成一條平線，旁邊顯示紅色「過期」
- Bug 不會被擋，直接從乖乖身上爬過去，而且來得更頻繁
- 按旋鈕（或中間鍵）就**換新**：包裝變回綠色、顯示「換新 OK」，有效期限自動設成今天起一年，並存回設定

## 設定

| 欄位 | 說明 | 預設 |
|---|---|---|
| Phrases 造句 | 用逗號分隔（`,` `，` `、` `/` 都可以），最多 12 句 | `設備乖乖,上線乖乖` |
| Best before 有效期限 | `2027-06-30`、`2027/6/30` 或 `20270630`；空白＝永不過期；過期後按旋鈕會自動換成一年後 | 空白 |
| Text colour 文字顏色 | 造句的顏色（「乖」固定綠色） | 白色 |
| Seconds per phrase 每句秒數 | 每句停留秒數；長句會停到捲完 | 5 |
| Bug patrol 抓蟲間隔 | 幾秒來一隻 Bug；0＝關閉 | 25 |
| Show days left 顯示倒數天數 | 狀態列是否輪播「剩 N 天」；過期的「請換新」照樣顯示 | 開 |
| Show bug count 顯示抓蟲數 | 狀態列是否輪播抓蟲計數（Bug 照樣會來、會被抓） | 開 |

中文字型內建 Big5 常用字 5401 字＋全形標點與全形英數，字型裡沒有的字顯示成方框。

## 安裝

最簡單的方法：打開 [AWTRIX Hub 上的 Kuai Kuai TW](https://awtrix.de/script/LeuvJHLbh6HE)，從那裡直接送到時鐘。

或是自己上傳：

```bash
curl -X PUT -H "Content-Type: text/plain" --data-binary @app/kuaikuai.be http://<時鐘 IP>/api/v1/apps/script/Kuai-Kuai-TW
```

## 開發

改 `app/kuaikuai.src.be`，不要手改 `app/kuaikuai.be`（那是嵌入字型後的產物）：

```bash
python3 scripts/build.py --check
```

```bash
python3 scripts/build.py --write
```

預覽圖（模擬，英數小字以實機為準）：

```bash
python3 scripts/preview.py --out assets/preview_新後綴.png
```

## 授權

- 程式：MIT
- 中文點陣字：[Fusion Pixel Font](https://github.com/TakWolf/fusion-pixel-font) 8px by TakWolf，SIL Open Font License 1.1（見 [assets/LICENSE-OFL.txt](assets/LICENSE-OFL.txt)）
