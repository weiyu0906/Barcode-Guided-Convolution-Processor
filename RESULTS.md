# Results

I submitted O175 v1 as a baseline and replaced it with O192 v2 after verifying the new build on ADFP. The final submission reduced the measured area–time product by **3.97%**. The largest contribution came from a **3.15%** reduction in total cell area.

## ADFP measurements

| Submission | Total cell area (µm², including SRAM) | Reporting period (ns) | Scored cycles | Area × time (µm²·ns) |
|---|---:|---:|---:|---:|
| O175 v1 | 561,067.413730 | 2.484 | 4,195 | 5,846,535,656.683817400 |
| O192 v2 | 543,417.849929 | 2.470 | 4,183 | 5,614,598,659.644927290 |

The metric multiplies total cell area by the combined execution time of four scored workloads. For v2, those workloads took 1,044, 1,044, 1,046, and 1,049 cycles. At 2.470 ns, that gives **10,332.01 ns**, excluding image loading. Synthesis and scored simulation for v2 both used the 2.470 ns period.

## Design decisions

I started with a single multiply–accumulate unit, then moved to four output lanes to reduce the cycle count. Once the cycle count was close to its final value, I focused on how those lanes were fed. Reading vertical stripes from eight SRAM banks let adjacent convolution windows reuse pixels, and reorganizing partial-product reduction and sign correction helped reduce area.

For O192, I shared physical address counters across the four lanes and shortened the startup schedule. The final version saved **12 scored cycles** and **17,649.56 µm²** compared with v1 on ADFP.

## Verification

Verification covered the public test cases, independent functional and reset regressions, gate-level simulation with maximum SDF delays, and static timing analysis. Additional testing reproduced a barcode-decoding limitation when an image contains both a valid barcode and a complete ten-row frame with an unsupported configuration. In those cases, the processor reported the wrong configuration.
