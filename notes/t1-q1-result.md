# T1-Q1 Report: The UART as Console

## 1. Measurement with `UART_DIVIDER = 7`

| Configuration | `cycles` | `instret` | Hardware Stall (`cycles - instret`) | vs. SimCtrl Baseline |
| :--- | :---: | :---: | :---: | :---: |
| **SimCtrl Console (Baseline)** | `33624` | `33624` | `0` | `0` |
| **UART Console (`UART_DIVIDER = 7`)** | `40013` | `40013` | `0` | `+6389` |

* **Did the core wait (stall) for the UART?** No, as expected. Both `cycles` and `instret` are `40013` (`cycles == instret`), confirming **0 hardware stall cycles**.

### Where do the 6389 extra instructions come from in `software/runtime/uart.c`?

Compared to the SimCtrl version, which only performs a single MMIO write to `SIMCTRL_PUTC`, the 6389 extra instructions in the UART version come from two sources:

1. **Fixed per-character software overhead (even when the TX FIFO is not full):** Before writing each character to `UART_TXDATA`, the program must execute `uart_putc()` and `uart_status()` at least once. This includes reading `UART_STATUS`, reading and updating the static variable `overrun` (`overrun |= status & UART_STATUS_RX_OVERRUN`), returning `status | overrun`, checking `& UART_STATUS_TX_READY` with a conditional branch, and the function call/return instructions.
2. **`while`-loop polling after the TX FIFO fills up (the primary source):** With `UART_DIVIDER = 7`, transmitting 1 byte over UART (1 start + 8 data + 1 stop = 10 bits) takes $10 \times 7 = 70$ cycles. Once continuous output from `strings` fills the TX FIFO, `TX_READY` drops to `0`, and the CPU repeatedly executes `while (!(uart_status() & UART_STATUS_TX_READY));`. Each iteration calls and runs `uart_status()` and the branch check again, turning all of the transmission wait time into retired RV32I instructions.

---

## 2. Second Divider Prediction and Measurement (`UART_DIVIDER = 32`)

### Prediction Before Measurement

* **Will the core wait (stall) for the UART?** No.
* **Reasoning:** Increasing `UART_DIVIDER` never causes a hardware stall because `uart_putc()` in `software/runtime/uart.c` always polls `UART_STATUS` in a `while (!(uart_status() & UART_STATUS_TX_READY))` loop before writing `UART_TXDATA`. A write is only issued once the TX FIFO is confirmed to have free space (and on this single-core, non-interrupt CPU, nothing else can take that slot), so every `STATUS` read and `TXDATA` write completes in a single cycle with zero bus backpressure. A larger `UART_DIVIDER` simply keeps the CPU executing more software polling iterations—which retire normally at 1 instruction per cycle—so both `cycles` and `instret` grow together while hardware stall stays `0` (`cycles == instret`).

### Calculation for `UART_DIVIDER = 32`

* **Given values:**
  * SimCtrl console baseline: $C_0 = I_0 = 33624$
  * Measured at $D_1 = 7$: $C_1 = I_1 = 40013$, net increase $\Delta C_1 = 40013 - 33624 = 6389$ (hardware stall $= 0$)
  * Each UART byte transmits $10\text{ bits}$ (1 start + 8 data + 1 stop):

$$T_{\text{byte}}(7) = 10 \times 7 = 70\text{ cycles/byte}, \qquad T_{\text{byte}}(32) = 10 \times 32 = 320\text{ cycles/byte}$$

* **Step 1: Estimate the equivalent number of waiting bytes $N_{\text{wait}}$ from $D_1 = 7$**

$$N_{\text{wait}} \approx \frac{\Delta C_1}{T_{\text{byte}}(7)} = \frac{6389}{70} \approx 91.27\text{ bytes}$$

* **Step 2: Compute the additional polling cycles when changing to $D_2 = 32$**
  Each waiting byte takes an extra $\Delta T_{\text{byte}} = 10 \times (32 - 7) = 250\text{ cycles}$:

$$\Delta C_{7 \to 32} \approx N_{\text{wait}} \times 250 = \frac{6389}{70} \times 250 \approx 22818\text{ cycles}$$

* **Step 3: Compute the predicted count** (equivalently via direct scaling $C_0 + \Delta C_1 \times \frac{32}{7}$)

$$C(32) \approx C_1 + \Delta C_{7 \to 32} = 40013 + 22818 = \mathbf{62831}$$

*(Check: $33624 + 6389 \times \frac{32}{7} = 33624 + 29206.86 \approx 62831$)*

* **Predicted results:**
  * **`cycles` $\approx 62831$**
  * **`instret` $\approx 62831$** (software still polls `UART_STATUS`, so **`cycles == instret`** with **0 hardware stall cycles**)

### Measured Result (`UART_DIVIDER = 32`)

| Item | `cycles` | `instret` | Hardware Stall | Notes |
| :--- | :---: | :---: | :---: | :--- |
| **Predicted** | `~62831` | `~62831` | `0` | Naive scaling: $33624 + 6389 \times \frac{32}{7}$ |
| **Measured** | **`88145`** | **`88145`** | **`0`** | `+54521` vs. SimCtrl (`33624`); `+48132` vs. `D = 7` |

**Analysis of the gap:** The qualitative prediction holds strictly (`cycles == instret`, zero hardware stall), confirming that software polling in `uart_putc()` still absorbs all transmission latency. The measured count is higher than the naive scaling estimate (`88145` vs. `62831`) for two reasons:

1. **Underestimated $N_{\text{wait}}$ due to overlapped baseline software cost ($T_{\text{sim}}$):** The two measurements give a slope of $\frac{88145 - 40013}{10 \times (32 - 7)} = \frac{48132}{250} \approx 192.5$ waiting bytes, roughly twice the `6389 / 70 ≈ 91.3` estimate. While UART-bound, each byte takes $10D$ cycles *total*—overlapping with the per-character formatting/loop work $T_{\text{sim}}$ already included in the SimCtrl baseline (`33624`)—so the net increase over SimCtrl is $N_{\text{wait}}(10D - T_{\text{sim}})$ rather than $N_{\text{wait}} \cdot 10D$. Back-calculating from the two points yields $T_{\text{sim}} \approx 36.8$ cycles/byte, meaning `D = 7` added only $\approx 33.2$ net cycles/byte instead of `70`.
2. **Compute-bound to UART-bound transition:** Because the TX FIFO drains $4.57\times$ slower at `D = 32` (`320` cycles/byte) than at `D = 7` (`70` cycles/byte), output bursts and slower formatting steps that did not fill the FIFO at `D = 7` become UART-bound and enter software polling at `D = 32`.

---

## 3. Writing `TXDATA` Without Reading `STATUS`

### How `cycles` and `instret` Change

If `while (!(uart_status() & UART_STATUS_TX_READY));` is removed and the program writes directly to `UART_TXDATA`:

* **`instret` drops sharply (close to the SimCtrl baseline of `33624`):** All `uart_status()` reads, `overrun` updates, and `while`-loop polling instructions are eliminated, leaving only the original single MMIO write overhead per character.
* **`cycles` stays high, and `cycles` becomes greater than `instret`:** Once consecutive writes fill the TX FIFO, the next `sw` to `UART_TXDATA` hits UART hardware backpressure (the UART holds `dmem.resp.valid` low until the shift register frees a slot). Total runtime is still bounded by the physical transmission rate of $10 \times \text{UART\_DIVIDER}$ cycles per character, but the wait is absorbed by hardware stalls rather than polling instructions.
* **Meaning of the difference:** `cycles` is now strictly greater than `instret`, and `cycles - instret` equals the exact total number of hardware stall cycles the core spends waiting on `dmem` for the UART to accept characters. (Compared to the polling version, `cycles` is usually slightly lower, because hardware accepts the pending write on the exact cycle a FIFO slot opens, instead of waiting for a software polling loop to finish the rest of its current iteration.)

### Which T1 Exercises Determine Whether Every Character Is Printed Without Loss

When software writes continuously to `TXDATA` without checking `STATUS`, printing every character without loss depends on whether UART backpressure propagates back to the core and safely holds the current `sw` instruction until it completes. This path is governed by three core exercises:

1. **Exercise 1.7 (`DataBus.scala` — the most direct critical fix):**
   * The original bug, `io.core.resp.valid := io.core.req.valid`, is completely masked when software polls `STATUS` because the TX FIFO is never full on a write.
   * Without reading `STATUS`, the UART pulls its `resp.valid` low once the FIFO is full. Only after fixing this to `io.core.resp.valid := Mux1H(select, io.devices.map(_.resp.valid))` does the bus faithfully pass backpressure to the core. Without this fix, the core falsely assumes the store completed and moves on to the next instruction, silently dropping any character rejected by the UART.
2. **Exercise 1.6 (`MemoryAccess.scala` — waiting for the response and holding the request unchanged):**
   * `io.done := !io.access || io.dmem.resp.valid`: keeps `done` low while `dmem.resp.valid` is `false`, which in turn keeps `completes` and `commit` low in `CPU`.
   * `io.dmem.req.valid := io.access`: holds the same write request (address, data, and strobe unchanged) on `dmem` throughout the wait until `resp.valid` arrives, while preventing stray requests (avoiding duplicate characters).
3. **Exercise 1.1 (`InstructionFetch.scala` — holding `pc` unchanged while waiting):**
   * `when(io.commit) { pc := nextPc }`: while waiting on the UART, `io.commit` is `false`, so `pc` stays frozen on the `sw` instruction writing `TXDATA` until a FIFO slot opens and that write completes, before advancing to the next character.
