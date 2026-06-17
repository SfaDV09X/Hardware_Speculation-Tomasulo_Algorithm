# Tomasulo's Algorithm with Hardware Speculation

## Overview

A fully RTL-implemented out-of-order execution engine in SystemVerilog based on Tomasulo's algorithm with hardware speculation. The design includes a Reorder Buffer (ROB) for in-order commit, a Register Alias Table (RAT), separate reservation stations for FP add/multiply, integer ALU, and load/store operations, a 2-bit saturating Branch History Table (BHT) for dynamic branch prediction, a Common Data Bus (CDB) for result broadcasting, and dedicated floating-point functional units (add, multiply, divide). Performance counters (cycle, commit, stall, flush counts) are exposed as outputs for IPC analysis.

## Architecture

![Tomasulo's Algorithm with Hardware Speculation](Tomasulo_Algorithm.png)

## Repository Structure

```
Tomasulo_Algorithm_with_Hardware_Speculation/
├── RTL/
│   ├── tomasulo_top.sv
│   ├── fetch.sv
│   ├── decode.sv
│   ├── rat.sv
│   ├── rob.sv
│   ├── commit.sv
│   ├── rs_add.sv
│   ├── rs_mult.sv
│   ├── rs_load.sv
│   ├── rs_alu.sv
│   ├── alu_fu.sv
│   ├── fp_add_fu.sv
│   ├── fp_mul_fu.sv
│   ├── fp_div_fu.sv
│   ├── mem_fu.sv
│   ├── bht.sv
│   └── instr_mem.sv
├── TB/
│   └── tb_tomasulo.sv
├── Tomasulo_Algorithm.png
└── README.md
```

## Working

Tomasulo's algorithm lets independent instructions execute out of program order while still producing results that are indistinguishable from in-order execution — the trick is to replace "wait for a register" with "wait for a tag," and to keep a strict in-order commit stage that hides any reordering from the rest of the system. `tomasulo_top.sv` is the top-level module that instantiates every block below and wires fetch → decode → rename/dispatch → reservation stations → functional units → Common Data Bus (CDB) → ROB → commit into a single pipeline.

**Fetch (`fetch.sv`, `instr_mem.sv`).** `instr_mem.sv` is a 256-entry instruction memory, pre-filled with NOPs (`32'h0000_0013`) and then loaded from `imem.hex` via `$readmemh` — the pre-fill means an out-of-range or unprogrammed address still behaves safely. `fetch.sv` holds the PC and produces one instruction per cycle: on a `flush` it jumps straight to `flush_pc` (the misprediction-recovery target from `commit.sv`); otherwise, if `predict_redirect` is asserted, it takes `predict_target`; otherwise it just advances by 4. When a redirect happens, the instruction already in flight that cycle is replaced with a NOP and marked invalid (`out_valid <= 1'b0`) rather than let through — meaning even a *correctly* predicted taken branch costs one fetch bubble in this design, since the branch isn't recognized as a branch (and the BHT consulted) until Decode, one stage after it was fetched.

**Decode (`decode.sv`).** Maps the RISC-V encoding onto one of nine internal operation codes, which determine register-file typing (integer vs. FP) and the reservation station / functional unit pair the instruction is routed to:

| Internal Op | RISC-V Encoding | Operand Types | RS / FU | Latency |
|---|---|---|---|---|
| `FOP_FPADD` | `OP_FP`, funct7 = `F7_FADD` | `floating_point(rs1)`, `floating_point(rs2)`, `floating_point(rd)` | `rs_add` / `fp_add_fu` | 2 |
| `FOP_FPSUB` | `OP_FP`, funct7 = `F7_FSUB` | `floating_point(rs1)`, `floating_point(rs2)`, `floating_point(rd)` | `rs_add` / `fp_add_fu` | 2 |
| `FOP_FPMUL` | `OP_FP`, funct7 = `F7_FMUL` | `floating_point(rs1)`, `floating_point(rs2)`, `floating_point(rd)` | `rs_mult` / `fp_mul_fu` | 6 |
| `FOP_FPDIV` | `OP_FP`, funct7 = `F7_FDIV` | `floating_point(rs1)`, `floating_point(rs2)`, `floating_point(rd)` | `rs_mult` / `fp_div_fu` | 15 |
| `FOP_FLD` | `OP_LOADFP` | `integer(rs1)`, `floating_point(rd)` | `rs_load` / `mem_fu` | 2 |
| `FOP_FSD` | `OP_STOREFP` | `integer(rs1)`, `floating_point(rs2)` | `rs_load` / `mem_fu` | 2 |
| `FOP_INTADD` | `OP_IMM` | `integer(rs1)`, `immediate(imm)`, `integer(rd)` | `rs_alu` / `alu_fu` | 1 |
| `FOP_BEQ` | `OP_BRANCH`, funct3 = `000` | `integer(rs1)`, `integer(rs2)` | `rs_alu` / `alu_fu` | 1 |
| `FOP_BNE` | `OP_BRANCH`, funct3 = `001` | `integer(rs1)`, `integer(rs2)` | `rs_alu` / `alu_fu` | 1 |

**Load/Store Operand Convention.** `FOP_FLD` and `FOP_FSD` are the only two operations that mix register files within a single instruction. The base-address operand, `rs1`, is always read from the integer register file; the value actually being moved is always a floating-point register — `rd` is the destination for a load, `rs2` is the source for a store. This split has a direct consequence at dispatch: since `rs1` is an unrenamed integer register, it is resolved immediately and never carries a producer tag, whereas the floating-point side may still be pending in the RAT/CDB. This is why `rs_load.sv` tracks only a single tag field, `qk`, and only for the store's floating-point data operand (`rs2`) — a load has no data operand to wait on at all, only the already-resolved integer base.

**Register renaming (`rat.sv`) — FP register file only.** The Register Alias Table maps a register number to either a producer's tag or "no pending producer." Critically, in this design renaming is applied only to the FP register file: `tomasulo_top.sv` enables a RAT dispatch entry exclusively when the decoded instruction's destination is an FP register (`dec_rd_is_fp`) and isn't a branch or store. Integer source operands (`FOP_INTADD`'s `rs1`, and both branch comparison operands) are read directly from the committed architectural integer register file in `commit.sv`, with no tag and no wait — which is why `rs_alu.sv` (below) is the only reservation station with no `qj`/`qk` tag fields at all. This mirrors the historical motivation for Tomasulo's algorithm (the IBM 360/91's floating-point unit): the dynamic-scheduling machinery here exists specifically to let independent floating-point operations — the long-latency ones — execute out of order around each other, while integer adds and branches are treated as fast, single-cycle, in-order-resolved operations.

**Dispatch and reservation stations.** A renamed instruction's operands are resolved as either an immediate value or a same-cycle CDB bypass / RAT lookup, then dispatched into one of four pools: `rs_add.sv` (3 entries → `fp_add_fu`, 2-cycle latency, handles `FPADD`/`FPSUB`), `rs_mult.sv` (2 entries → `fp_mul_fu` at 6 cycles or `fp_div_fu` at 15 cycles), `rs_load.sv` (3 entries → `mem_fu`, 2-cycle latency, both loads and stores), and `rs_alu.sv` (2 entries → `alu_fu`, 1-cycle latency, integer adds and branch compares). `rs_add.sv` and `rs_mult.sv` both carry a `qj`/`qk` tag per operand: if the producing tag isn't known yet, the slot stores the tag instead of a value and snoops every CDB broadcast (`cdb_valid`/`cdb_tag`/`cdb_value`) until a match latches the value and clears the tag; only once both tags are clear does that slot become eligible to issue (selected combinationally among all ready, busy slots). `rs_load.sv` carries only a `qk` tag — for the data operand of a store — since a load/store's base address always comes from an (unrenamed) integer register. `rs_alu.sv` carries no tags at all: it receives already-resolved values at dispatch time and issues as soon as it's occupied, with no CDB snooping, which is consistent with integer operands never being tag-pending in this design.

**Functional units.** `alu_fu.sv` (1-cycle), `fp_add_fu.sv` (2-cycle), `fp_mul_fu.sv` (6-cycle), `fp_div_fu.sv` (15-cycle), and `mem_fu.sv` (2-cycle, also containing the actual data memory array, sized via `DMEM_DEPTH`) each take an issued operation and its destination tag, run it for the configured latency, and present `{tag, value}` to the CDB when done.

**Common Data Bus and the Reorder Buffer (`rob.sv`).** Whichever functional unit finishes broadcasts its tag and value; every reservation station slot and ROB entry waiting on that tag latch it in the same cycle. `rob.sv` (16 entries, 4-bit tags) is what turns that out-of-order completion back into in-order architectural state: an entry is marked ready as soon as its CDB result arrives, but entries only ever retire from the *head* of the ROB, one per cycle, in original dispatch order — so a fast FP add that finishes before an earlier, still-executing FP divide simply waits at the ROB, unable to commit out of turn. For stores, the ROB carries the address and data through to commit rather than letting `mem_fu.sv` write memory immediately, so a store behind a still-unresolved branch can't corrupt memory before that branch is confirmed correct. The ROB also carries each instruction's branch prediction (`dispatch_branch_pred`) forward so commit-time misprediction detection has something to compare against.

**Commit (`commit.sv`).** Holds the actual architectural state: a 32-entry FP register file and a 32-entry integer register file (`x0` hardwired to 0 on read), both updated only when the ROB head commits. A misprediction is detected here — `commit_is_branch && (commit_branch_pred != commit_branch_taken)` — and is what drives the global `flush` signal and the recovery PC (`flush_pc`, computed as the branch's actual target if taken or `pc + 4` if not), which propagates back to `fetch.sv`, every reservation station, the ROB, and the RAT, discarding every instruction dispatched after the mispredicted branch. `commit.sv` also clears the RAT entry for a committing FP destination (gated the same way dispatch was: FP destination, not a branch or store) and exposes the five IPC counters (`ipc_cycle_cnt`, `ipc_commit_cnt`, `ipc_stall_cnt`, `ipc_flush_cnt`, and `ipc_x100` — IPC × 100, computed as `commit_cnt * 100 / cycle_cnt` and kept as an integer for synthesis-friendly throughput reporting without a real divider in the timing path).

**Branch prediction (`bht.sv`).** A 16-entry table of 2-bit saturating counters, initialized to weakly-not-taken (`2'b01`) on reset. It's looked up using the *Decode-stage* PC (`dec_pc`), not the raw fetch PC — consistent with the one-cycle fetch bubble noted above — and updated at commit time by `bht_update_en`/`bht_actual_taken`, saturating at `2'b11` (strongly taken) or `2'b00` (strongly not-taken) rather than wrapping.

**Testbench (`TB/tb_tomasulo.sv`).** Rather than assembling a program externally, the testbench writes machine code directly into `instr_mem.sv`'s memory array through a hierarchical reference (`tb_tomasulo.u_dut.u_imem.mem[i]`) and runs three scenarios in sequence: an FP RAW dependency chain (`flд f2`, `fld f4`, `fadd.d f6,f2,f4`, `fmul.d f8,f6,f2`, checking that each instruction correctly waits on the previous one's tag), a set of independent FP operations meant to complete and commit out of order, and a branch misprediction that forces a flush and squash of everything dispatched behind it. Results are checked with `check_fp_reg` (bit-reinterprets the committed FP register as a `real` and compares against an expected value within a tolerance) and `check_counter` (asserts an IPC counter reached at least some minimum), both tallying into `pass_cnt`/`fail_cnt`. The testbench also logs every flush, CDB broadcast, and commit event live (`$display` inside `always @(posedge clk)` blocks keyed off the DUT's internal `flush_w`/`cdb_valid_w`/`commit_en_w`) and dumps a waveform to `wave.vcd` for visual inspection alongside the pass/fail summary.

This project demonstrates out-of-order execution, Tomasulo's algorithm, register renaming, the Register Alias Table (RAT), reservation stations, the Common Data Bus (CDB), the Reorder Buffer (ROB) and in-order commit, dynamic branch prediction (2-bit saturating counter), speculative execution and misprediction recovery, multi-cycle/variable-latency functional unit modeling, IPC performance instrumentation, and SystemVerilog RTL design.

## References

- Hennessy, J. L. & Patterson, D. A. — *Computer Architecture: A Quantitative Approach*, 5th Edition. Morgan Kaufmann, 2012.
