# MATLABによるペレット画像計測

[English (US)](README.en-US.md)

定規が写ったペレット写真から、寸法を計測するMATLABの実例です。上面と側面の写真から粒ごとの測定値を求め、統計表、分布グラフ、番号付きの輪郭画像を出力します。

本リポジトリのMATLABコードとドキュメントは、ChatGPT（Codex）を用いて作成しました。作成時に使用したCodexのモデルはGPT-6.2 Solで、推論設定は「中」です。

## 実行方法

MATLAB R2026aで動作確認済みです。Image Processing ToolboxとSignal Processing Toolboxが必要です。側面の解析では、方眼の間隔を求める際にSignal Processing Toolboxの `findpeaks` を使います。

MATLABでこのリポジトリのルートに移動し、次を実行します。

```matlab
addpath('src')
measure_pellet_top_01()
measure_pellet_sides()
measure_pellet_edges()
```

引数を省略すると、[サンプル画像](examples/images)を読み込み、`results/` に出力します。[出力例](examples/outputs)には、付属のサンプル画像を実際に解析したCSVとPNGを収録しています。

入力先と出力先は引数でも指定できます。

```matlab
measure_pellet_top_01('examples/images/pellet_top_01.jpg', 'results/top')
measure_pellet_sides('examples/images', 'results/original-side')
measure_pellet_edges('examples/images', 'results/revised-side')
```

## 測定内容

| 写真 | 測定項目 | 方法 |
| --- | --- | --- |
| [上面](examples/images/pellet_top_01.jpg) | 最大・最小フェレ径、円相当径、投影面積 | 定規で縮尺を求め、色で輪郭を抽出します。接触した粒はウォーターシェッド法で分離します。 |
| [側面・トレー付近](examples/images/pellet_side_01.jpg) | 投影厚み、最大幅、投影面積 | 定規とマットの方眼で縦横の縮尺を求め、トレーに接する粒の輪郭を抽出します。 |
| [側面・撮影方法の改良後](examples/images/pellet_edge_01.jpg) | 投影厚み、最大幅、投影面積 | 粒をトレーから離して撮影し、重なりの少ない側面輪郭から計測します。 |

投影厚みには、側面の輪郭を挟む平行線の間隔のうち最も短い値（最小フェレ径）を使います。測定値は粒の向きや撮影条件の影響を受けます。品質管理の合否判定に使う場合は、実物の寸法との照合と、再撮影による再現性の確認が必要です。

CSVの個体番号は輪郭画像の番号に対応します。側面のCSVには除外した粒と理由も記録されます。複数の写真に同じ粒が写っている場合、全体集計では延べ測定数になります。

## 別の写真で使う場合

別の写真を解析するときは、まず1枚で試すと調整しやすくなります。元画像は別の入力フォルダーに置き、解析コードもコピーしてから、撮影条件に合う方を調整してください。

### 側面写真で厚みを測る

1. **撮影する。** ペレットを横向きにして1列に並べ、粒同士やトレーの縁から少し離します。定規は粒の近くに置き、10〜120 mmの目盛とマットの方眼が読めるよう、マットに対してできるだけ真上から撮ります。トレーから離せる場合は [`measure_pellet_edges.m`](src/measure_pellet_edges.m)、トレーの縁に沿って並べる場合は [`measure_pellet_sides.m`](src/measure_pellet_sides.m) が出発点になります。
2. **座標を調べる。** たとえば改良後の側面用スクリプトを使う場合、入力フォルダーにはまず `pellet_edge_01.jpg` の1枚を置き、コード内の写真番号1の設定を更新します。向きを補正して定規が上、10〜120 mmが左から右に並ぶ状態にし、設定と同じ **1400 × 1050 px（幅 × 高さ）** のプレビューで座標を読み取ります。次は、向きを補正した画像を `I` に入れた後の例です。

   ```matlab
   J = imresize(I, [1050 1400]);
   imshow(J)
   [x, y] = ginput;   % 必要な点を順にクリックし、Enterで終了
   round([x y])
   ```

3. **写真ごとの設定を更新する。** `rulerX` に10、20、…、120 mmの目盛の横座標を、`centers` に粒の中心の横座標を左から順に入れます。`offset` は粒を含む切り出し帯の開始位置です。帯の中に粒の上下の輪郭が収まり、定規が入らないよう調整します。縦方向の縮尺に使う方眼の範囲は `matVerticalScale` で指定します。トレーに沿って撮った場合は、トレーの縁を指定する `trayX` と `trayY` も更新します。`trayY` は切り出し帯の上端を基準にした縦座標です。正面が見えている粒や画像端で切れた粒は、左から数えた番号で `faceOn` や `clipped` に登録します。
4. **集計前に輪郭を確認する。** 入力フォルダーと出力先を引数で指定して実行し、まず `*_overlay.png` を開きます。測りたい粒にそれぞれ1つずつ輪郭が付き、影やトレーの縁が輪郭に含まれていないかを確認します。番号付きの輪郭と個別CSVの `Pellet_ID` を照らし合わせると、除外した粒や気になる測定値を元画像で確認できます。

### 上面写真で幅や面積を測る

[`measure_pellet_top_01.m`](src/measure_pellet_top_01.m) を使います。このスクリプトの座標の基準は **3669 × 2752 px（幅 × 高さ）** です。`nominal` に10〜130 mmの目盛の横座標を入れ、定規の目盛を探索する縦範囲と、粒を切り出す `xBounds`・`yBounds` を写真に合わせます。輪郭画像で複数の粒が一つにまとまっている場合は、その粒の中心を `clusterCenters` に `[x y]` の組で指定します。付属の写真では4粒を手動で指定しています。手動で分ける粒がない場合は、`clusterCenters` を `zeros(0,2)` に設定できます。

## 謝辞

ChatGPT for Academic Researchers programを通じてOpenAIのツールを利用できたことに感謝します。
