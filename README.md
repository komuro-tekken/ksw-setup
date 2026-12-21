# ksw-setup

株式会社小室鉄建の社員向けの、Claude の初期設定です。
社内向けのため、社員以外の方が使うことは想定していません。

## 使い方

スタートボタンから「PowerShell」（管理者ではない普通の方）を開き、次の1行を貼って Enter を押します。

```
irm https://raw.githubusercontent.com/komuro-tekken/ksw-setup/main/setup.ps1 | iex
```

途中で止まっても、同じ1行をもう一度貼れば、終わった所を飛ばして続きから進みます。

## 配る前に管理者がやること

- Claude の管理画面（Organization settings > Members）から、社員の会社メールにチームへの招待を送り、席を割り当てる
- 同じ管理画面の Connectors で、Notion・Gmail・Google カレンダー・Google ドライブの4つをチームに追加する
- 同じ管理画面で、Claude in Chrome をオンにする
- GitHub の組織への招待を、社員の会社メールに送る

チームに入るための共有リンクは、この置き場には書きません。

## 何をするか

- 道具を入れる前に、準備ができているかを確かめる（Claude のアカウントとチーム・会社のメール・GitHub の招待を本人に聞き、インターネット・空き容量・管理者の権限を自動で見る）。足りなければ何も入れずに止まり、やることを一覧で出す
- Git・GitHub CLI・Python を入れる（「はい」を押す確認が1回出ます）
- Google Chrome が無ければ、同じ1回の確認の中で入れる
- Claude Code と Orca を入れる
- 見積・図面の道具が使う部品（openpyxl・Pillow・PyMuPDF）を入れる
- Claude と GitHub のログインを、本人がブラウザで行う（このスクリプトはパスワードを扱いません）
- Claude が会社のチーム（Team）の席で入ったかを確かめる。個人の契約で入っていたら、ログインし直してもらう
- Chrome で Claude in Chrome の拡張機能のページを開き、本人が追加して、Claude と同じ組織（KOMURO STEEL WORKS）でログインする。できなければ、続きの中で Claude が案内する
- 会社の非公開の置き場から、共通ルールとスキルを取ってきて Claude に組み込む（置き場所は `%USERPROFILE%\KSW-AI`。前の名前の `小室鉄建Claude` で入れた人は、KSW-AI へ移す。プロフィールもそのまま移る）
- デスクトップとスタートメニューに「業務フロー」のアイコンを作る
- Orca に「KSW-AI」を登録して開く（前の名前の「小室鉄建Claude」の登録は一覧から外す）

続きの設定（本人のこと・連携）は、Orca の中の Claude が質問しながら進めます。

## 置いているもの

- `setup.ps1` … 初期設定のスクリプト（これだけ）

鍵・会社のルール・個人の情報は、この置き場には置きません。
記録は各自のパソコンの `%USERPROFILE%\.komuro-claude\setup.log` に残ります。
