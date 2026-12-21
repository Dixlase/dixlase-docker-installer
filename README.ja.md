For English, see [README.md](./README.md).

# Dixlase Docker インストーラー

[Dixlase](https://github.com/Dixlase/dixlase-core) を Docker で簡単に立ち上げるためのインストーラーです。  
1 コマンドで PHP-FPM / Nginx / MariaDB / Redis / Mailpit / Adminer を一括起動し、コアとデフォルトテーマの clone、自己署名 TLS 証明書の生成、PHP / JS 依存関係のコンテナ内インストールまでをまとめて行います。

## 動作要件

- **Docker Desktop** (macOS / Windows) または **Docker Engine + Docker Compose v2** (Linux)
- **Git**
- **OpenSSL** (`localhost` 用の自己署名証明書を生成するために使用)
- **Bash シェル。** `setup.sh` は POSIX 準拠の Bash スクリプトです。macOS と Linux には
  最初から入っています。Windows では WSL2 か Git Bash が必要です
  ([Windows で使う場合](#windows-で使う場合))。

## 同梱されるもの

上の一覧はホスト側に必要なものです。サイトが動くために使うサービスはスタックに含まれているので、次のものを自分で用意する必要はありません。

- **データベース。** MySQL 互換のサーバ(MariaDB。LTS のラインに固定)が専用のコンテナで動きます。データベースサーバを別に入れる必要はなく、インストールウィザードに接続情報を入力する必要もありません。接続情報は `.env` の `DB_*` から渡り、ウィザードは最初から MySQL を選んだ状態で開きます。コンテナが「Docker でインストールされた」ことをコアに伝えているからです([コンテナがコアに伝えること](#コンテナがコアに伝えること))。
- **サイトが送ったメールの行き先。** 開発用のメールキャッチャー Mailpit が同梱されており、すべてのメールを受け取って `http://localhost:40025` でブラウザに表示します(ポートは `FORWARD_MAILPIT_PORT` で変更できます)。ただし **配信は一切しません。** メールだけはこのスタックで完結しないので、実際の宛先があるサイトには別途メールサーバが必要です([サーバーで使う場合](#サーバーで使う場合))。
- **キャッシュとセッション。** Redis のコンテナも同梱しています。既定では無効で、`REDIS=true` にすると起動します。

## クイックスタート

```bash
git clone https://github.com/Dixlase/dixlase-docker-installer.git dixlase
cd dixlase
./setup.sh
```

これで `main` が clone されます。`main` は常にインストーラの最新リリースで、リリースのタグを打つときにしか動きません(開発は `next` で行います)。決まったリリースに固定する場合は、[Releases](https://github.com/Dixlase/dixlase-docker-installer/releases) の版を `--branch` に指定してください(例: `git clone --branch v0.1.1 …`)。入っている版は `VERSION` にあり、`setup.sh` と `update.sh` の最後にも表示されます。版ごとの変更と、更新のあとにやることは [CHANGELOG.ja.md](./CHANGELOG.ja.md) にあります。

**`setup.sh` が入れるのはコアの最新リリースです。** コアのリポジトリから最新の `vX.Y.Z` タグを
読み、それを clone します。新規インストールは、その時点の `main` の内容ではなく、誰かがリリース
すると決めた版になります。明示した ref は常に優先されます。`./setup.sh main` はコアの開発
ブランチを入れ(リリースとリリースの間、そのバージョンは `-dev` の suffix を持ちます。例:
`0.1.13-dev`。管理画面がそれをリリースとして見せることはありません)、`./setup.sh v0.1.11` は
その古いリリースを入れます。タグを読めないとき(リリースの無いフォーク、ネットワークが無い場合)
は、そう表示して `main` に落とし、インストール自体は止めません。

リリースで入れたインストールは、`html/` がそのタグで detached `HEAD` になります。git でタグを
チェックアウトしたときの通常の状態です。`./update.sh` はそれを次のリリースへ進めます —
[更新](#更新)を参照。

`git` を使わない場合は、GitHub からリポジトリの ZIP をダウンロード (「Code」→「Download
ZIP」) して展開し、展開先で `./setup.sh` を実行してください。スクリプトの実行権限は
保たれ、`.env` は初回実行時に `.env.example` から生成されます。この場合も `setup.sh` は
コアを `html/` に clone するので、`./update.sh` は clone したインストーラと同じように
コアを更新できます。展開したディレクトリには `.git` が無いため、できないのはインストーラ
自身の更新です。新しい版のインストーラにするには、その ZIP を同じディレクトリに上書きで
展開してください (アーカイブには `.env`・`html/`・`mysql/` が無いので、それらはそのまま
残ります)。`git clone` に切り替えることもできます。

初回は数分かかります (コアの clone、PHP と JS の依存関係のインストール、テーマの
ビルド)。**`setup.sh` がサイトの URL を表示するまで待ってください** — アセットの
ビルドが終わる前からサイトは応答するため、先に開くと Laravel のエラー画面が出ます。

## Windows で使う場合

`setup.sh` は Bash スクリプトなので、**PowerShell と CMD では実行できません**。動く方法は
2 つです。

- **WSL2 (推奨)。** Docker Desktop で *Use the WSL 2 based engine* を有効にし、
  *Resources → WSL Integration* で使うディストロの連携をオンにします。そのうえで
  ディストロの中で `sudo apt install -y git openssl` を実行し、**`/mnt/c` ではなく**
  Linux 側のホームに clone して (`/mnt/c` はバインドマウントが遅く、所有権も対応しません)
  `./setup.sh` を実行します。ブラウザは Windows 側でそのまま
  `http://localhost:40080` を開けます。
- **Git Bash。** こちらでも動きますが、このリポジトリの `.gitattributes` より古い git を
  使っている場合は `--config core.autocrlf=input` を付けて clone してください。ホストの
  パスが化けるときは `reset.sh` の前に `MSYS_NO_PATHCONV=1` を付けます。

セットアップ完了後、ブラウザで `http://localhost:40080` にアクセスしてください。  
初回アクセス時には Dixlase のインストールウィザードが表示されます。  
(`.env` で `HTTPS=true` に変更して `./setup.sh` を再実行すると、同梱の自己署名証明書を使った
HTTPS に切り替わります。すでに HTTP でインストール済みのサイトでは、あわせて `html/.env` の
`APP_URL` を HTTPS の URL に変更し `FORCE_SSL=true` にしたうえで
`docker compose exec -u www-data dixlase.test php artisan config:clear` を実行してください。Laravel は
`APP_URL` からアセットの URL を組み立てるため、そのままではページは開けても CSS と JS が
読み込めません。食い違っている場合は `setup.sh` が警告します。)

## デフォルトの URL

| サービス | URL |
| --- | --- |
| Dixlase | `http://localhost:40080` (`HTTPS=true` のときは `https://localhost:40443`) |
| Adminer (DB GUI) | `http://localhost:40081` |
| Mailpit (メール受信) | `http://localhost:40025` |

Mailpit は開発用のメールキャッチャーです。サイトが送ったメールをすべて受け取ってブラウザに表示し、**外部へは配信しません。** 別途メールサーバに向けるまで、実際の宛先には 1 通も届きません([サーバーで使う場合](#サーバーで使う場合))。

全インターフェースに公開されるのは CMS 本体だけです。Adminer・Mailpit・MariaDB・
Vite 開発サーバーは `127.0.0.1` に束縛されており、このマシンからのみ応答します
（Adminer と Mailpit は自前のパスワードを持ちません）。Adminer と Mailpit は
`.env` の `TOOLS` フラグ（既定は有効）の対象でもあり、`TOOLS=false` にして
`./setup.sh` を再実行すると、そもそも起動しません。

## 動作モード

### ビルド済みアセットモード (デフォルト)

```bash
./setup.sh
```

`npm run build` で静的アセットをビルドします。Vite dev サーバーは **起動しません**。
（以前は「本番モード」と呼んでいましたが、このスタックがしていない約束に読めるため
改名しました。下の「サーバーで使う場合」を参照してください。）

### 開発モード (Vite hot-reload)

```bash
./setup.sh --dev
```

Docker Compose の `dev` プロファイルで `vite` コンテナを追加起動します。フロントエンドのソースを編集すると `http://localhost:40080` (`HTTPS=true` のときは `https://localhost:40443`) に hot-reload されます。

既存のセットアップでモードを切り替える場合は `./reset.sh --dev` または `./reset.sh` を実行してください。

Composer の開発用パッケージ (`require-dev`: PHPUnit、Pint、Faker など) は、開発モードのときと、
それに含まれる `laravel/octane` を必要とする `DIXLASE_RUNTIME=octane` のときだけ入ります。
それ以外では、`setup.sh` と `update.sh` はコアのリリースと同じものを `--no-dev` で入れるので、
管理画面からコアを更新しても `html/vendor/` の中身は変わりません。モードに関係なく、コアの更新の
あとの `vendor/` には開発用パッケージがありません。入れ直すには
`docker compose exec -u www-data dixlase.test composer install` を実行してください。

## 設定

ホスト側のポートと DB 認証情報はすべてルートの `.env` で上書きできます。`setup.sh` 実行後に `.env` を編集し、`docker compose up -d` で再起動してください。

```env
HTTPS=false                  # true にすると自己署名証明書での TLS が有効になる
VITE=false                   # true にすると Vite dev サーバーを起動 (= --dev)
REDIS=false                  # true にすると Redis コンテナを起動する
CRON=true                    # インストール後、Laravel のスケジューラを毎分実行する
TOOLS=true                   # Adminer と Mailpit を起動する (127.0.0.1 のみ)
CONTAINER_PREFIX=dixlase     # コンテナ名を <prefix>-app, <prefix>-mysql, ... にする
COMPOSE_PROJECT_NAME=dixlase # Docker Desktop や `docker compose ls` でのグループ名
APP_PORT=40080         # "4" = D = Dixlase の頭文字 (アルファベット 4 番目)
APP_SSL_PORT=40443
FORWARD_DB_PORT=40306
FORWARD_ADMINER_PORT=40081
FORWARD_MAILPIT_PORT=40025
FORWARD_VITE_PORT=40173      # Redis はホスト側ポートを意図的に公開しない

APP_BIND_ADDRESS=0.0.0.0     # サイトは意図して公開している。誰にも到達させない
                             # インストールでは 127.0.0.1 にする
DB_BIND_ADDRESS=127.0.0.1    # ツール類はこのマシンからのみ応答する
ADMINER_BIND_ADDRESS=127.0.0.1
MAILPIT_BIND_ADDRESS=127.0.0.1
VITE_BIND_ADDRESS=127.0.0.1

DB_DATABASE=dixlase
DB_USERNAME=dixlase
DB_PASSWORD=dixlase
DB_ROOT_PASSWORD=root
```

`HTTPS` / `VITE` / `REDIS` を切り替えたあとは `./setup.sh` を再実行してください。派生する `NGINX_VARIANT` / `COMPOSE_PROFILES` を反映させるためです。  
`.env` はユーザー所有領域なので、派生値は `setup.sh` が export するだけで書き戻しません。`docker compose down` のあとも同じで、profile 配下のサービス (Vite / Redis) を確実に戻すには `./setup.sh` (idempotent) を使ってください。

### コンテナがコアに伝えること

app と cron のコンテナは、このインストールの性質を Dixlase 自身に伝える 2 つの変数を持ちます。`.env` ではなく `docker-compose.yml` で設定しているので、インストールウィザードが `html/.env` を書き換えても消えず、既存のインストールも次の `docker compose up -d` で反映されます。

| 変数 | 値 | 理由 |
| --- | --- | --- |
| `DIXLASE_INSTALL_METHOD` | `docker` | ウィザードは、既定値(データベースは別のコンテナ、メールは Mailpit)と案内をインストール方法で切り替えます。`mysql` の名前解決から推測するのではなく、これで判断します。 |
| `DIXLASE_MAILPIT_URL` | `http://localhost:${FORWARD_MAILPIT_PORT}` | Mailpit をホストのどのポートで公開しているかは、このインストーラにしか分かりません。8025 と決めつけるのではなく、正しいポートへリンクできます。 |

これらを読まないコアのリリースは、単に無視します。`TOOLS=false` のときはどちらも不要で、Mailpit は動かずリンクも出ません。

`REDIS` を有効化する場合は Laravel 側の `CACHE_STORE` / `SESSION_DRIVER` も `redis` に向けてください。`4xxxx` 名前空間 ("4" = D = Dixlase の頭文字、アルファベット 4 番目) は標準ポートと衝突しないためのデフォルトです。衝突がなく標準ポートで動かしたい場合は、`setup.sh` 実行前に `.env` で `APP_PORT=80` / `APP_SSL_PORT=443` に書き換えてください。

### FrankenPHP(Laravel Octane)でサイトを配信する

`DIXLASE_RUNTIME` の既定は `fpm` で、これまでどおり nginx と php-fpm です。
`octane` にすると、同じ `html/` を Laravel Octane の FrankenPHP worker mode で
動かす**2 つ目**のコンテナが `FORWARD_OCTANE_PORT`(`40090`、loopback のみ)で
起動します。php-fpm は `APP_PORT` を配信し続けるので、同じサイトが両方の
ランタイムで応答し、リクエスト単位で比較できます。

```
DIXLASE_RUNTIME=octane
```

そのうえで `./setup.sh` を実行します。サイトは <http://localhost:40080> のまま、
worker mode 側は <http://localhost:40090> で応答します。すでにインストール済みの
サイトなら、`setup.sh` が worker も起動します。すべての最後、そして実際に boot
できる状態になってからです。

計測した効果の大きさ: 約 220 ms のフロントページのうち、nginx + php-fpm +
コンテナの層全体は 4〜6 ms、アプリのサービスプロバイダの boot が 54.3 ms です。
worker mode は初回以降のリクエストからこの boot を取り除くので、上限は約 25% に
なります。残りの約 160 ms はリクエスト処理で、ランタイムを変えても変わりません。
worker mode でない FrankenPHP では、何も得られません。

**これは開発用の設定です。** worker mode はリクエスト間でアプリをメモリに保持
します。それは php-fpm の唯一の保証、つまりリクエストごとにプロセスが新品から
始まり状態がプロセスとともに消えるという保証を失うことです。リクエストをまたいで
生き残った状態は**次のユーザ**のリクエストに届きえ、管理画面でそれが起きれば、
遅いページではなく情報漏洩です。外部に公開するものでは `fpm` のままにして
ください。`OCTANE_MAX_REQUESTS`(250)は worker を定期的に入れ替えるので、
漏れた状態やメモリの増加が生きられる時間を限定しますが、漏れ自体を安全にする
ものではありません。

実務上の注意が 3 つあります。

- **新規インストールでは、先にインストールウィザードを実行してください。**
  worker が boot できるのはインストール済みのアプリだけで、それを決めるのは
  `html/.env` です。このファイルを書くのはウィザード自身の最初のリクエスト、
  つまり `setup.sh` が終わったあとのブラウザです。それより前に起動すると worker は
  失敗し、FrankenPHP は十数回やり直してから諦め、コンテナは死にます。そのため
  `setup.sh` は新規インストールでは起動せず、その旨と、ウィザードを通したあとに
  実行する行を表示します。

  ```
  COMPOSE_PROFILES=octane docker compose up -d octane
  ```

  `html/.env` があれば worker は約 2 秒で boot します。本当にこのファイルが分岐点で、
  php-fpm が 1 度もリクエストを処理していなくても、worker は応答します。
- **編集した PHP ファイルは、worker が再起動するまで反映されません。** それが
  worker mode の意味です。変更後に再起動するか、編集中は php-fpm 側のポートを
  使ってください。

  ```
  COMPOSE_PROFILES=octane docker compose restart octane
  ```

  `./update.sh` は自動で行います。新しいコア、その依存、ビルドし直したアセットが
  すべてディスクに揃ったあと、最後に再起動します。
- **`laravel/octane` を同梱するコアが必要です**(Dixlase Core 0.2.10 以降)。無い
  場合、コンテナは再起動を繰り返すのではなく、その旨を表示して即座に停止します。

### 遅いリクエストをプロファイルする

`PROFILER` は既定で off です。off のときイメージには何も入らないので、この機能が
無かったときとまったく同じ挙動になります。有効にするのは、開発に使っているマシン
だけにしてください。

1. `.env` で `PROFILER=true` にして `./setup.sh` を実行します。app イメージが
   [php-spx](https://github.com/NoiseByNorthwest/php-spx)(サンプリング方式の
   プロファイラ)付きで再ビルドされ、その 1 回のビルドに数分加わります。
2. `PROFILER_KEY` が空なら、`setup.sh` がランダムな値を `.env` に書きます。
   両方の値が必要です。`PROFILER=true` でもキーが無ければ、到達可能にするのではなく
   拡張を読み込まないままにします。
3. `http://localhost:40080/?SPX_KEY=<キー>&SPX_UI_URI=/` を開きます(ポートは
   サイト自身のもので、「デフォルトの URL」の表のとおり)。コントロールパネルで
   プロファイルを有効にし、測りたいページを読み込んで、一覧からレポートを開きます。
4. コマンドラインで 1 リクエストだけ測ることもできます:
   `curl --cookie "SPX_ENABLED=1; SPX_KEY=<キー>" http://localhost:40080/`

レポートは app コンテナ内(`/tmp/spx`)に書かれるので、コンテナを作り直すと消えます。
off にするには `PROFILER=false` にして `docker compose up -d` を実行します。
エントリポイントが読み込み用の ini を削除するので、再ビルドは不要です。拡張自体は
次のビルドまでイメージに残ります。

instrument ではなくサンプリングで計測します。Xdebug ではなく php-spx なのはこれが
理由で、Xdebug のプロファイラは全関数呼び出しを計測し、読み取ろうとしている数字を
膨らませてしまいます。

**守っているのはキーだけです。** リクエストはすべて web コンテナから PHP に届くため、
PHP が見るアドレスは訪問者ではなく nginx のものです。ここではアドレスの
ホワイトリストが機能しないので、スタックは `*` を設定し、キーに頼っています。
プロファイラはサイト自身のポート、つまり全インターフェースで公開されているポートで
応答します。

## サーバーで使う場合

既定値はローカルで試すためのものです。DB パスワードは `dixlase`、MariaDB の root
パスワードは `root` で、それを受け取るツール類は自前のパスワードを持ちません。
サイト以外がすべて `127.0.0.1` で待ち受けている限り問題ありませんが、そうでなくなった
瞬間に開いた扉になります。このホストを外に出す前に:

- **`.env` の `DB_PASSWORD` と `DB_ROOT_PASSWORD` を変更する。** MariaDB はデータ
  ディレクトリの作成時にしかこれを読まないので、最初の `./setup.sh` の前に変更するか、
  後から MariaDB 側で変更してください（`./reset.sh` でやり直す方法もありますが、
  データベースは削除されます）。
- **ツールの `*_BIND_ADDRESS` はすべて `127.0.0.1` のままにする。** 既定のパスワードが
  残ったまま loopback より広く束縛されている場合、`setup.sh` が警告します。ツールへは
  SSH トンネル経由で接続してください: `ssh -L 40081:127.0.0.1:40081 you@host`。
- **公開するつもりのないインストールでは `APP_BIND_ADDRESS=127.0.0.1` にする。**
  既定は `0.0.0.0` です。サイトを配信することが目的だからで、そのため VPS に建てた
  ステージングの複製や検証環境は、指定しないかぎり公開されます。ホストの
  ファイアウォールでは足りません。`ufw` は Docker が公開したポートを止めません。
- **到達可能なホストで `--dev`（`VITE=true`）を使わない。** Vite 開発サーバーは
  `/@fs/` パス経由で `html/` 配下のファイルを読めます。
- **`TOOLS=false` も検討する。** Adminer と Mailpit をそもそも起動しません。
- **サイトがメールを送るなら、実際の送信先に向ける。** Mailpit は配信せず、
  `TOOLS=false` ではそもそも起動しないので、`html/.env` の `MAIL_*`(または
  管理画面のメール設定)を SMTP サーバかメール配信サービスに向けてください。
  コアは SMTP と Sendmail のほか、Mailgun・Amazon SES・Postmark などにも
  対応しています。
- **`DIXLASE_RUNTIME` は `fpm` のままにする。** worker mode は計測のためのもので、
  配信のためのものではありません。リクエスト間でアプリが常駐するため、あるリクエストが
  残した状態が次のユーザに届きえます。
- **`PROFILER` は `false` のままにする。** app イメージにプロファイラを組み込み、
  サイト自身のポートで、キーを持つ相手に配信します。配信される内容はコードの構造と
  所要時間です。開発用のツールです。
- ホストの SSH 鍵はコンテナへ**マウントしません**。コンテナ内からデプロイする場合は
  `docker-compose.deploy.yml` で明示的に有効化してください — コンテナ内で動くものは
  （依存パッケージの install スクリプトを含め）その鍵を読めます。

このスタックが何を守り、何を守らないかの全体像は `SECURITY.ja.md` にあります。

### リポジトリ URL の上書き

フォークやミラーから取得したい場合は、環境変数で URL を上書きできます。

```bash
export DIXLASE_REPO_URL=https://github.com/your-org/dixlase-core.git
./setup.sh
```

同梱テーマはこのインストーラーが clone するのではなく、コアが Composer の依存関係として
取得します。そのためテーマのフォークを使いたい場合は、ここではなくフォークしたコア側で
指定します。

## ローカライゼーション

インストーラースクリプトのコメントと UI メッセージはデフォルトで英語です。日本語に切り替える (または戻す) には付属の変換スクリプトを使います:

```bash
./convert-comments.sh ja              # 全ファイル: 英語 → 日本語
./convert-comments.sh ja setup.sh     # 単一ファイル
./convert-comments.sh ja --reverse    # 全ファイル: 日本語 → 英語 (復元)
```

翻訳辞書は `lang/<locale>/<source-path>.tsv` に配置されます (タブ区切りの `<英語テキスト>\t<ロケール側テキスト>` ペア)。  
フォーマットや新規ロケール追加方法は [CLAUDE.md](./CLAUDE.md) を参照してください。

## 便利なコマンド

```bash
docker compose logs -f                  # 全コンテナのログを追跡表示
docker compose exec -u www-data dixlase.test bash   # サイトのユーザーでシェルを開く
./update.sh                             # コアのチェックアウトを更新してスタックを再構成
./reset.sh                              # DB / ソース / ボリュームを削除して再セットアップ
```

この README のコマンドと同じく、アプリコンテナの `artisan` と `composer` は `www-data` で
実行してください。コンテナの既定のユーザーは root ですが、php-fpm・スケジューラ・管理画面から
始めた更新はどれも `www-data` で動きます。root で実行すると root の所有のファイル (その日の
ログファイル、キャッシュ、更新したコア) が残り、それを書く必要のある次の `www-data` の
プロセスが失敗します。管理画面からのコアの更新もその一つです。macOS の Docker Desktop は
バインドマウントで所有権を強制しないので、これは Linux でだけ表に出ます。root のシェル
(`docker compose exec dixlase.test bash`) は、サイトではなくコンテナそのものの作業に使ってください。

## 更新

```bash
./update.sh                 # html/ をコアの最新リリースへ移し、スタックを再構成
./update.sh <ref>           # 同じ処理をブランチや古いリリースタグに対して実行
./update.sh --dev           # アセットビルドを省略（Vite 開発サーバーが配信）
./update.sh --rebuild       # 先にイメージを作り直す（その時点の php:8.3-fpm を取る）
```

`update.sh` は `html/` の **git チェックアウト**を進めます。リリースタグで入れたインストールは
コアの最新リリースへ移り、ブランチを追っているインストールはそのブランチを fast-forward します
（引数が別のものを指さない限り `main` です）。そのうえで
`composer install` を再実行し（コアが require するパッケージはすべて public なので、
資格情報は一切関与しません）、`dls:migration:resync` でマイグレーション台帳を
整合させ（コアがベースライン移行を採番し直している間は必須）、マイグレーションを実行し、
フロントエンドアセットを再ビルドし、コアのバージョン台帳を整合させます。
推測はしません — 追跡対象ファイルにローカル変更がある作業ツリー、
fast-forward できないブランチの履歴では実行を止め、対処するコマンドを提示します。

`update.sh` はバックアップを取らず、メンテナンス窓も保たず、ロールバックもできません。
失いたくないデータがあるサイトは、その 3 つすべてを行う `php artisan dls:core:update` で
更新してください。

```bash
./reset.sh                  # DB / ソース / ボリュームを削除して setup を再実行
./reset.sh --dev            # 同じ処理を開発モードで再セットアップ
./reset.sh --images         # このスタック用にビルドしたイメージも削除
./reset.sh -y               # 確認プロンプトを省略
```

`reset.sh` は `.env` と `certs/` を残します。削除する対象は確認前にすべて表示されます。

### PHP を新しくする

`update.sh` は、すでに動いているコンテナの中で処理を行うため、そのままでは PHP を
変えません。イメージは版を固定しないタグ `php:8.3-fpm` からインストール時に 1 度
ビルドされ、そのあと何度 `update.sh` を実行しても、そのときの PHP のまま残ります。
PHP のセキュリティリリースは、放っておいてもサイトには届きません。

```bash
./update.sh --rebuild              # その時点の php:8.3-fpm からイメージを作り直す
./update.sh --rebuild --no-cache   # 同じ処理。キャッシュを使わず全レイヤを作り直す
```

`--rebuild` はベースイメージを pull し、アプリのイメージと、PHP を自分のイメージで
動かしている `cron` のイメージを作り直し、そのコンテナを入れ替えて、最後に `web` を
再起動します。これで nginx はすぐ新しいアプリコンテナに届きます（再起動しない場合、
リゾルバのキャッシュが切れるまで `502` を返します）。イメージの外は触りません —
`html/`・`mysql/`・`.env`・`certs/` はバインドマウントで、データベースのコンテナも
そのままです。

実行するのは、PHP のセキュリティリリースが出たときです。ベースイメージが動けば、その
下のレイヤ（Debian のパッケージや PHP 拡張を含む）はどうせ作り直されるので、
`--no-cache` はベースイメージが**動いていない**ときに作り直すためのものです。
`update.sh` は毎回、最後にサイトが動いている PHP の版を表示するので、`--rebuild` を
付けない実行でも、いま何が入っているかは分かります。

例外は octane プロファイルのイメージです。`Dockerfile.frankenphp` は FrankenPHP のリリースに
固定しているので、`--rebuild` しても同じ PHP で作り直されます。この固定はこのインストーラーの
リリースで動かすので、先にインストーラーを更新してから `--rebuild` を実行してください。

### データベースを新しい MariaDB にする

データベースのイメージは MariaDB の LTS 系列にピン留めしてあり、既定では
`mariadb:12.3` です。系列内のパッチリリースはイメージの取得で届きますが、取得で系列を
跨ぐことはありません。MariaDB は起動時にデータディレクトリをその場でアップグレードし、
そのあとは古いサーバーでは開けなくなるため、ここが重要です。版を 1 つに固定したいとき、
または既存のデータベースが載っている系列に留まりたいときは、`.env` の `DB_IMAGE` を
設定してください。

```bash
DB_IMAGE=mariadb:12.3.3   # サーバーの版を 1 つに固定する
DB_IMAGE=mariadb:12.2     # 古い系列に留まる
```

データディレクトリを最後にアップグレードしたサーバーは
`mysql/mariadb_upgrade_info` に記録されており、`setup.sh` はそれと違う系列を起動せずに
止まります。意図して移行するときは、スタックをきれいに停止し(`docker compose down`)、
今載っている系列でダンプを取り、`DB_IMAGE` を移行先の系列にしてから起動し直して
ください。この移行は取り消せないので、そのためのダンプです。

## トラブルシューティング

### Windows: コンテナがすぐ終了する / エントリポイントが「見つからない」と言われる

症状: ファイルは確かにあるのに `exec /usr/local/bin/app-entrypoint.sh: no such file or directory`
が出る。

原因: リポジトリを CRLF の改行で checkout している。スクリプトは Linux コンテナの中で実行され、
行末の `\r` が `#!/bin/bash` の shebang を壊すため、カーネルが「インタプリタが無い」と報告する。
このリポジトリの `.gitattributes` は新しい clone を LF に保つが、**それ以前に作った clone** や、
改行を変換する展開ツールで開いたアーカイブは CRLF のままになる。

対処:

```bash
file entrypoint.sh app-entrypoint.sh      # "with CRLF line terminators" と出たら該当
git clone --config core.autocrlf=input https://github.com/Dixlase/dixlase-docker-installer.git dixlase
```

既にある clone を直す場合は `git config core.autocrlf input` のあとで checkout し直す
(`git rm --cached -r . && git reset --hard`)。WSL2 の中では git が改行を変換しないため、この問題は
起きない。

### ウィザードが起動せず、フロントページに `No hint path defined for [themes]` が出る

原因: `html/` は消したが **MariaDB のデータ (`mysql/` ディレクトリまたは named volume) は残したまま** だった。コアの `CheckInstallationReady` ミドルウェアが残存マイグレーションを検出し「インストール完了状態」と判断、**`.env` に `INSTALLED=true` を自動書き込み (self-heal)** するためウィザードが起動しなくなる。発火時は `storage/logs/laravel.log` に必ず警告が出力される:

```
CheckInstallationReady: database shows an installed application
but the INSTALLED env flag was false. .env has been auto-restored
to INSTALLED=true...
```

対処: DB も一緒に wipe する。`./reset.sh` がコンテナ・named volumes・`html/`・`mysql/` を全部消して setup を再実行する正規ルートです。実行後 `/` を開くと `/install` にリダイレクトされ、空 DB に対してウィザードが走ります。

### コアを更新した直後にファイル整合性が「警告」になる

症状: コアの更新後、セキュリティ → ファイル整合性が「警告」になり、そのリリースで変更された
ファイルが「変更あり」として並ぶ。更新のログには次の行が出ている。

```
WARNING: core files did not match the integrity baseline before this operation,
so the baseline was left unchanged.
```

原因: 更新処理は、**更新前に**ツリーが基準と一致していたときだけ基準を作り直す。改ざんされた
ツリーをそのまま新しい基準にしてしまわないための、意図的な歯止めです。コア v0.1.1 までは
生成物の `resources/src/common/css/dixlase-tailwind-plugin-sources.css` が基準に含まれており、
このファイルはプラグインを有効化した時点で書き換わります。その 1 件の差で基準の作り直しが
見送られ、基準が古いままになると、そのリリースで変更されたファイルが全部「変更あり」として
出ます。コア v0.1.2 ではこの生成物を比較から除いています。

対処: 並んでいるファイルがそのリリースで変更されたものであることを確認したうえで、基準を
1 度だけ作り直します。管理画面（セキュリティ → ファイル整合性）か、コマンドラインで:

```bash
docker compose exec -u www-data dixlase.test php artisan dls:integrity:generate-baseline --force --reason="コアの更新後に作り直す"
```

コア v0.2.17 以前では `--reason` を付けないでください。`--force` だけで動き、このオプションを
知りません。v0.2.18 からは理由が必須で、監査ログに記録されます。

v0.1.2 に更新したサイトで必要なのは**この 1 回だけ**で、以降の更新は基準を自動で作り直します。
作り直さないサイトは、古い基準のせいで更新前の照合が通らず、更新のたびに同じ警告が出ます。

## ライセンス

本インストーラー (Dockerfile / シェルスクリプト / 設定テンプレート) は [MIT ライセンス](./LICENSE) の下で配布されます。フォーク・改変・カスタムデプロイに自由に利用できます。

Dixlase 本体のアプリケーションコードは別途 AGPL v3 ライセンスの下で配布されます。詳細は [Dixlase Core](https://github.com/Dixlase/dixlase-core) を参照してください。
