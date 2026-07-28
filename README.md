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

## References

- Hennessy, J. L. & Patterson, D. A. — *Computer Architecture: A Quantitative Approach*, 5th Edition. Morgan Kaufmann, 2012.
