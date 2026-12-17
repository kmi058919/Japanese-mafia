# dev-tools（開発用・ゲームには入りません）

Roblox Studio なしでスクリプトを確かめるための道具です。遊ぶだけなら不要です。

- `sim/` … ニセRoblox（mock.luau）と、遊びの流れを自動で試すテスト
  - 実行: `LUAU=/path/to/luau ./sim/run_all.sh /path/to/japanese-mafia`
  - 最後に、各スクリプトの一番外側にローカル変数があと15個入るかも確かめます（Luau は200個まで。超えるとスクリプトが丸ごと動かない）。`luau-compile` が `luau` と同じフォルダにあること（別の場所なら `LUAU_COMPILE` で指定）
  - 最後に、`MafiaConfig` の `SfxSheet` / `MusicLoops` が `assets/audio/*.json` と同じかも確かめます
  - `bundle.py` がスクリプトとモックを1ファイルにまとめ、`luau` で実行します
  - `apidata.luau` は Roblox の API-Dump から `gen_api.py` で作った型チェック用データ
  - `h_pose.luau` … 素手・刀などの各動きのコマで関節の角度を書き出す（姿勢の確認用）
  - `h_looks.luau` … 全部の役の NPC に服を着せて scene.json に書き出す（服装の確認用）
  - `h_turf.luau` … 地元の店・宣戦布告・保護・預かり・抗争ラウンド・依頼のテスト
- `render/` … マップを three.js で描いて画像にする道具（h_dump.luau で書き出した scene.json を表示）。SurfaceGui の枠（`kind="f"`）も面に描きます
- `test_config.lua` … MafiaConfig の計算のテスト（`lua5.1 test_config.lua ../src/ReplicatedStorage/MafiaConfig.lua`）
- `audio/` … 音を作る・加工する・アップロードする道具（くわしくは `assets/audio/README.md`）
  - `sfx.json` / `music.json` … 効果音（Higgsfield）・BGM（Stable Audio）のプロンプトと切り出し範囲
  - `stable_audio.py` … Stability AI の API で BGM を生成（`STABILITY_API_KEY` が必要）
  - `process.py` … 切り出し・音量そろえ・効果音シート・拍に合わせた BGM ループを作る（ffmpeg と numpy）
  - `set_ids.py` … アップロードした音の ID を `Config.AudioIds` に書き込む
  - `upload_roblox.py` … Roblox Open Cloud で4つを上げて ID を書き込む（`ROBLOX_API_KEY` が必要・未検証）
- `build_mafia_rbxlx.py` … src から .rbxlx を作る（`python3 build_mafia_rbxlx.py .. ../JapaneseMafia_Prototype.rbxlx`）
