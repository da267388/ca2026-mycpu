# T5-Q2 Measured vs. Predicted Comparison: `dhrystone` on `Forward` (`RAM_WAIT = 2`, `SYNC_READ = 1`)

The pre-run prediction closely matched the measured result: **total `hpm_cycles` error was only `-0.087%` (`-816` cycles) and CPI error was `-0.003` (`3.877` vs. predicted `3.880`)**, with all three core invariants (`hpm7`, `hpm5`, and `hpm4`) matching with zero error. The only notable surprise is that `hpm8` (`Other`) dropped completely to `0` across all 10 benchmarks.

---

## 1. Dhrystone Event-by-Event Comparison (`Forward`, `rv32im_zicsr`)

| Metric | T4 Baseline (`0 / 0`) | T5 (`RAM_WAIT = 0`) | T5-Q2 Predicted (`w2`) | T5-Q2 Measured (`w2`) | Error (Meas − Pred) | vs. T4 ($\Delta\text{CPI}$) | vs. T5 `w0` ($\Delta\text{CPI}$) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **`hpm_instret`** | `243,041` | `243,041` | `243,041` | **`243,041`** | `0` | `0` (`0.000`) | `0` (`0.000`) |
| **`hpm1` (DividerBusy)** | `0` | `0` | `0` | **`0`** | `0` | `0` (`0.000`) | `0` (`0.000`) |
| **`hpm2` (TakenBranch)** | `43,509` | `43,509` | `43,509` | **`43,509`** | `0` | `0` (—) | `0` (—) |
| **`hpm4` (LoadUseStall)** | `11,500` | `11,500` | `11,500` | **`11,500`** | **`0` (`0.000%`)** | `0` (`0.000`) | `0` (`0.000`) |
| **`hpm5` (FlushBubble)** | `87,018` | `87,018` | `87,018` | **`87,018`** | **`0` (`0.000%`)** | `0` (`0.000`) | `0` (`0.000`) |
| **`hpm6` (InstructionWait)** | `0` | `43,509` | `~311,870`<br><br>*(range `287k–341k`)* | **`311,082`** | **`-788` (`-0.25%`)** | **`+311,082`** (`+1.280`) | **`+267,573`** (`+1.101`) |
| **`hpm7` (DataWait)** | `0` | `96,503` | `289,509` | **`289,509`** | **`0` (`0.000%`)** | **`+289,509`** (`+1.191`) | **`+193,006`** (`+0.794`) |
| **`hpm8` (Other)** | `28` | `28` | `~28` *(est. `20–28`)* | **`0`** | **`-28`** | `-28` (`-0.000`) | `-28` (`-0.000`) |
| **`hpm_cycles`** | `341,587` | `481,599` | `~942,966`<br><br>*(range `918k–973k`)* | **`942,150`** | **`-816` (`-0.087%`)** | **`+600,563`** (`+2.471`) | **`+460,551`** (`+1.895`) |
| **`cycles`** (`instret = 243,020`) | `341,539` | `481,545` | `~942,900` | **`942,072`** | **`-828` (`-0.088%`)** | **`+600,533`** (`+2.471`) | **`+460,527`** (`+1.895`) |
| **`CPI`** | `1.405` | `1.982` | `~3.880`<br><br>*(range `3.78–4.00`)* | **`3.877`** | **`-0.003` (`-0.09%`)** | **`+2.471` (`+175.8%`)** | **`+1.895` (`+95.6%`)** |
| **Score (`DMIPS/MHz×1000`)** | `833` | `590` | — | **`302`** | — | **`-63.7%`** | **`-48.8%`** |

> **Event Partition Check:**
>
> $$243{,}041 + 0 + 11{,}500 + 87{,}018 + 311{,}082 + 289{,}509 + 0 = \mathbf{942{,}150} = \text{hpm\_cycles}$$
>
>
>
> The inner/outer window boundary delta (`hpm_cycles - cycles`) grew from `48` (T4) $\to$ `54` (T5 `w0`) $\to$ **`78`** (T5 `w2`), within 8 cycles of the `~70` estimate.

---

## 2. Event-by-Event Analysis

### (1) Zero-Error Match on All Three Invariants (`hpm7`, `hpm5`, `hpm4`)

* **`hpm7 = 289,509` (error `0`):** Exactly equals $3 \times 96{,}503$ (in fact, across all 10 benchmarks in `q2.csv`, `hpm7` is strictly $3\times$ that of `T5 (w0)` with zero error), confirming that every D-side RAM access pays exactly $1 + \text{RAM\_WAIT} = 3$ stall cycles.
* **`hpm5 = 87,018` (error `0`):** Remains strictly `2 × hpm2`, confirming that `Forward` gates `ex_redirect` on `mem_free` so `D_WAIT` masks zero `FlushBubble` cycles.
* **`hpm4 = 11,500` (error `0`):** Because a load holds MEM for 4 cycles while a dependent instruction arrives in ID after 3 cycles, `hazard.io.stall` still triggers and injects 1 `LoadUseStall` bubble once the load commits.

### (2) I-Port Accounting and Dual-Port Overlap (`hpm6 = 311,082`, error `-0.25%`)

* **Total runtime is governed by the non-pipelined I-port (3 cycles/word):**
* Useful instruction fetches account for $3 \times 243{,}041 = \mathbf{729{,}123}$ cycles (`77.4%` of total cycles).
* The remaining $\text{hpm\_cycles} - 729{,}123 = \mathbf{213{,}027}$ cycles correspond to **`1.632` equivalent wrong-path fetches per taken branch**, differing by just **`816` cycles** from the predicted $208{,}843 + 5{,}000 = 213{,}843$ cycles. This confirms the model that `~47%` of branches following a RAM access waste a second wrong-path fetch (`+6` cycles instead of `+3`).


* **Parallel I/D overlap saves over 200k cycles:**
* A naive no-overlap sum of the minimum EX-branch fetch bound (`859,650`) plus `hpm7` (`289,509`) would overestimate runtime at `1,149,159` cycles (`CPI = 4.728`).
* Measured runtime is only `942,150` cycles: dual-port I/D concurrency **overlapped and hid `207,009` cycles (`-0.852` CPI)**, shifting wait cycles from `hpm6` into `hpm7` rather than adding them on top of total cycles.



### (3) Why `hpm8` (`Other`) Drops from `28` to `0` Across All 10 Benchmarks

In `T4` and `T5 (RAM_WAIT = 0)`, consecutive `csrr` serialization instructions at the HPM window boundaries inject 2 `Other` bubbles each (`28` in `dhrystone`, `34` in `qrcode-*`, `52` in `duremark`). At `RAM_WAIT = 2`, **`hpm8` drops to exactly `0` across all 10 benchmarks** due to the 3-cycle fetch cadence interacting with `id_bubble` priority in `CPU.scala`:

```scala
id_bubble := Mux(
  !head.valid,
  fetch.io.gap,
  Mux(hazard.io.stall && !serial_wait && !behind_serial, HpmEvents.LoadUseStall.U, HpmEvents.Other.U)
)
```

1. **The 3-cycle fetch interval naturally covers the 2-cycle serialization window:** When the I-port delivers at most 1 word every 3 cycles, a `csrr` instruction enters EX on cycle $t$ and commits in MEM on cycle $t + 1$, while the next instruction does not appear at ID (`head.valid = true`) until cycle $t + 3$. By then both EX and MEM are already empty, so `serial_wait` and `behind_serial` never stall a valid instruction in ID.
2. **The 2 intermediate cycles are reclassified as `hpm6`:** During cycles $t$ and $t + 1$ while `behind_serial` is high, the fetch queue is empty (`!head.valid == true`). Because `id_bubble` evaluates `!head.valid` first, all 28 serialization cycles are emitted as `fetch.io.gap` (`InstructionWait` / `hpm6`) rather than `HpmEvents.Other`, driving `hpm8` to `0`.
