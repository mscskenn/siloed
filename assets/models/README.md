# Edge detection model (Task 12)

The page-corner detector (`lib/ai/edge_detector.dart`) runs this model on the phone. It is public and free to use,
but at 83 MB it is NOT tracked in git (`.gitignore` has `/assets/models/*.onnx`). The pubspec lists the exact file,
so a build without it fails. If you ever want it in git, run `git add -f assets/models/<file>`.

| | |
|---|---|
| Model | DocAligner by DocsaidLab, heatmap model `fastvit_sa24_h_e_bifpn_256_fp32` |
| Release | `docaligner-1.1.1-fastvit-sa24-7f9f5a89` |
| File | `fastvit_sa24_h_e_bifpn_256_fp32.onnx` |
| Size | 83,084,930 bytes |
| SHA-256 | `7f9f5a8935b2eb22b3ee0245d34996063f54562df390d34714af2d76928695bc` |
| License | Apache-2.0 (code and weights, docsaid.org) |
| Input | `img` float32 `[1, 3, 256, 256]`, BGR, values / 255 |
| Output | `heatmap` float32 `[1, 4, 128, 128]`, channels TL, TR, BR, BL |

Copy command (from the repo root, Git Bash), from the download kept in the git-ignored `private/` folder:

    cp private/models_download/docaligner/fastvit_sa24_h_e_bifpn_256_fp32.onnx assets/models/

`test/ai/model_asset_test.dart` checks that the file exists and that its SHA-256 matches.
