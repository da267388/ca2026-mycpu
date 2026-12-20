# T4-Q1 Result: Wait States (`EarlyBranch`, `I_WAIT = 3, D_WAIT = 2`)

## 1. Dhrystone: Prediction vs. Measured

| Metric | `0 / 0` Baseline | `3 / 2` Predicted | `3 / 2` Measured | Measured − Predicted | Change vs. `0 / 0` ($\Delta\text{CPI}$) |
| --- | --- | --- | --- | --- | --- |
| **`cycles`** | `321,538` | `~586,065` (`570k–615k`) | **`605,051`** | `+18,986` (`+3.2%`) | `+283,513` (`+88.2%`) |
| **`instret`** | `243,020` | `243,020` | **`243,020`** | `0` | `0` |
| **`CPI`** | `1.323` | `~2.412` (`2.35–2.53`) | **`2.490`** | `+0.078` | **`+1.167`** (`+88.2%`) |
| **`hpm1` (DividerBusy)** | `0` | `0` | **`0`** | `0` | `0` |
| **`hpm2` (Taken Branch)** | `43,509` | `43,509` | **`43,509`** | `0` | `0` |
| **`hpm3` (TrapTaken)** | `0` | `0` | **`0`** | `0` | `0` |
| **`hpm4` (LoadUseStall)** | `35,000` | `~35,000` | **`35,000`** | **`0`** | `0` (`+0.000`) |
| **`hpm5` (FlushBubble)** | `43,509` | $\le 43{,}509$ | **`23,009`** | `-20,500` | **`-20,500`** (`-0.084`) |
| **`hpm6` (InstructionWait)** | `0` | `~130,527` (`130k–155k`) | **`111,027`** | `-19,500` | **`+111,027`** (`+0.457`) |
| **`hpm7` (DataWait)** | `0` | `~134,000` (`122k–146k`) | **`193,006`** | `+59,006` | **`+193,006`** (`+0.794`) |
| **`hpm8` (Other)** | `32` | `~32` | **`28`** | `-4` | `-4` (`+0.000`) |
**hpm8 were falsely estimated as 9 in `/notes/t4-q1.md`.*

> **Event Partition Check:** Within the HPM measurement window (`hpm_cycles = 605,111`, `hpm_instret = 243,041`, which includes `21` extra instructions and `60` cycles for reading `mhpmcounter` at the boundaries), the mutually exclusive events sum exactly:
> $$243{,}041 + 0 + 35{,}000 + 23{,}009 + 111{,}027 + 193{,}006 + 28 = \mathbf{605{,}111}$$
> The individual $\Delta\text{CPI}$ contributions sum to $-0.084 + 0.457 + 0.794 = \mathbf{+1.167}$, matching $2.490 - 1.323 = +1.167$ exactly.

---

## 2. Event-by-Event Breakdown: Why Total CPI Hit the Range While Individual Events Offset

Measured `cycles` (`605,051`) and `CPI` (`2.490`) landed inside the predicted ranges (`570k–615k`, `2.35–2.53`), but the per-event breakdown reveals two opposing offsets that partially canceled each other (`+59,006` vs. `-40,000`):

### (1) `hpm7` (D-side Wait) $= 193{,}006$ (`+59,006` Above Rough Estimate)

* The measured value is an **exact even number**, $193{,}006 = 2 \times 96{,}503$, directly confirming the non-speculative access formula `hpm7 = D_WAIT × N_RAM_mem`.
* The gap came from estimating Dhrystone's memory instruction share at `25%–30%` (~`67,000` accesses) before counting the `0/0` retire log. In reality, RV32IM-compiled Dhrystone performs heavy stack and struct accesses totaling **`96,503` RAM loads/stores (`39.7%` of all instructions)**, adding **`+0.794` CPI** on its own as the single largest bottleneck.

### (2) `hpm5` Drops by `-20,500` and `hpm6` Sits `-19,500` Below $3 \times \text{hpm2}$ (`D_WAIT = 2` Absorbing Redirect Bubbles)

In `EarlyBranch`, whenever a **store or a branch-independent load** immediately precedes a taken branch or jump by 1 instruction (e.g., an epilogue `lw`/`sw` before `ret`/`jal`, or a loop-end `sw` before a branch):

1. **Cycle 0:** The load/store is in EX; the branch resolves taken in ID and asserts `fetch.io.redirect`.
2. **Cycle 1:** The load/store enters MEM and stalls for `D_WAIT` cycle 1 (charged to **`hpm7`**); the branch stalls in EX (`!ex_free`), **swallowing the `FlushBubble` (`hpm5`)** emitted by `Fetch` so it never enters EX.
3. **Cycle 2:** The load/store stalls for `D_WAIT` cycle 2 (charged to **`hpm7`**); the branch remains held in EX, **swallowing the first `InstructionWait` (`hpm6`) cycle** emitted by `Fetch`.
4. **Cycles 3–4:** The load/store commits and the branch moves into MEM, leaving only the remaining **2 `InstructionWait` cycles** to enter EX.

Thus, each back-to-back memory-then-redirect pair hides **1 `hpm5` bubble and 1 `hpm6` bubble** behind the 2 `hpm7` cycles (reducing the visible 4-cycle redirect refill penalty to 2 cycles):

* This overlap occurs **`20,500` times** in Dhrystone (**`47.1%`** of all `43,509` redirects), lowering `hpm5` by exactly `-20,500` (`43,509 → 23,009`).
* It simultaneously lowers the redirect-induced `hpm6` baseline from `130,527` to $130{,}527 - 20{,}500 = \mathbf{110{,}027}$. Measured `hpm6 = 111,027` therefore sits **`+1,000` cycles above** the overlap-adjusted baseline.

### (3) `hpm4` (LoadUseStall) $= 35{,}000$ (Zero Error) and `hpm8` $= 28$

* **`hpm4` is unchanged:** While a load waits in MEM for `D_WAIT`, `mem_free = 0` charges those cycles to `hpm7`. The `LoadUseStall` bubble waiting behind it in EX still advances into MEM after the load commits and is counted in `hpm4`, keeping the total strictly at `35,000`.
* **`hpm8` decreases slightly by `-4` (`32 → 28`):** Within the Dhrystone HPM window (zero traps, zero wfi, and well after reset fill), hpm8 (Other) comes solely from serialization stalls (serial_wait / behind_serial) around the boundary csrr instructions that read the mhpmcounter CSRs (hpm_instret - instret = 21). In CPU.scala, id_bubble checks !head.valid before serial_wait || behind_serial. At 0/0, head.valid stays high during those stalls so all 32 cycles are tagged Other. At 3/2, I_WAIT = 3 (and fetchDepth = 4 gaps) leaves the fetch queue empty (!head.valid) during 4 of those serialization cycles, reclassifying those 4 bubbles from hpm8 (Other) to fetch.io.gap (hpm6 / I-side wait).

---

## 3. Checking `fetchDepth = 4` Sufficiency Against Measured `hpm6`

From the earlier derivation, sustaining 1 inst/cycle on straight-line code requires $\text{fetchDepth}_{\min} = \text{I\_WAIT} + 2 = 5$, meaning **`fetchDepth = 4` is 1 slot short** (injecting 1 `hpm6` bubble every 5 stall-free straight-line cycles). Both Dhrystone and the other benchmarks in the same run confirm this:

| Benchmark | `hpm2` (Redirects) | $3 \times \text{hpm2}$ | `hpm5` Reduction (`hpm2 - hpm5`) | Measured `hpm6` | `hpm6` − $3 \times \text{hpm2}$ | Excess `hpm6` Beyond `D_WAIT` Overlap* |
| --- | --- | --- | --- | --- | --- | --- |
| **`dhrystone`** | `43,509` | `130,527` | `20,500` | `111,027` | `-19,500` | **`+1,000`** |
| **`duremark`** | `142,033` | `426,099` | `11,414` | `430,093` | **`+3,994`** | **`+15,408`** |
| **`qrcode-table-L`** | `83,410` | `250,230` | `7,851` | `287,451` | **`+37,221`** | **`+45,072`** |
| **`qrcode-table-H`** | `134,044` | `402,132` | `11,149` | `463,342` | **`+61,210`** | **`+72,359`** |
| **`qrcode-bitwise-H`** | `147,078` | `441,234` | `12,455` | `518,442` | **`+77,208`** | **`+89,663`** |

**Estimated using 1 hidden `hpm6` cycle per hidden `hpm5` cycle: `hpm6 - (3 * hpm2 - (hpm2 - hpm5))`.*

* **In Dhrystone:** Short basic blocks (averaging `5.59` instructions per redirect) combined with a high RAM access density (`39.7%`) allow `D_WAIT` stalls to refill the fetch queue and absorb `~20,500` redirect cycles, pulling raw `hpm6` (`111,027`) below $3 \times \text{hpm2}$ (`130,527`). Even so, accounting for the `20,500` overlapped cycles still leaves **`+1,000` extra `hpm6` cycles** caused by `fetchDepth = 4` starvation.
* **In `duremark` and all `qrcode-*` workloads:** Longer straight-line compute segments with fewer memory stalls push raw `hpm6` **well above $3 \times \text{hpm2}$** (up to `+77,208` raw and nearly `+90,000` overlap-adjusted in `qrcode-bitwise-H`), directly confirming that `fetchDepth = 4` cannot sustain 1 inst/cycle straight-line fetching at `I_WAIT = 3`.
