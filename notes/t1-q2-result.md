# T1-Q2 Report: A Smaller RAM (`RAM_BYTES = 1048576`)

## 1. Fault Measurement (`quicksort.elf`)

* **Exit code:** `69` (`64 + 5`, `HaltCause.BadAddress`)
* **Last line printed:** `sim: halted: cause=5 (bad-address) pc=0x80000194 cycles=820 instret=819`

### `+retire-log` Excerpt (`q2.log`)

```text
pc=80000038 inst=158000ef next=80000190 rd=1 val=8000003c mem=- csr=- trap=- halt=0 mip=-
pc=80000190 inst=fe010113 next=80000194 rd=2 val=803fffe0 mem=- csr=- trap=- halt=0 mip=-
pc=80000194 inst=00912a23 next=80000194 rd=0 val=00000000 mem=- csr=- trap=- halt=5 mip=-
idle 1
end cycles=820 instret=819 halt=5
```

### Disassembly (`quicksort.elf`)

```text
80000190: fe010113   addi sp,sp,-32    # sp: 0x80400000 -> 0x803fffe0
80000194: 00912a23   sw   s1,20(sp)    # 0x803fffe0 + 20 = 0x803ffff4
```

### Prediction vs. Measured

| Item | Prediction (`notes/t1-q2.md`) | Measured (`quicksort.elf`) |
| :--- | :--- | :--- |
| **Outcome** | Halts with `BadAddress` | Halts with `BadAddress` (`cause=5`, exit code `69`) — matched |
| **Faulting Address** | `0x803FFFFC` (`__stack_top - 4`, illustrative) or another word in the first stack frame | `0x803ffff4` (`__stack_top - 12`) |

The core prediction matched: `quicksort` faulted with `BadAddress` on the first stack store inside the initial stack frame below `__stack_top = 0x80400000`. The exact address was `0x803ffff4` (`__stack_top - 12`) rather than the illustrative `0x803FFFFC` (`__stack_top - 4`) simply because GCC allocated a 32-byte frame (`addi sp, sp, -32`) and emitted `sw s1, 20(sp)` before saving `ra` at `28(sp)`.

---

## 2. `+retire-log` Analysis and Fault Path

### Address Origin (`software/runtime/link.ld`)

* **Last record (`q2.log`):** `pc = 0x80000194`, `sw s1, 20(sp)`, targeting **`0x803ffff4`**.
* **Why 819 instructions succeed first:** `.text` through `.bss` sit at the bottom of RAM starting at `0x80000000`, well inside the 1 MiB hardware window (`[0x80000000, 0x800fffff]`), so ELF loading, `_start`, and `.bss` clearing all complete normally until the first stack write.
* **Address derivation:**
  1. `LENGTH = 4M` in `software/runtime/link.ld` sets `__stack_top = ORIGIN(RAM) + LENGTH(RAM) = 0x80000000 + 0x00400000 = 0x80400000`.
  2. `_start` initializes `sp = 0x80400000`.
  3. `main`'s prologue runs `addi sp, sp, -32`, setting `sp = 0x803fffe0`.
  4. `sw s1, 20(sp)` computes `0x803fffe0 + 0x14 = 0x803ffff4`, which lies outside the 1 MiB hardware RAM (`[0x80000000, 0x800fffff]`).

### Hardware-to-Harness Fault Path

1. **`Execute` → `MemoryAccess`:** `0x803ffff4` is 4-byte aligned (`misaligned = false`), so `MemoryAccess` asserts `access` and `dmem.req.valid`.
2. **`DataBus`:** `0x803ffff4` falls outside every device window (`select.reduce(_ || _) == false`). No device sees the request; the `.otherwise` branch responds in the same cycle with `resp.valid = true`, `rdata = 0`, and `error = true`.
3. **`MemoryAccess` → `CPU`:** `MemoryAccess` asserts `done = true` and `fault = true`. `CPU.haltCause` finds no earlier fault and returns **`HaltCause.BadAddress` (`5`)** at Stage 3 (Memory). `CPU` sets `halts = true`, `completes = true`, and `commit = false`, emitting the final retire record (`nextPc = pc = 0x80000194`, `mem.valid = false`) and raising `io.halted` on the next cycle.
4. **Harness:** Seeing `io.halted`, the Verilator harness prints the last line above and exits with **`64 + 5 = 69`**.

---

## 3. Smallest Fix Outside the RTL (`RAM_BYTES = 1048576`)

The `bad-address` fault is resolved by changing a single character—`LENGTH = 4M` to `1M`—in the linker script (`software/runtime/link.ld`, applied here via a derived copy `build/q2-1m/link-1m.ld`):

```diff
 MEMORY
 {
-    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 4M
+    RAM (rwx) : ORIGIN = 0x80000000, LENGTH = 1M
 }
```

Changing `LENGTH = 4M` to `1M` works because the failure was not caused by the program outgrowing hardware RAM—rather, the software assumed 4 MiB of RAM and placed the stack in an unmapped address hole. Changing this single character tells the linker to move the stack top down into the actual 1 MiB hardware RAM window.

### How the Change Takes Effect

1. **The linker recalculates stack and heap boundaries automatically:**
   `link.ld` computes these symbols from the `RAM` region instead of hardcoding fixed addresses:

   ```ld
   __stack_top = ORIGIN(RAM) + LENGTH(RAM);
   __heap_end  = __stack_top - 64K;
   ```

   Changing `LENGTH` from `4M` to `1M` (`0x00100000`) automatically shifts `__stack_top` from `0x80400000` down to **`0x80100000`** and `__heap_end` down to **`0x800F0000`**.

2. **Runtime `sp` and store addresses move back into valid RAM:**
   At startup, `_start` initializes `sp` to the new `__stack_top` (`0x80100000`). Upon entering `main`:
   * `addi sp, sp, -32` sets `sp` to `0x80100000 - 0x20 = 0x800FFFE0`.
   * The previously faulting store `sw s1, 20(sp)` now targets **`0x800FFFF4`** (bytes `0x800FFFF4`–`0x800FFFF7`) instead of `0x803FFFF4`.

3. **`DataBus` decodes a valid RAM hit instead of raising `BadAddress`:**
   With `RAM_BYTES = 1048576`, hardware RAM covers `[0x80000000, 0x800FFFFF]`. Because `0x800FFFF4` lies strictly inside this window, `DataBus` asserts RAM's select signal and routes the write to RAM normally, rather than falling into `.otherwise` and triggering `HaltCause.BadAddress` (exit code `69`).

4. **Code and static data remain unaffected without colliding with the stack:**
   `quicksort`'s `.text` through `.bss` sit at the bottom of RAM starting at `0x80000000`, well below the 960 KiB boundary (`0x800F0000`). The linker script's built-in `ASSERT` checks (verifying 16-byte alignment for `__stack_top` and that `_end` does not exceed `__heap_end`) confirm at link time that everything fits safely.

### Commands

```bash
mkdir -p build/q2-1m
sed 's/LENGTH = 4M/LENGTH = 1M/' software/runtime/link.ld > build/q2-1m/link-1m.ld
make -C software quicksort BUILD=../build/q2-1m LDFLAGS="-march=rv32i -mabi=ilp32 -nostdlib -static -T ../build/q2-1m/link-1m.ld -Wl,--no-warn-rwx-segments"
make -C 1-single-cycle sim RAM_BYTES=1048576 ELF=../build/q2-1m/sw/mycpu/rv32i/quicksort.elf
```

### Verification Result

* **Exit code:** `0`

```text
n=200 min=-8376441 max=8366059
sorted=1 checksum=0xbbb77bac
cycles=31237 instret=31237
```
