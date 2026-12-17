# 音（効果音・BGM）

- 効果音17個：**Higgsfield**（Mirelo Text to Audio）で作り、切り出し・音量そろえをしたもの
- BGM 3曲：**Stable Audio**（Stability AI の API、`stable-audio-3`）で作り、拍に合わせてループにしたもの

ゲームで鳴らすには、Roblox にアップロードして、その ID を `MafiaConfig` の `Config.AudioIds` に書きます。
ID が 0 のあいだ、効果音は Roblox に最初から入っている音で代わりに鳴り、BGM は鳴りません（ゲームは普通に動きます）。

## アップロードするのは4つだけ

| ファイル | Config.AudioIds の名前 | 中身 |
|---|---|---|
| `sfx_sheet.ogg` | `sfx_sheet` | 効果音17個を1本につないだもの（24秒）。ゲームは音ごとにその部分だけを鳴らす |
| `music/bgm_city.ogg` | `bgm_city` | 夜の街（いつもの曲）。和風トラップ・90BPM |
| `music/bgm_war.ogg` | `bgm_war` | 突撃・危ないできごと・ケンカの最中。140BPM |
| `music/bgm_hq.ogg` | `bgm_hq` | 自分の事務所の中。ローファイのシティポップ・80BPM |

`sfx/*.ogg` は同じ効果音を1つずつに分けたものです。1つだけ別の音に差し替えたい時は、その1つを上げて
`Config.AudioIds` のその名前（例：`pistol`）に ID を書くと、シートより優先されます。

### Studio でアップロードする

1. Studio の **View → Asset Manager** を開き、**Bulk Import**（上の矢印のボタン）で上の4つのファイルを選ぶ
   （または Creator Hub の **Creations → Development Items → Audio → Upload Asset**）
2. 審査（モデレーション）が終わるまで少し待つ
3. それぞれの音を右クリック → **Copy Asset ID**
4. `MafiaConfig` の `Config.AudioIds` に貼る：

```lua
Config.AudioIds = {
	sfx_sheet = 1234567890,
	...
	bgm_city = 2345678901,
	bgm_war = 3456789012,
	bgm_hq = 4567890123,
}
```

プレイスファイルを使っている場合は、スクリプトの中で同じ所を書き換えるか、リポジトリで
`python3 dev-tools/audio/set_ids.py sfx_sheet=1234567890 bgm_city=2345678901 bgm_war=3456789012 bgm_hq=4567890123`
を実行してから `python3 dev-tools/build_mafia_rbxlx.py . JapaneseMafia_Prototype.rbxlx` で作り直します。

> アップロードの上限：Roblox の案内では、本人確認なしの人は30日で10個（本人確認ありは100個以上）。4つなら足ります。

### 自動でアップロードする（Open Cloud）

Roblox の Open Cloud の API キー（Assets API の Read と Write）があれば、
`ROBLOX_API_KEY=... python3 dev-tools/audio/upload_roblox.py --user <自分のユーザーID>` で4つを上げて、ID を設定に書き込みます。
（まだ本物のキーで試していないので、最初の1つの結果を確かめてから続けてください）

## ゲームの中での鳴り方

| 場面 | 音 |
|---|---|
| 素手で振る / 当たる / 5発目の蹴り | `fist_swing` / `fist_hit` / `heavy_hit` |
| 木刀・刀で振る / 当たる / 3発目 | `blade_swing` / `blade_hit` / `heavy_hit` |
| 受け流し | `parry` |
| ダッシュ | `fist_swing`（低め） |
| 刀を構える | `draw` |
| ピストル / リボルバー | `pistol` / `revolver` |
| 弾込め・銃を抜く | `reload` |
| お金が入る・買う | `cash` |
| 店を取る・突撃を守り切る・盃の儀式 | `claim` |
| 昇格 | `rankup` |
| 街のできごと・盃の誘い | `hyoshigi`（危ないできごとは `alarm`） |
| 突撃の予告・店の非常ベル | `alarm` |
| 倒れる / 裏切られる | `ko` / `heavy_hit` |
| ボタン | `ui` |

場所で鳴らす音は、毎回ほんの少し高さを変えて、同じ音の繰り返しに聞こえないようにしています。

BGM は、いつもは `bgm_city`。突撃の予告・突撃中・危ないできごと（殴込）・殴ったり殴られたりしてから10秒間は `bgm_war`、
自分の金庫から34スタッド以内は `bgm_hq` に、1.6秒かけて切り替わります。止めた曲は続きから流れます。
曲の頭（イントロ）は最初の1回だけで、そのあとは `Config.MusicLoops` の範囲をくり返します。
画面右上の **MUSIC: ON / OFF** で止められます。音量は `Config.MUSIC_VOLUME`（0.3）。

## ファイル

- `preview/` … **聞く用の MP3**（iPhone・Windows でもそのまま再生できる）。`sfx_all.mp3` は効果音17個を順に並べたもの。
  `.ogg` は iPhone などで開けないことがあるので、聞く時はこちら。アップロードには `.ogg` を使う
  （MP3 は頭に短い無音が入って、効果音シートの位置やループの継ぎ目が少しずれるため）
- `sfx/` … 効果音（モノラル・Ogg）。`sfx_sheet.ogg` と `sfx_sheet.json`（シートの中の位置）
- `music/` … BGM（ステレオ・Ogg）。`music_loops.json`（ループの範囲）
- `raw/` … 生成したままの音（効果音は mp3、BGM は Ogg q8 で保存）

## 作り直す・増やす

- 効果音：`dev-tools/audio/sfx.json` にプロンプト・Higgsfield のジョブ ID・切り出す範囲（`edit`）があります
- BGM：`dev-tools/audio/music.json` にプロンプトとシード。`STABILITY_API_KEY=... python3 dev-tools/audio/stable_audio.py <id>` で生成（1曲 8 クレジット）
- 加工：`python3 dev-tools/audio/process.py`（ffmpeg と numpy が必要）。シートの位置とループの範囲が変わったら、
  `Config.SfxSheet` / `Config.MusicLoops` も同じ値にします（`dev-tools/sim/run_all.sh` が食い違いを知らせます）
- 確かめ方：耳で聞けない環境で作ったので、スペクトログラムと音量の変化で選びました。BGM のループはテンポを測って、
  街と事務所の曲は32小節、抗争の曲は41小節ちょうどで戻るようにしています。聞いてみて変な音があれば、名前を教えてください。
