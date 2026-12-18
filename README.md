# Barcode-Guided Convolution Processor

這是我在 CVSD HW3 做的卷積處理器，這裡放的是最後交的 O192 v2。影像裡藏了一個條碼，電路會先從條碼讀出 kernel 大小和權重位寬，再對同一張圖做單通道卷積。支援 3×3、4×4、5×5 kernel，權重有 4-bit 和 8-bit 兩種。

我把影像分到八個 SRAM bank，沿著直向條帶讀資料。相鄰的四個輸出會用到同一批像素，所以我讓四路卷積一起算，也共用一部分讀取和位址控制。乘加電路用 Booth 部分積和 4:2 compressor，8-bit 模式中較大的 kernel 會分階段處理權重。

## RTL

| 檔案 | 在做什麼 |
|---|---|
| `rtl/core.v` | Top module，串接前端、SRAM 和卷積引擎 |
| `rtl/hw3_frontend.v` | 收影像和權重，將條碼解出的設定送給卷積引擎 |
| `rtl/hw3_barcode.v` | 找條碼、解出卷積設定 |
| `rtl/hw3_c4_engine.v` | 排 SRAM 讀取、組卷積視窗、控制輸出順序 |
| `rtl/hw3_dot25.v` | 四路乘加、部分積壓縮和輸出量化 |

Top module 是 `core`。要編譯或模擬這份 RTL，需要自行提供相容的 512×8 SRAM 和 4:2 compressor 模型。

最後在 ADFP 跑到 **2.470 ns**，面積 × 時間是 **56.15 億 μm²·ns**。我把 v1、v2 的數字和改版時的取捨記在 [成果.md](成果.md)。
