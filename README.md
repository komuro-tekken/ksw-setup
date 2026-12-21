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

- Git・GitHub CLI・Python を入れる（「はい」を押す確認が1回出ます）
- Claude Code と Orca を入れる
- 見積・図面の道具が使う部品（openpyxl・Pillow・PyMuPDF）を入れる
- Claude と GitHub のログインを、本人がブラウザで行う（このスクリプトはパスワードを扱いません）
- Claude が会社のチーム（Team）の席で入ったかを確かめる。個人の契約で入っていたら、ログインし直してもらう
- 会社の非公開の置き場から、共通ルールとスキルを取ってきて Claude に組み込む
- デスクトップとスタートメニューに「業務フロー」のアイコンを作る
- Orca に「小室鉄建Claude」を登録して開く

続きの設定（本人のこと・連携）は、Orca の中の Claude が質問しながら進めます。

## 置いているもの

- `setup.ps1` … 初期設定のスクリプト（これだけ）

鍵・会社のルール・個人の情報は、この置き場には置きません。
記録は各自のパソコンの `%USERPROFILE%\.komuro-claude\setup.log` に残ります。
