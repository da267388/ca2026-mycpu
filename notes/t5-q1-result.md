# T5 Measured vs. Predicted Comparison: `qrcode-table-L` (`Stall` vs. `Forward`, `RAM_WAIT = 0`)

On `Forward`, every HPM counter and `hpm_cycles` matched the prediction with **zero error** (even inner `cycles = 1,145,968` matched the 2-store boundary adjustment exactly). On `Stall`, all bus-related counters (`hpm6`, `hpm7`, `hpm5`) also matched with zero error, while **`hpm4` (`LoadUseStall`) dropped by `3,984` cycles**, putting total cycles `0.27%` below prediction (`CPI = 2.363` vs. predicted `2.369`).

---

## 1. Event-by-Event Comparison (`rv32im_zicsr`, `qrcode-table-L`)

### (A) `Forward` (Chosen Variant) — Exact Zero-Error Match

| Metric | T4 Baseline (`0 / 0`) | T5 Predicted | T5 Measured | Error (Meas − Pred) | T5 − T4 ($\Delta\text{CPI}$) |
| --- | --- | --- | --- | --- | --- |
| **`hpm_instret`** | `630,138` | `630,138` | **`630,138`** | `0` | `0` (`0.000`) |
| **`hpm1` (DividerBusy)** | `92,174` | `92,174` | **`92,174`** | `0` | `0` (`0.000`) |
| **`hpm2` (TakenBranch)** | `83,410` | `83,410` | **`83,410`** | `0` | `0` (—) |
| **`hpm4` (LoadUseStall)** | `43,334` | `43,334` | **`43,334`** | **`0`** | `0` (`0.000`) |
| **`hpm5` (FlushBubble)** | `166,820` | `166,820` | **`166,820`** | **`0`** | `0` (`0.000`) |
| **`hpm6` (InstructionWait)** | `0` | `83,410` | **`83,410`** | **`0`** | `+83,410` (`+0.132`) |
| **`hpm7` (DataWait)** | `0` | `130,082` | **`130,082`** | **`0`** | `+130,082` (`+0.206`) |
| **`hpm8` (Other)** | `34` | `34` | **`34`** | **`0`** | `0` (`0.000`) |
| **`hpm_cycles`** | `932,500` | `1,145,992` | **`1,145,992`** | **`0` (`0.000%`)** | `+213,492` (`+0.339`) |
| **`cycles`** (`instret = 630,122`) | `932,478` | `1,145,970` *(adj. `1,145,968`)* | **`1,145,968`** | **`-2`** *(adj. **`0`**)* | `+213,490` (`+0.339`) |
| **`CPI`** | `1.480` | `1.819` | **`1.819`** | **`0.000`** | **`+0.339` (`+22.9%`)** |

### (B) `Stall` (Assigned Variant) — Exact Bus Counters, `-3,984` on `hpm4`

| Metric | T4 Baseline (`0 / 0`) | T5 Predicted | T5 Measured | Error (Meas − Pred) | T5 − T4 ($\Delta\text{CPI}$) |
| --- | --- | --- | --- | --- | --- |
| **`hpm_instret`** | `630,138` | `630,138` | **`630,138`** | `0` | `0` (`0.000`) |
| **`hpm1` (DividerBusy)** | `92,174` | `92,174` | **`92,174`** | `0` | `0` (`0.000`) |
| **`hpm2` (TakenBranch)** | `83,410` | `83,410` | **`83,410`** | `0` | `0` (—) |
| **`hpm4` (LoadUseStall)** | `390,408` | `390,408` | **`386,424`** | **`-3,984` (`-1.02%`)** | **`-3,984` (`-0.006`)** |
| **`hpm5` (FlushBubble)** | `166,820` | `166,820` | **`166,820`** | **`0`** | `0` (`0.000`) |
| **`hpm6` (InstructionWait)** | `0` | `83,410` | **`83,410`** | **`0`** | `+83,410` (`+0.132`) |
| **`hpm7` (DataWait)** | `0` | `130,082` | **`130,082`** | **`0`** | `+130,082` (`+0.206`) |
| **`hpm8` (Other)** | `34` | `34` | **`34`** | **`0`** | `0` (`0.000`) |
| **`hpm_cycles`** | `1,279,574` | `1,493,066` | **`1,489,082`** | **`-3,984` (`-0.27%`)** | `+209,508` (`+0.333`) |
| **`cycles`** (`instret = 630,122`) | `1,279,552` | `1,493,044` *(adj. `1,493,042`)* | **`1,489,058`** | **`-3,986`** *(adj. **`-3,984`**)* | `+209,506` (`+0.333`) |
| **`CPI`** | `2.031` | `2.369` | **`2.363`** | **`-0.006`** | **`+0.332` (`+16.4%`)** |

> **Event Partition Verification:**
> * `Forward`: $630{,}138 + 92{,}174 + 43{,}334 + 166{,}820 + 83{,}410 + 130{,}082 + 34 = \mathbf{1{,}145{,}992} = \text{hpm\_cycles}$.
> * `Stall`: $630{,}138 + 92{,}174 + 386{,}424 + 166{,}820 + 83{,}410 + 130{,}082 + 34 = \mathbf{1{,}489{,}082} = \text{hpm\_cycles}$.
> * The inner/outer boundary difference (`hpm_cycles - cycles`) rose by exactly `+2` (`22 → 24`) on both variants, confirming the 2 boundary RAM stores.
>
>

---

## 2. RTL Mechanism Behind the Discrepancy: Why `Stall` Loses `3,984` `hpm4` Cycles While `Forward` Loses Zero

The `-3,984` difference is a genuine microarchitectural overlap enabled by **`ex_free` allowing ID to overwrite a bubble in EX** (`4-pipeline/CPU.scala`):

```scala
val ex_free  = !ex.valid || (ex_done && mem_free)
val id_issue = head.valid && ex_free && !hazard.io.stall && ...

```

### (1) Why `Stall` Absorbs `LoadUseStall` Bubbles (`Δhpm4 = -3,984`)

Consider the instruction sequence **`I0 (writes rd) → I1 (independent RAM load/store) → I2 (reads I0.rd, independent of I1)`**:

* **Cycle $t$:** `I0` is in MEM (about to commit), `I1` (RAM `lw`/`sw`) is in EX, and `I2` is in ID.
* With no forwarding, `Stall` sees `I0` in MEM (`depMem = true`) and asserts `hazard.io.stall`.
* At the clock edge, `I0` moves to WB, `I1` enters MEM, a **`LoadUseStall` bubble** (`!ex.valid`) is inserted into EX, and `I2` stays in ID.


* **Cycle $t + 1$:** `I0` is now in WB (write-through to ID), so `I2`'s hazard clears (`hazard.io.stall = false`), while `I1` executes its RAM access in MEM.
* **In T4 (`D_WAIT = 0`):** `I1` commits immediately (`mem_free = true`), so the `LoadUseStall` bubble advances into MEM and is charged as **`1` cycle of `hpm4`** in cycle $t + 2$.
* **In T5 (`RAM_WAIT = 0`, effective `D_WAIT = 1`):** `I1` stalls MEM for 1 cycle (`!mem_free`, charged to **`hpm7`**). Because EX holds a bubble (**`!ex.valid == true`**), **`ex_free` remains `true`** and **`id_issue` asserts**. At the clock edge, `I1` stays in MEM while **`I2` issues directly into EX and overwrites the `LoadUseStall` bubble**—completely absorbing that bubble behind `I1`'s 1-cycle `hpm7` stall.



This pattern occurs **`3,984` times** in `qrcode-table-L`, explaining the entire `-3,984` cycle reduction in `Stall`.

### (2) Why `Forward` Keeps `Δhpm4 = 0` Strictly

In `Forward`, a `LoadUseStall` bubble is only inserted into EX when the instruction in EX (`I1`) **is itself the load/CSR that `I2` depends on** (`depEx && io.ex.late`):

* On the next cycle, the instruction stalling MEM (`io.mem.waits = true`) is **`I1` itself**.
* `HazardUnit`'s `depMem && io.mem.late && io.mem.waits` term stays high, **blocking `I2` in ID (`id_issue = false`)** so it cannot overwrite the bubble in EX.
* Once `I1` commits (`mem_free = true`), the `LoadUseStall` bubble always advances into MEM and is counted in `hpm4`.

This structural contrast holds consistently across all `rv32im_zicsr` benchmarks in `t5.csv`:

| Benchmark (`rv32im_zicsr`) | `Stall` `hpm4` Change (T5 − T4) | `Forward` `hpm4` Change (T5 − T4) |
| --- | --- | --- |
| **`dhrystone`** | `-1,500` (`119,500 → 118,000`) | **`0`** (`11,500 → 11,500`) |
| **`duremark`** | `-22,065` (`405,503 → 383,438`) | **`0`** (`59,183 → 59,183`) |
| **`qrcode-table-L`** | **`-3,984`** (`390,408 → 386,424`) | **`0`** (`43,334 → 43,334`) |
| **`qrcode-bitwise-L`** | `-3,864` (`428,072 → 424,208`) | **`0`** (`42,373 → 42,373`) |

---

## 3. Summary Comparison (`Stall` vs. `Forward`)

| Comparison Item | T4 Baseline | T5 Predicted | T5 Measured |
| --- | --- | --- | --- |
| **Bus Stall Counters (`hpm6` / `hpm7`)** | `0` / `0` | `83,410` / `130,082` | **`83,410` / `130,082`** (exact) |
| **Total Cycle Increase (T5 − T4)** | — | `+213,492` each | `Forward`: **`+213,492`**; `Stall`: **`+209,508`** (`3,984` `hpm4` absorbed) |
| **`Stall − Forward` Cycle Gap** | `347,074` | `347,074` | **`343,090`** (narrowed by `3,984`) |
| **`Forward` Speedup over `Stall`** | `1.372×` | `1.303×` | **`1.299×`** |

*(As a cross-check on `EarlyBranch` in the same CSV: `hpm6 = 83,410`, `hpm7 = 130,082`, and `hpm4 = 106,436` all match the model, while `hpm5` drops by `-7,851` to `75,559` because ID-resolved redirects overlap with a preceding 1-cycle `D_WAIT`—confirming that `hpm5` absorption occurs only in `EarlyBranch`, not in `Stall` or `Forward`.)*
