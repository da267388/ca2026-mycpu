// SPDX-License-Identifier: MIT
// quiz-enc: write the instruction builders of Problem A of the quiz here, in RV32I
// assembly. The contracts are in quiz-enc.h; the checks in main.c say what each
// routine must return, and `make -C <task> quiz` prints what it costs.
//
// Rules: base RV32I only (no M, no CSR, no ecall: scripts/quiz-check.py reads this
// object file); the arguments are in a0, a1, ... and the word comes back in a0; s0 to
// s11 and sp must come back as they were; a routine may call another one of this file.
// Every routine below returns zero, so every check fails until you replace it.

    .text

    .globl quiz_mk_i
    .type quiz_mk_i, @function
quiz_mk_i:                      # a0 = opcode, a1 = funct3, a2 = rd, a3 = rs1, a4 = imm (12 bits)
    slli    t0, a1, 12          # w[14:12] = funct3
    slli    t3, a4, 20          # w[31:20] = imm[11:0] (high bits shifted out)
    slli    t2, a3, 15          # w[19:15] = rs1
    or      a0, a0, t0          # w[14:12] | opcode               (dist(t0)=3, 0 stall)
    slli    t1, a2, 7           # w[11:7]  = rd
    or      a0, a0, t3          # w[31:20] | w[14:12] | opcode    (1 stall on a0)
    or      t1, t1, t2          # w[19:15] | w[11:7]              (dist(t1)=3, 0 stall)
    or      a0, a0, t1          # w[31:0]                         (2 stalls on t1)
    ret
    .size quiz_mk_i, .-quiz_mk_i

    .globl quiz_mk_s
    .type quiz_mk_s, @function
quiz_mk_s:                      # a0 = funct3, a1 = rs1, a2 = rs2, a3 = imm (-2048 to 2047)
andi    t1, a3, -32         # bits[11:5] = imm[11:5], bits[4:0] = 0 (mask 0xFFFFFFE0)
    slli    t2, a0, 12          # w[14:12] = funct3
    andi    t0, a3, 31          # bits[4:0]  = imm[4:0]
    or      t1, t1, a2          # bits[11:5] = imm[11:5], bits[4:0] = rs2 (0 stall)
    slli    t3, a1, 15          # w[19:15] = rs1
    ori     t2, t2, 0x23        # w[14:12] | 0x23                         (0 stall)
    slli    t1, t1, 20          # w[31:25] = imm[11:5], w[24:20] = rs2    (0 stall)
    slli    t0, t0, 7           # w[11:7]  = imm[4:0]                     (0 stall)
    or      t1, t1, t3          # w[31:15]                                (1 stall on t1)
    or      t0, t0, t2          # w[14:0]                                 (0 stall)
    or      a0, t0, t1          # w[31:0]                                 (2 stalls on t0)
    ret
    .size quiz_mk_s, .-quiz_mk_s

    .globl quiz_mk_b
    .type quiz_mk_b, @function
quiz_mk_b:                      # a0 = funct3, a1 = rs1, a2 = rs2, a3 = off (even, -4096 to 4094)
    srai    t1, a3, 11          # t1[31:1] = off[12] (sign), t1[0] = off[11]
    slli    t5, a0, 12          # w[14:12] = funct3
    andi    t0, a3, 0x7e0       # bits[10:5] = off[10:5]
    andi    t3, a3, 0x1e        # bits[4:1]  = off[4:1]
    andi    t2, t1, 1           # bit[0]     = off[11]                    (0 stall)
    ori     t5, t5, 0x63        # w[14:12] | 0x63                         (0 stall)
    slli    t4, a1, 15          # w[19:15] = rs1
    or      t0, t0, a2          # bits[10:5] = off[10:5], bits[4:0] = rs2 (0 stall)
    or      t3, t3, t2          # bits[4:1]  = off[4:1],  bit[0] = off[11](0 stall)
    andi    t1, t1, -2048       # bit[11]    = off[12],   bits[10:0] = 0  (0 stall)
    or      t4, t4, t5          # w[19:12] | 0x63                         (0 stall)
    slli    t3, t3, 7           # w[11:8] = off[4:1], w[7] = off[11]      (0 stall)
    or      t0, t0, t1          # bits[11:0] = {off[12], off[10:5], rs2}  (0 stall)
    or      t3, t3, t4          # w[19:0]                                 (1 stall on t3)
    slli    t0, t0, 20          # w[31:20] = {off[12], off[10:5], rs2}    (0 stall)
    or      a0, t0, t3          # w[31:0]                                 (2 stalls on t0)
    ret
    .size quiz_mk_b, .-quiz_mk_b

    .globl quiz_mk_j
    .type quiz_mk_j, @function
quiz_mk_j:                      # a0 = rd, a1 = off (even, -1048576 to 1048574)
    srli    t2, a1, 11          # t2[20:9] = off[20] (sign), t2[0] = off[11]
    slli    a0, a0, 7           # w[11:7]  = rd
    lui     t0, 0xff            # mask 0x000FF000 for off[19:12]
    andi    t1, a1, 0x7fe       # bits[10:1] = off[10:1]
    andi    t2, t2, -2047       # mask 0xFFFFF801: t2[11]=off[20], t2[0]=off[11] (0 stall)
    ori     a0, a0, 0x6f        # w[11:7] | 0x6F                          (0 stall)
    and     t0, a1, t0          # w[19:12] = off[19:12]                   (0 stall)
    or      t1, t1, t2          # bits[11:0] = {off[20], off[10:1], off[11]} (0 stall)
    or      t0, t0, a0          # w[19:0]                                 (1 stall on t0)
    slli    t1, t1, 20          # w[31:20] = {off[20], off[10:1], off[11]}(0 stall)
    or      a0, t0, t1          # w[31:0]                                 (2 stalls on t1)
    ret
    .size quiz_mk_j, .-quiz_mk_j

    .globl quiz_mk_u
    .type quiz_mk_u, @function
quiz_mk_u:                      # a0 = opcode (lui 0x37, auipc 0x17), a1 = rd, a2 = imm20
    slli    t0, a1, 7           # w[11:7]  = rd
    slli    t1, a2, 12          # w[31:12] = imm20
    or      a0, a0, t0          # w[11:7]  | opcode               (1 stall on t0)
    or      a0, a0, t1          # w[31:0]                         (2 stalls on a0)
    ret
    .size quiz_mk_u, .-quiz_mk_u
