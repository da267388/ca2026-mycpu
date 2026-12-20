# T3-Q2 Result: The Tick Divisor (`TICK_DIVISOR = 52`)

## 1. `irqtrap`: Prediction vs. Measured

| Metric | `TICK_DIVISOR = 1` (Baseline) | `TICK_DIVISOR = 52` (Predicted) | `TICK_DIVISOR = 52` (Measured) | Error (Measured − Predicted) |
| :--- | :---: | :---: | :---: | :---: |
| **`cycles`** | `35,528` | `~628,500` (`627k–631k`) | **`627,981`** | **`-519`** (`-0.08%`) |
| **`instret`** | `31,550` | `~471,500` (`470k–474k`) | **`471,084`** | **`-416`** (`-0.09%`) |
| **`records` (`instret + traps`)** | `31,558` | `~471,500` | **`471,092`** | `-408` |
| **Cycles without a record (`cycles - records`)** | `3,970` | `~157,000` | **`156,889`** | `-111` |
| **Traps** | `8` | `8` | **`8`** | `0` |

### Analysis of the Minor Discrepancies

* **Sources of the `-519` cycle and `-416` `instret` errors:** Both measured values fall squarely inside the predicted ranges (`627k–631k` and `470k–474k`). The slight overestimate (under `0.1%`) comes from the rough margins used for non-overlapped fixed overhead (`4,500` cycles estimated vs. ~`4,000` cycles actual) and handler-entry drift across the 8 traps (`+400` cycles estimated).
* **Exact 8-record offset between `records` and `instret`:** The baseline figure `31,558` printed by `cosim-programs` is the total `records` count (`31,550 instret + 8 traps`). At `TICK_DIVISOR = 52`, the exact same 8-record difference holds: **`471,084 instret + 8 traps = 471,092 records`**. The remaining **`156,889`** cycles without a record (`627,981 - 471,092`) closely match the two `wfi` sleep intervals (~`156,000` cycles) plus divider stall cycles (e.g., during `printf`), confirming the breakdown.

---

## 2. Program Output Comparison

### `irqtrap` Output

* **Unchanged lines:**
  * `checksum: 88080046`
  * `ticks: 6`
  * `wfi: 2 more ticks, woken at least twice`
  * `mie: 00000000, mip.MTIP: 1, bad causes: 0`
* **Changed line (only one):**
  * `perf: 6 of 8 ticks landed in the checksum` → **`perf: 0 of 8 ticks landed in the checksum`**
* **Reason:** As analyzed in `/notes/t3-q2.md`, all functional output lines are independent of timer rate; only `in_work` drops to `0` because stretching each `PERIOD` to `78,000` cycles lets `checksum(3000)` finish long before the first interrupt arrives.

### `perf` Output

* **Measured result:** Output at `TICK_DIVISOR = 1` and `TICK_DIVISOR = 52` matches **line for line**, with identical totals (`cycles = 17,028`, `instret = 12,846`, `4,182` cycles without a record).
* **Reason:** As analyzed in `/notes/t3-q2.md`, `TICK_DIVISOR` affects only CLINT `mtime` and `mtip`. Because `perf` neither enables CLINT timer interrupts or `wfi` nor prints `time` CSR deltas (measuring only `mcycle`, `minstret`, and `mhpmcounter3..10`), its output and cycle counts remain completely unchanged.

---

## 3. Why `make cosim-programs TICK_DIVISOR=52` Still Passes 16/16

As analyzed in `/notes/t3-q2.md`, the RTL and golden model share the same `tickDivisor` configuration and compare complete deterministic retire traces record by record. Specifically, in the verification flow:

* **`3-csr-trap/Makefile` and `RetireLogCheck.scala`:** The `Makefile` passes `--tick=$(TICK_DIVISOR)` (`--tick=52`) to `RetireLogCheck`, which instantiates the golden model with the matching parameter via `T3.model(52)`.
* **Record-by-record alignment:** Every retire record logs the cycle's `mip` and timing state, keeping `T3.model(52)` and the hardware `Clint(52)` synchronized on `mtime` progression and interrupt boundaries. All `471,092` records of `irqtrap` and all 15 other programs match 100% (16/16 PASS).
