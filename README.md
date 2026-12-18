# Barcode-Guided Convolution Processor

I designed this Verilog processor for a computer-aided VLSI design course. It decodes a barcode embedded in a 64 × 64 grayscale image to select the kernel size and weight precision, then performs single-channel convolution on the image. It supports 3 × 3, 4 × 4, and 5 × 5 kernels with either 4-bit or 8-bit weights. This repository contains the RTL from my final submission, O192 v2.

## Architecture

The processor stores the image across eight SRAM banks. It reads vertical stripes to supply four convolution lanes, which reuse pixels from overlapping windows. The datapath forms Booth partial products and reduces them with 4:2 compressors. For 4 × 4 and 5 × 5 kernels with 8-bit weights, it processes the low and high weight portions in separate phases.

| RTL source | Responsibility |
|---|---|
| [core.v](rtl/core.v) | Top-level integration and SRAM banks |
| [hw3_frontend.v](rtl/hw3_frontend.v) | Image and weight input, plus configuration dispatch |
| [hw3_barcode.v](rtl/hw3_barcode.v) | Barcode detection and mode decoding |
| [hw3_c4_engine.v](rtl/hw3_c4_engine.v) | SRAM reads, convolution windows, and output scheduling |
| [hw3_dot25.v](rtl/hw3_dot25.v) | Partial-product generation, reduction, and output quantization |

The top-level module is `core`. Building or simulating the design requires compatible models for the `sram_512x8` SRAM and `CMPR42X1` compressor.

## Final result

O192 v2 used a **2.470 ns** clock period and **543,417.85 µm²** of total cell area, including SRAM. Its measured area–time product was **5.615 billion µm²·ns**, a **3.97%** reduction from my first submission on ADFP. [Performance breakdown and validation](RESULTS.md)
