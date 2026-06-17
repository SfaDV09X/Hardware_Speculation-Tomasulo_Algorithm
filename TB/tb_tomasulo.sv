module tb_tomasulo;

  logic        clk, rst_n;
  logic [31:0] ipc_cycle_cnt, ipc_commit_cnt;
  logic [31:0] ipc_stall_cnt, ipc_flush_cnt, ipc_x100;

  tomasulo_top #(
    .ROB_SIZE(16), .TAG_W(4), .FP_DATA_W(64), .INT_DATA_W(32),
    .FP_REGS(32),  .INT_REGS(32), .IMEM_DEPTH(256), .DMEM_DEPTH(256),
    .BHT_ENTRIES(16), .BHT_IDX_W(4),
    .RS_ADD_D(3), .RS_MULT_D(2), .RS_LOAD_D(3), .RS_ALU_D(2),
    .FOP_FPADD(4'h0), .FOP_FPSUB(4'h1), .FOP_FPMUL(4'h2), .FOP_FPDIV(4'h3),
    .FOP_FLD(4'h4),   .FOP_FSD(4'h5),   .FOP_INTADD(4'h6),
    .FOP_BEQ(4'hA),   .FOP_BNE(4'hB),
    .OP_FP(7'b101_0011), .OP_LOADFP(7'b000_0111), .OP_STOREFP(7'b010_0111),
    .OP_IMM(7'b001_0011), .OP_BRANCH(7'b110_0011),
    .F7_FADD(7'b000_0001), .F7_FSUB(7'b000_0101),
    .F7_FMUL(7'b000_1001), .F7_FDIV(7'b000_1101)
  ) u_dut (
    .clk(clk), .rst_n(rst_n),
    .ipc_cycle_cnt(ipc_cycle_cnt), .ipc_commit_cnt(ipc_commit_cnt),
    .ipc_stall_cnt(ipc_stall_cnt), .ipc_flush_cnt(ipc_flush_cnt),
    .ipc_x100(ipc_x100)
  );

  initial clk = 1'b0;
  always  #5 clk = ~clk;

  logic [31:0] t1 [0:15];
  logic [31:0] t2 [0:15];
  logic [31:0] t3 [0:15];

  int pass_cnt, fail_cnt;

  task automatic reset_dut();
    rst_n = 1'b0;
    repeat(4) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;
  endtask

  task automatic run_cycles(input int n);
    repeat(n) @(posedge clk);
    @(negedge clk);
  endtask

  task automatic load_program(input logic [31:0] prog [0:15]);
    for (int i = 0; i < 256; i++)
      tb_tomasulo.u_dut.u_imem.mem[i] = 32'h0000_0013;
    for (int i = 0; i < 16; i++)
      tb_tomasulo.u_dut.u_imem.mem[i] = prog[i];
  endtask

  task automatic check_fp_reg(
    input int    reg_idx,
    input real   expected,
    input real   tolerance,
    input string label
  );
    logic [63:0] raw;
    real         actual;
    raw    = tb_tomasulo.u_dut.u_commit.fp_regfile[reg_idx];
    actual = $bitstoreal(raw);
    if (((actual - expected) < tolerance) && ((expected - actual) < tolerance)) begin
      $display("  PASS  %-32s f%-2d = %0.6f", label, reg_idx, actual);
      pass_cnt++;
    end else begin
      $display("  FAIL  %-32s f%-2d expected=%0.6f actual=%0.6f",
               label, reg_idx, expected, actual);
      fail_cnt++;
    end
  endtask

  task automatic check_counter(
    input logic [31:0] actual,
    input logic [31:0] min_val,
    input string       label
  );
    if (actual >= min_val) begin
      $display("  PASS  %-32s value=%0d (>= %0d)", label, actual, min_val);
      pass_cnt++;
    end else begin
      $display("  FAIL  %-32s value=%0d (expected >= %0d)", label, actual, min_val);
      fail_cnt++;
    end
  endtask

  task automatic print_ipc(input string name);
    real ipc;
    ipc = (ipc_cycle_cnt > 0)
        ? (real'(ipc_commit_cnt) / real'(ipc_cycle_cnt)) : 0.0;
    $display("  IPC   [%s] cycles=%0d commits=%0d stalls=%0d flushes=%0d IPC=%.3f",
             name, ipc_cycle_cnt, ipc_commit_cnt,
             ipc_stall_cnt, ipc_flush_cnt, ipc);
  endtask

  always @(posedge clk)
    if (rst_n && tb_tomasulo.u_dut.flush_w)
      $display("  [t=%0t] FLUSH -> PC=0x%08X",
               $time, tb_tomasulo.u_dut.flush_pc_w);

  always @(posedge clk)
    if (rst_n && tb_tomasulo.u_dut.cdb_valid_w)
      $display("  [t=%0t] CDB tag=%0d value=0x%016X",
               $time, tb_tomasulo.u_dut.cdb_tag_w, tb_tomasulo.u_dut.cdb_value_w);

  always @(posedge clk)
    if (rst_n && tb_tomasulo.u_dut.commit_en_w)
      $display("  [t=%0t] COMMIT ROB[%0d] -> %s%0d",
               $time, tb_tomasulo.u_dut.rob_commit_tag,
               tb_tomasulo.u_dut.rob_commit_is_fp ? "f" : "x",
               tb_tomasulo.u_dut.rob_commit_dest_reg);

  initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, tb_tomasulo);
    pass_cnt = 0; fail_cnt = 0; rst_n = 1'b0;

    $display("\n========================================");
    $display(" TEST 1 -- FP RAW dependency chain");
    $display("  ADDI x1,x0,0  -> x1=0  (base addr)");
    $display("  FLD  f2,0(x1) -> f2=2.0");
    $display("  FLD  f4,8(x1) -> f4=4.0");
    $display("  FADD.D f6,f2,f4 -> f6=6.0  (RAW f2,f4)");
    $display("  FMUL.D f8,f6,f2 -> f8=12.0 (RAW f6)");
    $display("========================================");

    t1[ 0] = 32'h00000093;
    t1[ 1] = 32'h0000B107;
    t1[ 2] = 32'h0080B207;
    t1[ 3] = 32'h00417353;
    t1[ 4] = 32'h12230453;
    t1[ 5] = 32'h00000013; t1[ 6] = 32'h00000013;
    t1[ 7] = 32'h00000013; t1[ 8] = 32'h00000013;
    t1[ 9] = 32'h00000013; t1[10] = 32'h00000013;
    t1[11] = 32'h00000013; t1[12] = 32'h00000013;
    t1[13] = 32'h00000013; t1[14] = 32'h00000013;
    t1[15] = 32'h00000013;

    tb_tomasulo.u_dut.u_mem_fu.dmem[0] = $realtobits(2.0);
    tb_tomasulo.u_dut.u_mem_fu.dmem[1] = $realtobits(4.0);

    load_program(t1);
    reset_dut();
    run_cycles(80);

    check_fp_reg(2,  2.0, 1e-9, "T1-FLD-f2");
    check_fp_reg(4,  4.0, 1e-9, "T1-FLD-f4");
    check_fp_reg(6,  6.0, 1e-9, "T1-FADD-f6(RAW-f2-f4)");
    check_fp_reg(8, 12.0, 1e-9, "T1-FMUL-f8(RAW-f6)");
    print_ipc("TEST1");

    $display("\n========================================");
    $display(" TEST 2 -- Independent FP ops / OoO");
    $display("  ADDI x1,x0,0");
    $display("  FLD  f2,0(x1)  -> f2=3.0");
    $display("  FLD  f4,8(x1)  -> f4=2.0");
    $display("  FADD.D f6,f2,f4 -> f6=5.0  (Add RS)");
    $display("  FMUL.D f8,f2,f4 -> f8=6.0  (Mult RS, independent)");
    $display("  FSUB.D f10,f8,f6 -> f10=1.0 (RAW f8,f6)");
    $display("========================================");

    t2[ 0] = 32'h00000093;
    t2[ 1] = 32'h0000B107;
    t2[ 2] = 32'h0080B207;
    t2[ 3] = 32'h00417353;
    t2[ 4] = 32'h12410453;
    t2[ 5] = 32'h0A640553;
    t2[ 6] = 32'h00000013; t2[ 7] = 32'h00000013;
    t2[ 8] = 32'h00000013; t2[ 9] = 32'h00000013;
    t2[10] = 32'h00000013; t2[11] = 32'h00000013;
    t2[12] = 32'h00000013; t2[13] = 32'h00000013;
    t2[14] = 32'h00000013; t2[15] = 32'h00000013;

    tb_tomasulo.u_dut.u_mem_fu.dmem[0] = $realtobits(3.0);
    tb_tomasulo.u_dut.u_mem_fu.dmem[1] = $realtobits(2.0);

    load_program(t2);
    reset_dut();
    run_cycles(100);

    check_fp_reg( 2,  3.0, 1e-9, "T2-FLD-f2");
    check_fp_reg( 4,  2.0, 1e-9, "T2-FLD-f4");
    check_fp_reg( 6,  5.0, 1e-9, "T2-FADD-f6");
    check_fp_reg( 8,  6.0, 1e-9, "T2-FMUL-f8(indep)");
    check_fp_reg(10,  1.0, 1e-9, "T2-FSUB-f10(RAW-f8-f6)");
    print_ipc("TEST2");

    $display("\n========================================");
    $display(" TEST 3 -- Branch misprediction + squash");
    $display("  PC=0x00: ADDI x1,x0,0");
    $display("  PC=0x04: FLD  f2,0(x1)  -> f2=3.0");
    $display("  PC=0x08: FLD  f4,8(x1)  -> f4=2.0");
    $display("  PC=0x0C: ADDI x2,x0,0   -> x2=0");
    $display("  PC=0x10: ADDI x3,x0,0   -> x3=0");
    $display("  PC=0x14: BEQ  x2,x3,+12 -> predict NT, actual taken -> FLUSH");
    $display("  PC=0x18: FMUL.D f8,f2,f4 -> SQUASHED");
    $display("  PC=0x1C: NOP             -> SQUASHED");
    $display("  PC=0x20: FADD.D f6,f2,f4 -> correct path: f6=5.0");
    $display("========================================");

    t3[ 0] = 32'h00000093;
    t3[ 1] = 32'h0000B107;
    t3[ 2] = 32'h0080B207;
    t3[ 3] = 32'h00000113;
    t3[ 4] = 32'h00000193;
    t3[ 5] = 32'h00310663;
    t3[ 6] = 32'h12410453;
    t3[ 7] = 32'h00000013;
    t3[ 8] = 32'h00417353;
    t3[ 9] = 32'h00000013; t3[10] = 32'h00000013;
    t3[11] = 32'h00000013; t3[12] = 32'h00000013;
    t3[13] = 32'h00000013; t3[14] = 32'h00000013;
    t3[15] = 32'h00000013;

    tb_tomasulo.u_dut.u_mem_fu.dmem[0] = $realtobits(3.0);
    tb_tomasulo.u_dut.u_mem_fu.dmem[1] = $realtobits(2.0);

    load_program(t3);
    reset_dut();
    run_cycles(150);

    check_fp_reg(2, 3.0, 1e-9, "T3-FLD-f2");
    check_fp_reg(4, 2.0, 1e-9, "T3-FLD-f4");
    check_fp_reg(6, 5.0, 1e-9, "T3-FADD-f6-postflush");
    check_counter(ipc_flush_cnt, 32'd1, "T3-flush-count>=1");
    print_ipc("TEST3");

    $display("\n========================================");
    $display(" RESULTS: %0d passed, %0d failed", pass_cnt, fail_cnt);
    $display("========================================\n");

    $finish;
  end

  initial begin
    #500000;
    $display("WATCHDOG: timeout");
    $finish;
  end

endmodule
