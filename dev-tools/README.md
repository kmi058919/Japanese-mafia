# dev-tools（開発用・ゲームには入りません）

Roblox Studio なしでスクリプトを確かめるための道具です。遊ぶだけなら不要です。

- `sim/` … ニセRoblox（mock.luau）と、遊びの流れを自動で試すテスト
  - 実行: `LUAU=/path/to/luau ./sim/run_all.sh /path/to/japanese-mafia`
  - `bundle.py` がスクリプトとモックを1ファイルにまとめ、`luau` で実行します
  - `apidata.luau` は Roblox の API-Dump から `gen_api.py` で作った型チェック用データ
- `render/` … マップを three.js で描いて画像にする道具（h_dump.luau で書き出した scene.json を表示）
- `test_config.lua` … MafiaConfig の計算のテスト（`lua5.1 test_config.lua ../src/ReplicatedStorage/MafiaConfig.lua`）
- `build_mafia_rbxlx.py` … src から .rbxlx を作る（`python3 build_mafia_rbxlx.py .. ../JapaneseMafia_Prototype.rbxlx`）
