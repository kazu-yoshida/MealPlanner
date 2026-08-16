# 食事メニュー提案アプリ — Claude Code 開発ガイド

## プロジェクト概要

毎日の献立選びを支援するiOSアプリ。WKWebViewでHTMLアプリをラップするネイティブアプリとして実装する。

- **形式**: iOSネイティブアプリ（Swift / WKWebView）+ シングルHTMLファイル（`index.html`）
- **HTMLの配置**: アプリバンドル内に同梱。WKWebViewがローカルファイルとして読み込む
- **メニューDB**: 手動で作成・更新したJSONをGitHubに置き、jsDelivr CDN経由で取得
- **履歴保存**: WKWebView内のlocalStorage（端末ローカル）
- **GitHubリポジトリ**: `https://github.com/kazu-yoshida/MealPlanner`

---

## ディレクトリ構成

```
/
├── MealPlanner/                    # Xcodeプロジェクト
│   ├── MealPlanner.xcodeproj
│   ├── MealPlanner/
│   │   ├── MealPlannerApp.swift    # アプリエントリーポイント
│   │   ├── ViewController.swift    # WKWebViewを配置するメイン画面
│   │   ├── Assets.xcassets/
│   │   ├── Info.plist
│   │   └── Web/                    # バンドルするWebコンテンツ（青いフォルダ）
│   │       └── index.html          # アプリ本体（HTML/CSS/JS）
├── db/
│   └── menu_db.json                # メニューDB（手動で作成・更新）
├── CLAUDE.md                       # このファイル
└── requirements.md                 # 要件定義書
```

---

## 技術スタック

| 対象 | 技術 |
|---|---|
| iOSアプリ | Swift / WKWebView / iOS 16以上 |
| フロントエンド | HTML / CSS / Vanilla JavaScript（フレームワークなし） |
| メニューDB | JSON（GitHub + jsDelivr CDN配信） |
| 外部API | Googleカレンダー（URLスキーム） |
| 履歴保存 | localStorage（WKWebView内） |

---

## 実装済み内容

### ViewController.swift

WKWebViewをフルスクリーンで配置し、バンドル内の`index.html`を読み込む。

```swift
import UIKit
import WebKit

class ViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    var webView: WKWebView!

    override func loadView() {
        let config = WKWebViewConfiguration()

        // localStorage を有効化
        config.preferences.javaScriptEnabled = true
        config.websiteDataStore = WKWebsiteDataStore.default()

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // バンドル内の index.html を読み込む
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    // 外部リンク（楽天レシピ・Googleカレンダー）はSafariで開く
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url,
           navigationAction.navigationType == .linkActivated,
           !url.isFileURL {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}
```

### Info.plist の設定

外部ネットワーク（jsDelivr CDN）へのアクセスを許可する。

```xml
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <false/>
    <key>NSExceptionDomains</key>
    <dict>
        <key>cdn.jsdelivr.net</key>
        <dict>
            <key>NSExceptionAllowsInsecureHTTPLoads</key>
            <false/>
            <key>NSIncludesSubdomains</key>
            <true/>
        </dict>
    </dict>
</dict>
```

### Web/index.html

#### DB読み込み

```javascript
const DB_URL = "https://cdn.jsdelivr.net/gh/kazu-yoshida/MealPlanner@main/db/menu_db.json";
```

#### メニュー提案ロジック

`menu_db.json` の `season` フィールドは英語文字列（`"all"` / `"spring"` / `"summer"` / `"autumn"` / `"winter"`）。

```javascript
function getSeason() {
  const m = new Date().getMonth() + 1;
  if ([3,4,5].includes(m)) return "spring";
  if ([6,7,8].includes(m)) return "summer";
  if ([9,10,11].includes(m)) return "autumn";
  return "winter";
}

function getSeasonLabel(season) {
  const labels = { spring: "春", summer: "夏", autumn: "秋", winter: "冬" };
  return labels[season] || "";
}

function getRecentMenuIds(days = 14) {
  const history = JSON.parse(localStorage.getItem("mealHistory") || "[]");
  const cutoff = Date.now() - days * 86400000;
  return new Set(history.filter(h => h.timestamp > cutoff).map(h => h.menuId));
}

function suggestMenus(allMenus, shownIds) {
  const season = getSeason();
  const recentIds = getRecentMenuIds();

  let pool = allMenus.filter(m =>
    (m.season === "all" || m.season === season) &&
    !recentIds.has(m.id) &&
    !shownIds.has(m.id)
  );

  if (pool.length < 5) pool = allMenus.filter(m =>
    (m.season === "all" || m.season === season) && !shownIds.has(m.id)
  );
  if (pool.length < 5) pool = allMenus.filter(m => !shownIds.has(m.id));
  if (pool.length < 5) pool = [...allMenus];

  return pool.sort(() => Math.random() - 0.5).slice(0, 5);
}
```

#### 画面構成

| 画面ID | タブ | 内容 |
|---|---|---|
| `#suggestView` | 提案 | 季節バッジ + メニューカード5件 + 「他の5種類を見る」ボタン |
| `#recipeView` | （タブなし・提案から遷移） | 材料・楽天リンク・献立決定・カレンダー追加ボタン |
| `#historyView` | 履歴 | 記録済み献立の一覧（新しい順） |

#### Googleカレンダー連携

```javascript
function buildGcalUrl(menu) {
  const today = new Date().toISOString().slice(0, 10).replace(/-/g, "");
  const title = encodeURIComponent("夕食：" + menu.name);
  const detail = encodeURIComponent(menu.ingredients.join("、"));
  return `https://calendar.google.com/calendar/render?action=TEMPLATE&text=${title}&dates=${today}/${today}&details=${detail}`;
}
```

#### localStorageの操作

```javascript
const STORAGE_KEY = "mealHistory";

function saveHistory(menu) {
  const history = JSON.parse(localStorage.getItem(STORAGE_KEY) || "[]");
  history.unshift({
    menuId: menu.id,
    menuName: menu.name,
    date: new Date().toLocaleDateString("ja-JP", { year: "numeric", month: "long", day: "numeric" }),
    timestamp: Date.now()
  });
  localStorage.setItem(STORAGE_KEY, JSON.stringify(history.slice(0, 100)));
}

function getHistory() {
  return JSON.parse(localStorage.getItem(STORAGE_KEY) || "[]");
}
```

---

## デザイン仕様

モバイルファーストのレスポンシブデザイン。iOSのSafe Area（ノッチ・Dynamic Island・ホームバー）を考慮する。

**Safe Area対応**

```css
body {
  padding-top: env(safe-area-inset-top);
  padding-bottom: env(safe-area-inset-bottom);
  padding-left: env(safe-area-inset-left);
  padding-right: env(safe-area-inset-right);
}
```

**カラーパレット**

| 用途 | カラーコード |
|---|---|
| メインカラー | `#e07b54`（オレンジ） |
| アクセント | `#c0392b`（赤） |
| 背景 | `#faf8f5`（オフホワイト） |
| テキスト | `#333333` |
| サブテキスト | `#888888` |

**季節バッジカラー**

| 季節 | カラーコード |
|---|---|
| 春 | `#e91e8c` |
| 夏 | `#2196f3` |
| 秋 | `#ff9800` |
| 冬 | `#607d8b` |

**フォント**: `'Hiragino Sans', 'Meiryo', sans-serif`

**最大コンテンツ幅**: `600px`（中央寄せ）

**タップ操作の最適化**

```css
* { -webkit-tap-highlight-color: transparent; }
body { -webkit-overflow-scrolling: touch; }
body { -webkit-user-select: none; user-select: none; }
```

---

## menu_db.json スキーマ

```json
{
  "version": "1.1",
  "updated_at": "2026-08-16T00:00:00Z",
  "menus": [
    {
      "id": "string",              // メニューID（連番文字列）
      "name": "string",            // メニュー名
      "category": "string",        // カテゴリ（例: "定番の煮物", "魚料理"）
      "season": "string",          // "all" / "spring" / "summer" / "autumn" / "winter"
      "image_url": "string",       // 料理画像URL（現在は空文字）
      "recipe_url": "string",      // 楽天レシピページURL
      "description": "string",     // 一言説明
      "ingredients": ["string"],   // 材料リスト
      "cost": "string",            // 目安コスト（例: "300円以下"）
      "time": "string"             // 目安調理時間（例: "30分"）
    }
  ]
}
```

**seasonの値と表示ラベルの対応**

| season値 | 表示 |
|---|---|
| `"all"` | 全季節対応 |
| `"spring"` | 春 |
| `"summer"` | 夏 |
| `"autumn"` | 秋 |
| `"winter"` | 冬 |

**DBの更新方法**

1. `db/menu_db.json` を直接編集
2. GitHubにプッシュ
3. jsDelivrのキャッシュは24時間。即時反映させたい場合はコミットハッシュ指定URLを使う
   - 例: `https://cdn.jsdelivr.net/gh/kazu-yoshida/MealPlanner@{COMMIT_HASH}/db/menu_db.json`

---

## 注意事項

- `index.html` にAPIキーを書かない
- WKWebViewでlocalStorageを永続化するには`WKWebsiteDataStore.default()`を使うこと
- `MealPlanner/Web/` フォルダはXcodeで「Create folder references」（青いフォルダ）で追加すること
- `Info.plist` をBuild PhasesのCopy Bundle Resourcesに含めないこと（重複エラーの原因）
