# DanDanPane 開発者向けガイド

メンテナー向けのビルド、署名、GitHub Releases での公開手順です。インストールや操作方法は [利用者向け README](../README.md) を参照してください。

## ビルドとテスト

macOS 26 以上と Xcode 27 以上を使います。リポジトリのルートで実行します。

```bash
open DanDanPane.xcodeproj
swift test --package-path Packages/DanDanPaneKit
```

### 開発用の署名

既定の ad-hoc 署名では、再ビルド後にアクセシビリティの許可が外れることがあります。開発中に署名を維持する場合は、`Config/Signing.local.xcconfig` の `DEVELOPMENT_TEAM` に開発用のチーム ID を設定します。設定ファイルは `.gitignore` の対象です。ファイルが未作成なら、サンプルからコピーできます。

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

Debug ビルドの Bundle ID は `com.imkohenauser.dandanpane.debug`、表示名は「DanDanPane (Debug)」です。Release ビルドとはアクセシビリティの許可とログイン項目を別々に設定します。両方とも同じ `layouts.json` を読み書きします。アクセシビリティ API を使うため App Sandbox は無効です。

## リリースの作り方

### 配布用の署名証明書

配布には、氏名や個人メールアドレスを含まない自己署名の `DanDanPane Self-Signed` を使います。正規の署名用秘密鍵と証明書をパスワード付きの `.p12` に書き出し、リポジトリの外に保管します。開発用 Mac を移行するときは、その `.p12` をログインキーチェーンに読み込みます。

新しい証明書が必要になった場合は、キーチェーンアクセスの「証明書アシスタント → 証明書を作成…」で、固有名の種類を「自己署名ルート」、証明書のタイプを「コード署名」にします。「デフォルトを無効化」で証明書の情報を確認し、鍵用途は「署名」、拡張鍵用途は「コード署名」を選びます。証明書に氏名・個人メールアドレスなどが入っていないことと、署名 ID が存在することを次のコマンドで確認します。

```bash
cert_name='DanDanPane Self-Signed'
security find-certificate -c "$cert_name" -p |
  /usr/bin/openssl x509 -noout -subject -issuer -dates -email -fingerprint -sha256
security find-identity -p codesigning | grep -F "\"$cert_name\""
```

[リリーススクリプト](../scripts/release.sh) の SHA-1 は署名 ID の選択に、SHA-256 は完成 DMG 内の証明書の照合に使います。証明書を更新するときは両方を差し替え、更新後のアクセシビリティ許可を確認します。

### DMG の作成と確認

1. [Config/Base.xcconfig](../Config/Base.xcconfig) の `MARKETING_VERSION` を確認します。更新リリースではバージョンを上げます。
2. 変更を `main` に取り込み、作業ツリーがクリーンな状態で `scripts/release.sh` を実行します。同じバージョンのタグがローカルにあると処理は止まります。
3. `build/release/` に出力された DMG と `.sha256` を確認します。スクリプトは完成 DMG を読み取り専用で開き、同梱アプリの署名と証明書の指紋を Apple Silicon・Intel それぞれについて検査します。

作業ブランチから試す場合は `ALLOW_DIRTY=1 scripts/release.sh` を使います。`build/release-test/` 配下に検証用のファイルが生成されます。

別の Mac で [利用者向けのインストール手順](../README.md#インストール) を試します。ダウンロード時と同様の検疫属性を手元で設定する場合は、検証用のコピーに次のコマンドを実行します。ファイル名はテストする版に合わせます。

```bash
xattr -w com.apple.quarantine "0081;$(printf %x $(date +%s));Safari;" /path/to/DanDanPane-0.1.1.dmg
```

### GitHub Releases での公開

スクリプトが表示したコマンドでビルド元のコミットにタグを付け、下書きのプレリリースを作ります。添付するのは `build/release/` の検証済み DMG と `.sha256` です。[公開前の確認](#公開前の確認)を済ませてから公開します。知人に案内するときは、普段使っている連絡経路で Release の URL と DMG の SHA-256 を知らせます。

`v*` のタグはリポジトリのルールで保護されており、push 後は付け替えも削除もできません。push する前に、タグがビルド元のコミットを指していることを確認します。誤ったタグを push した場合は、バージョンを上げて作り直します。

リリースノートには、前の版からの変更点と、[README のインストール](../README.md#インストール)・[アップデート](../README.md#アップデート)手順への案内を書きます。

### 公開前の確認

リリースごとに確認します。

- [ ] `main` に取り込んだコミットの著者・コミッターが、公開用の名義と GitHub の `noreply` アドレスになっている。
- [ ] クリーンな `main` から DMG と `.sha256` を作っている。
- [ ] 前の版から更新して、保存したレイアウトとアクセシビリティ許可が引き継がれ、`⇧` ドラッグが効く。
- [ ] 初回起動の手順に関わる変更があった版では、開発用証明書や既存のアクセシビリティ許可が入っていない Mac で、初回起動、権限の付与、`⇧` ドラッグ、枠の編集と保存を確かめる。README にある警告やボタンの表記も実際の画面と照合する。
- [ ] 下書きのプレリリースで、タグがビルド元のコミットを指していることと、添付した DMG の SHA-256 が手元で検証した値と一致する。

## 構成

```text
DanDanPane.xcodeproj
DanDanPane/                  アプリ本体（SwiftUI + AppKit）
  App/                       AppDelegate、AppModel、アプリ起動処理
  DesignSystem/              数値フォント・単位フォーマット（BrandTypography）
  Editor/                    編集パネル・キャンバス・ルーラー・インスペクタ
  MenuBar/                   メニューバーのメニュー（MenuContent）
  Overlay/                   ⇧ ドラッグ用オーバーレイ・ディスプレイ座標変換
  Snap/                      グローバルドラッグ監視・ウインドウ吸着制御
  Settings/                  環境設定画面
  Resources/                 カラー、メニューバーアイコン、アプリアイコン
Packages/DanDanPaneKit/      UI に依存しないコード（swift test の対象）
  PaneModel                  レイアウト・枠・枠の色・JSON 永続化
  PaneGeometry               座標変換・拡大縮小・編集セッション・吸着計算
  WindowControl              アクセシビリティ API（AXUIElement）のラッパー
Config/                      ビルド・署名設定（xcconfig）
scripts/release.sh           署名・配布用 DMG の作成と検証
```

シンボル、色、書体、アイコン、画面表現は [ビジュアルアイデンティティ](../VI.md) にまとめています。

## 機能追加の課題

以下は未実装の機能です。

- メニューバーのレイアウト一覧に、枠の位置と色が分かる縮図（32×20）を表示し、サブメニューでレイアウトの複製・名前変更ができるようにする。
- グローバルショートカット（`⌃⌥1〜9`）で、メニューを開かずにレイアウトを切り替えられるようにする。
- 枠の編集で取り消し・やり直し（`⌘Z` / `⇧⌘Z`）に対応する。
- カスタム数字フォントを組み込む。
