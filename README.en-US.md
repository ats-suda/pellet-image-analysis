# MATLAB Pellet Image Analysis

[日本語](README.md)

A reproducible case study in measuring pellet dimensions from photographs with a visible ruler. The three MATLAB scripts produce individual measurements, descriptive statistics, distributions, and numbered outlines overlaid on the input photo.

The MATLAB code and documentation were developed with ChatGPT (Codex). The Codex model used was GPT-6.2 Sol, with medium reasoning effort.

## Run the examples

Tested with MATLAB R2026a, Image Processing Toolbox, and Signal Processing Toolbox. The side-view scripts use `findpeaks` for the vertical grid calibration.

From the repository root in MATLAB:

```matlab
addpath('src')
measure_pellet_top_01()
measure_pellet_sides()
measure_pellet_edges()
```

The scripts read the bundled photos in [examples/images](examples/images) and write to `results/`. The [reference outputs](examples/outputs) were generated with the same scripts. They represent the three bundled photographs.

To set the input and output paths explicitly:

```matlab
measure_pellet_top_01('examples/images/pellet_top_01.jpg', 'results/top')
measure_pellet_sides('examples/images', 'results/original-side')
measure_pellet_edges('examples/images', 'results/revised-side')
```

## What is measured

| Input example | Measurements | Method |
| --- | --- | --- |
| [Top view](examples/images/pellet_top_01.jpg) | Maximum and minimum Feret diameter, equivalent circular diameter, projected area | Localizes the ruler ticks, segments silhouettes by color, and uses watershed separation where pellets touch. |
| [Original side view](examples/images/pellet_side_01.jpg) | Projected thickness, maximum width, projected area | Calibrates the two axes with the ruler and cutting mat, then traces the side silhouettes near the tray. |
| [Revised side view](examples/images/pellet_edge_01.jpg) | Projected thickness, maximum width, projected area | Uses the same side-view dimensions with the pellets positioned away from the tray edge. |

The projected thickness is the minimum Feret diameter, or the smallest distance between parallel lines enclosing the visible side silhouette. The revised setup makes that silhouette easier to separate from the tray. The reported dimensions depend on how the pellet is oriented and how the image is taken. A physical reference measurement and repeated photographs can be used to establish measurement accuracy before applying acceptance limits.

Each CSV row can be traced to its label in the overlay. Side-view CSVs retain excluded appearances and their reasons. If the same pellet appears in more than one photo, the pooled summary counts each appearance.


## Interpreting the results

- In the side-view summary CSV, `Visible` is the number of pellet candidates configured in the script. `Measured` is the number that produced a usable measurement. A photo with zero measurements generates a warning, and its summary statistics are `NaN`.
- The script warns if it cannot calibrate the vertical axis from the mat grid. In that case it uses the ruler scale for both axes and records `GridIntervals = 0` in the summary CSV. If accuracy matters, repeat the measurement with a photo that shows a readable grid.
- `SensitivityRange_mm` is the difference between the maximum and minimum projected thickness across the nominal settings and runs that change the threshold or tray boundary one at a time. If any of those runs lacks a usable result, the range is `NaN`. This range does not quantify repeatability across photos or overall measurement uncertainty.

## Run the tests

Run `runtests('tests')` from the repository root. The tests compare the bundled photos' measurements with the reference outputs and cover a change in side-image aspect ratio, missing mat grid lines, and zero usable measurements. We used MATLAB MCP Server to run the analysis. For the post-release code review, we used MathWorks' published MATLAB Agentic Toolkit review skill, Code Analyzer, and MATLAB test execution.

## Adapting the scripts to other photos

Start with one photo so you can check the settings before processing a series. Keep your original photo in a separate input folder and make a copy of the script before changing its photo-specific settings.

### Measure thickness from a side view

1. **Take the photo.** Stand the pellets on edge in a single row, with small gaps between pellets and between the pellets and the tray. Place the ruler close to the pellets and photograph the mat from as directly overhead as possible, keeping the 10–120 mm ruler marks and the mat grid visible. Start with [`measure_pellet_edges.m`](src/measure_pellet_edges.m) for pellets spaced away from the tray, or [`measure_pellet_sides.m`](src/measure_pellet_sides.m) for pellets lined up against its edge.
2. **Read the coordinates.** For the revised side-view script, place one photo named `pellet_edge_01.jpg` in your input folder and update the settings for photo 1. Orient the image so the ruler is above the pellets and its labels increase from left to right. Read positions from the same **1,400 × 1,050 pixel (width × height)** preview used by the script. Once the oriented photo is in `I`, you can use:

   ```matlab
   J = imresize(I, [1050 1400]);
   imshow(J)
   [x, y] = ginput;   % Click the points in order, then press Enter
   round([x y])
   ```

3. **Update the photo settings.** Enter the horizontal positions of the 10, 20, …, 120 mm marks in `rulerX`, and the horizontal positions of the pellet centers from left to right in `centers`. Adjust `offset`, the starting row of the crop, so the crop includes the whole pellet row and leaves out the ruler. Select the part of the mat grid used for vertical calibration in `matVerticalScale`. If the pellets are lined up against a tray, also update `trayX` and `trayY`. The `trayY` values are relative to the top of the crop. Use left-to-right pellet numbers in `faceOn` and `clipped` to flag pellets that show their flat face or extend beyond the photo.
4. **Inspect the overlay before using the statistics.** Run the script with your input and output folders, then open `*_overlay.png`. Check that each pellet you intend to measure has one outline and that the outline excludes shadows and tray edges. Match the number in the overlay to `Pellet_ID` in the individual measurements CSV to inspect exclusions or unusual measurements in the photo.

### Measure width or area from a top view

Use [`measure_pellet_top_01.m`](src/measure_pellet_top_01.m). Its reference image size is **3,669 × 2,752 pixels (width × height)**. Enter the horizontal positions of the 10–130 mm marks in `nominal`, then adjust the vertical search band for the ruler ticks and the pellet crop defined by `xBounds` and `yBounds`. If several pellets share one outline in the overlay, mark their centers as `[x y]` pairs in `clusterCenters`. The bundled example marks four pellets. If you have no pellets to separate manually, set `clusterCenters` to `zeros(0,2)`.

## Acknowledgments

We thank the ChatGPT for Academic Researchers program for providing access to OpenAI tools.
