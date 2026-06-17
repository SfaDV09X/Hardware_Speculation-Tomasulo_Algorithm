module tomasulo_top #(
  parameter ROB_SIZE    = 16,
  parameter TAG_W       = 4,
  parameter FP_DATA_W   = 64,
  parameter INT_DATA_W  = 32,
  parameter FP_REGS     = 32,
  parameter INT_REGS    = 32,
  parameter IMEM_DEPTH  = 256,
  parameter DMEM_DEPTH  = 256,
  parameter BHT_ENTRIES = 16,
  parameter BHT_IDX_W   = 4,
  parameter RS_ADD_D    = 3,
  parameter RS_MULT_D   = 2,
  parameter RS_LOAD_D   = 3,
  parameter RS_ALU_D    = 2,
  parameter [3:0] FOP_FPADD  = 4'h0,
  parameter [3:0] FOP_FPSUB  = 4'h1,
  parameter [3:0] FOP_FPMUL  = 4'h2,
  parameter [3:0] FOP_FPDIV  = 4'h3,
  parameter [3:0] FOP_FLD    = 4'h4,
  parameter [3:0] FOP_FSD    = 4'h5,
  parameter [3:0] FOP_INTADD = 4'h6,
  parameter [3:0] FOP_BEQ    = 4'hA,
  parameter [3:0] FOP_BNE    = 4'hB,
  parameter [6:0] OP_FP      = 7'b101_0011,
  parameter [6:0] OP_LOADFP  = 7'b000_0111,
  parameter [6:0] OP_STOREFP = 7'b010_0111,
  parameter [6:0] OP_IMM     = 7'b001_0011,
  parameter [6:0] OP_BRANCH  = 7'b110_0011,
  parameter [6:0] F7_FADD    = 7'b000_0001,
  parameter [6:0] F7_FSUB    = 7'b000_0101,
  parameter [6:0] F7_FMUL    = 7'b000_1001,
  parameter [6:0] F7_FDIV    = 7'b000_1101
)(
  input  logic        clk,
  input  logic        rst_n,
  output logic [31:0] ipc_cycle_cnt,
  output logic [31:0] ipc_commit_cnt,
  output logic [31:0] ipc_stall_cnt,
  output logic [31:0] ipc_flush_cnt,
  output logic [31:0] ipc_x100
);

  logic [31:0]           fetch_pc_w, imem_instr_w;
  logic [31:0]           f_out_instr, f_out_pc;
  logic                  f_out_valid;

  logic [3:0]            dec_op;
  logic [4:0]            dec_rs1, dec_rs2, dec_rd;
  logic [31:0]           dec_imm;
  logic                  dec_uses_imm;
  logic                  dec_rs1_is_fp, dec_rs2_is_fp, dec_rd_is_fp;
  logic                  dec_is_branch, dec_is_mem, dec_is_store;
  logic [31:0]           dec_pc;
  logic                  dec_valid;

  logic [TAG_W-1:0]      rat_q1, rat_q2;
  logic [FP_DATA_W-1:0]  rf_fp_v1,  rf_fp_v2;
  logic [INT_DATA_W-1:0] rf_int_v1, rf_int_v2;

  logic [TAG_W-1:0]      rob_tail_tag;
  logic                  rob_full;
  logic                  rob_commit_valid;
  logic [TAG_W-1:0]      rob_commit_tag;
  logic [4:0]            rob_commit_dest_reg;
  logic [FP_DATA_W-1:0]  rob_commit_value;
  logic                  rob_commit_is_branch;
  logic                  rob_commit_branch_pred;
  logic                  rob_commit_branch_taken;
  logic [31:0]           rob_commit_branch_target;
  logic [31:0]           rob_commit_branch_pc;
  logic                  rob_commit_is_store;
  logic [31:0]           rob_commit_store_addr;
  logic [FP_DATA_W-1:0]  rob_commit_store_data;
  logic                  rob_commit_is_fp;

  logic                  rs_add_full_w;
  logic                  add_issue_valid_w;
  logic [3:0]            add_issue_op_w;
  logic [FP_DATA_W-1:0]  add_issue_vj_w, add_issue_vk_w;
  logic [TAG_W-1:0]      add_issue_dest_w;
  logic                  add_issue_ack_w;

  logic                  rs_mult_full_w;
  logic                  mult_issue_valid_w;
  logic [3:0]            mult_issue_op_w;
  logic [FP_DATA_W-1:0]  mult_issue_vj_w, mult_issue_vk_w;
  logic [TAG_W-1:0]      mult_issue_dest_w;
  logic                  mult_issue_ack_w;

  logic                  rs_load_full_w;
  logic                  load_issue_valid_w;
  logic [3:0]            load_issue_op_w;
  logic [31:0]           load_issue_base_w;
  logic [FP_DATA_W-1:0]  load_issue_vk_w;
  logic [31:0]           load_issue_imm_w;
  logic [TAG_W-1:0]      load_issue_dest_w;
  logic                  load_issue_ack_w;

  logic                  rs_alu_full_w;
  logic                  alu_issue_valid_w;
  logic [3:0]            alu_issue_op_w;
  logic [INT_DATA_W-1:0] alu_issue_vj_w, alu_issue_vk_w;
  logic [INT_DATA_W-1:0] alu_issue_br_imm_w, alu_issue_pc_w;
  logic [TAG_W-1:0]      alu_issue_dest_w;
  logic                  alu_issue_ack_w;

  logic                  fpadd_result_valid_w;
  logic [TAG_W-1:0]      fpadd_result_tag_w;
  logic [FP_DATA_W-1:0]  fpadd_result_value_w;
  logic                  fpadd_result_ack_w;

  logic                  fpmul_result_valid_w;
  logic [TAG_W-1:0]      fpmul_result_tag_w;
  logic [FP_DATA_W-1:0]  fpmul_result_value_w;
  logic                  fpmul_issue_ack_w;
  logic                  fpmul_result_ack_w;

  logic                  fpdiv_result_valid_w;
  logic [TAG_W-1:0]      fpdiv_result_tag_w;
  logic [FP_DATA_W-1:0]  fpdiv_result_value_w;
  logic                  fpdiv_issue_ack_w;
  logic                  fpdiv_result_ack_w;

  logic                  mem_result_valid_w;
  logic [TAG_W-1:0]      mem_result_tag_w;
  logic [FP_DATA_W-1:0]  mem_result_value_w;
  logic                  mem_result_is_store_w;
  logic [31:0]           mem_result_store_addr_w;
  logic [FP_DATA_W-1:0]  mem_result_store_data_w;
  logic                  mem_result_ack_w;

  logic                  alu_result_valid_w;
  logic [TAG_W-1:0]      alu_result_tag_w;
  logic [INT_DATA_W-1:0] alu_result_value_w;
  logic                  alu_result_branch_taken_w;
  logic [31:0]           alu_result_branch_target_w;
  logic [31:0]           alu_result_branch_pc_w;
  logic                  alu_result_ack_w;

  logic                  bht_predict_taken_w;
  logic                  bht_update_en_w;
  logic [31:0]           bht_update_pc_w;
  logic                  bht_actual_taken_w;

  logic                  commit_en_w;
  logic                  rat_commit_en_w;
  logic [4:0]            rat_commit_reg_w;
  logic [TAG_W-1:0]      rat_commit_tag_w;
  logic                  flush_w;
  logic [31:0]           flush_pc_w;
  logic                  store_commit_en_w;
  logic [31:0]           store_commit_addr_w;
  logic [FP_DATA_W-1:0]  store_commit_data_w;

  logic                  cdb_valid_w;
  logic [TAG_W-1:0]      cdb_tag_w;
  logic [FP_DATA_W-1:0]  cdb_value_w;
  logic                  cdb_branch_taken_w;
  logic [31:0]           cdb_branch_target_w;
  logic [31:0]           cdb_branch_pc_w;
  logic                  cdb_is_store_w;
  logic [31:0]           cdb_store_addr_w;
  logic [FP_DATA_W-1:0]  cdb_store_data_w;

  logic                  stall_w, dispatch_en_w;
  logic                  predict_redirect_w;
  logic [31:0]           predict_target_w;

  logic                  cb_q1, cb_q2;
  logic [TAG_W-1:0]      dq1, dq2;
  logic [FP_DATA_W-1:0]  dv1, dv2;

  logic rs_dest_full;
  always_comb begin
    case (dec_op)
      FOP_FPADD, FOP_FPSUB:         rs_dest_full = rs_add_full_w;
      FOP_FPMUL, FOP_FPDIV:         rs_dest_full = rs_mult_full_w;
      FOP_FLD,   FOP_FSD:           rs_dest_full = rs_load_full_w;
      FOP_INTADD, FOP_BEQ, FOP_BNE: rs_dest_full = rs_alu_full_w;
      default:                       rs_dest_full = 1'b1;
    endcase
  end

  assign stall_w            = dec_valid && !flush_w && (rob_full || rs_dest_full);
  assign dispatch_en_w      = dec_valid && !stall_w && !flush_w;
  assign predict_redirect_w = dispatch_en_w && dec_is_branch && bht_predict_taken_w;
  assign predict_target_w   = dec_pc + dec_imm;

  assign cb_q1 = commit_en_w && rob_commit_is_fp &&
                 !rob_commit_is_branch && !rob_commit_is_store &&
                 dec_rs1_is_fp &&
                 (rat_q1 != {TAG_W{1'b0}}) &&
                 (rat_q1 == rob_commit_tag);
  assign cb_q2 = commit_en_w && rob_commit_is_fp &&
                 !rob_commit_is_branch && !rob_commit_is_store &&
                 dec_rs2_is_fp &&
                 (rat_q2 != {TAG_W{1'b0}}) &&
                 (rat_q2 == rob_commit_tag);

  assign dq1 = cb_q1 ? {TAG_W{1'b0}}    : rat_q1;
  assign dq2 = cb_q2 ? {TAG_W{1'b0}}    : rat_q2;
  assign dv1 = cb_q1 ? rob_commit_value : rf_fp_v1;
  assign dv2 = cb_q2 ? rob_commit_value : rf_fp_v2;

  assign mult_issue_ack_w = (mult_issue_op_w == FOP_FPMUL)
                           ? fpmul_issue_ack_w : fpdiv_issue_ack_w;

  always_comb begin
    cdb_valid_w         = 1'b0;
    cdb_tag_w           = {TAG_W{1'b0}};
    cdb_value_w         = {FP_DATA_W{1'b0}};
    cdb_branch_taken_w  = 1'b0;
    cdb_branch_target_w = 32'h0;
    cdb_branch_pc_w     = 32'h0;
    cdb_is_store_w      = 1'b0;
    cdb_store_addr_w    = 32'h0;
    cdb_store_data_w    = {FP_DATA_W{1'b0}};
    alu_result_ack_w    = 1'b0;
    fpadd_result_ack_w  = 1'b0;
    mem_result_ack_w    = 1'b0;
    fpmul_result_ack_w  = 1'b0;
    fpdiv_result_ack_w  = 1'b0;

    if (alu_result_valid_w) begin
      cdb_valid_w         = 1'b1;
      cdb_tag_w           = alu_result_tag_w;
      cdb_value_w         = {{FP_DATA_W-INT_DATA_W{1'b0}}, alu_result_value_w};
      cdb_branch_taken_w  = alu_result_branch_taken_w;
      cdb_branch_target_w = alu_result_branch_target_w;
      cdb_branch_pc_w     = alu_result_branch_pc_w;
      alu_result_ack_w    = 1'b1;
    end else if (fpadd_result_valid_w) begin
      cdb_valid_w        = 1'b1;
      cdb_tag_w          = fpadd_result_tag_w;
      cdb_value_w        = fpadd_result_value_w;
      fpadd_result_ack_w = 1'b1;
    end else if (mem_result_valid_w) begin
      cdb_valid_w        = 1'b1;
      cdb_tag_w          = mem_result_tag_w;
      cdb_value_w        = mem_result_value_w;
      cdb_is_store_w     = mem_result_is_store_w;
      cdb_store_addr_w   = mem_result_store_addr_w;
      cdb_store_data_w   = mem_result_store_data_w;
      mem_result_ack_w   = 1'b1;
    end else if (fpmul_result_valid_w) begin
      cdb_valid_w        = 1'b1;
      cdb_tag_w          = fpmul_result_tag_w;
      cdb_value_w        = fpmul_result_value_w;
      fpmul_result_ack_w = 1'b1;
    end else if (fpdiv_result_valid_w) begin
      cdb_valid_w        = 1'b1;
      cdb_tag_w          = fpdiv_result_tag_w;
      cdb_value_w        = fpdiv_result_value_w;
      fpdiv_result_ack_w = 1'b1;
    end
  end

  instr_mem #(.DEPTH(IMEM_DEPTH)) u_imem (
    .addr(fetch_pc_w), .instr(imem_instr_w)
  );

  fetch u_fetch (
    .clk(clk), .rst_n(rst_n),
    .stall(stall_w), .flush(flush_w), .flush_pc(flush_pc_w),
    .predict_redirect(predict_redirect_w), .predict_target(predict_target_w),
    .fetch_pc(fetch_pc_w), .instr_in(imem_instr_w),
    .out_instr(f_out_instr), .out_pc(f_out_pc), .out_valid(f_out_valid)
  );

  decode #(
    .OP_FP(OP_FP), .OP_LOADFP(OP_LOADFP), .OP_STOREFP(OP_STOREFP),
    .OP_IMM(OP_IMM), .OP_BRANCH(OP_BRANCH),
    .F7_FADD(F7_FADD), .F7_FSUB(F7_FSUB), .F7_FMUL(F7_FMUL), .F7_FDIV(F7_FDIV),
    .FOP_FPADD(FOP_FPADD), .FOP_FPSUB(FOP_FPSUB),
    .FOP_FPMUL(FOP_FPMUL), .FOP_FPDIV(FOP_FPDIV),
    .FOP_FLD(FOP_FLD), .FOP_FSD(FOP_FSD),
    .FOP_INTADD(FOP_INTADD), .FOP_BEQ(FOP_BEQ), .FOP_BNE(FOP_BNE)
  ) u_decode (
    .clk(clk), .rst_n(rst_n),
    .in_instr(f_out_instr), .in_pc(f_out_pc), .in_valid(f_out_valid),
    .stall(stall_w), .flush(flush_w),
    .out_op(dec_op), .out_rs1(dec_rs1), .out_rs2(dec_rs2), .out_rd(dec_rd),
    .out_imm(dec_imm), .out_uses_imm(dec_uses_imm),
    .out_rs1_is_fp(dec_rs1_is_fp), .out_rs2_is_fp(dec_rs2_is_fp),
    .out_rd_is_fp(dec_rd_is_fp), .out_is_branch(dec_is_branch),
    .out_is_mem(dec_is_mem), .out_is_store(dec_is_store),
    .out_pc(dec_pc), .out_valid(dec_valid)
  );

  rat #(.FP_REGS(FP_REGS), .TAG_W(TAG_W)) u_rat (
    .clk(clk), .rst_n(rst_n),
    .rs1(dec_rs1), .rs2(dec_rs2), .q1(rat_q1), .q2(rat_q2),
    .dispatch_en(dispatch_en_w && dec_rd_is_fp &&
                 !dec_is_branch && !dec_is_store && (dec_rd != 5'h0)),
    .dispatch_rd(dec_rd), .dispatch_tag(rob_tail_tag),
    .commit_en(rat_commit_en_w), .commit_reg(rat_commit_reg_w),
    .commit_tag(rat_commit_tag_w), .flush(flush_w)
  );

  rob #(.ROB_SIZE(ROB_SIZE), .TAG_W(TAG_W), .DATA_W(FP_DATA_W)) u_rob (
    .clk(clk), .rst_n(rst_n),
    .dispatch_en(dispatch_en_w), .dispatch_dest_reg(dec_rd),
    .dispatch_is_branch(dec_is_branch), .dispatch_branch_pred(bht_predict_taken_w),
    .dispatch_is_store(dec_is_store), .dispatch_is_fp(dec_rd_is_fp),
    .rob_tail_tag(rob_tail_tag), .rob_full(rob_full),
    .cdb_valid(cdb_valid_w), .cdb_tag(cdb_tag_w), .cdb_value(cdb_value_w),
    .cdb_branch_taken(cdb_branch_taken_w), .cdb_branch_target(cdb_branch_target_w),
    .cdb_branch_pc(cdb_branch_pc_w), .cdb_is_store(cdb_is_store_w),
    .cdb_store_addr(cdb_store_addr_w), .cdb_store_data(cdb_store_data_w),
    .commit_valid(rob_commit_valid), .commit_tag(rob_commit_tag),
    .commit_dest_reg(rob_commit_dest_reg), .commit_value(rob_commit_value),
    .commit_is_branch(rob_commit_is_branch), .commit_branch_pred(rob_commit_branch_pred),
    .commit_branch_taken(rob_commit_branch_taken),
    .commit_branch_target(rob_commit_branch_target), .commit_branch_pc(rob_commit_branch_pc),
    .commit_is_store(rob_commit_is_store), .commit_store_addr(rob_commit_store_addr),
    .commit_store_data(rob_commit_store_data), .commit_is_fp(rob_commit_is_fp),
    .commit_en(commit_en_w), .flush(flush_w)
  );

  rs_add #(.DEPTH(RS_ADD_D), .TAG_W(TAG_W), .DATA_W(FP_DATA_W)) u_rs_add (
    .clk(clk), .rst_n(rst_n),
    .dispatch_en(dispatch_en_w && (dec_op == FOP_FPADD || dec_op == FOP_FPSUB)),
    .dispatch_op(dec_op), .dispatch_dest(rob_tail_tag),
    .dispatch_q1(dq1), .dispatch_q2(dq2), .dispatch_v1(dv1), .dispatch_v2(dv2),
    .rs_add_full(rs_add_full_w),
    .cdb_valid(cdb_valid_w), .cdb_tag(cdb_tag_w), .cdb_value(cdb_value_w),
    .issue_valid(add_issue_valid_w), .issue_op(add_issue_op_w),
    .issue_vj(add_issue_vj_w), .issue_vk(add_issue_vk_w),
    .issue_dest(add_issue_dest_w), .issue_ack(add_issue_ack_w), .flush(flush_w)
  );

  rs_mult #(.DEPTH(RS_MULT_D), .TAG_W(TAG_W), .DATA_W(FP_DATA_W)) u_rs_mult (
    .clk(clk), .rst_n(rst_n),
    .dispatch_en(dispatch_en_w && (dec_op == FOP_FPMUL || dec_op == FOP_FPDIV)),
    .dispatch_op(dec_op), .dispatch_dest(rob_tail_tag),
    .dispatch_q1(dq1), .dispatch_q2(dq2), .dispatch_v1(dv1), .dispatch_v2(dv2),
    .rs_mult_full(rs_mult_full_w),
    .cdb_valid(cdb_valid_w), .cdb_tag(cdb_tag_w), .cdb_value(cdb_value_w),
    .issue_valid(mult_issue_valid_w), .issue_op(mult_issue_op_w),
    .issue_vj(mult_issue_vj_w), .issue_vk(mult_issue_vk_w),
    .issue_dest(mult_issue_dest_w), .issue_ack(mult_issue_ack_w), .flush(flush_w)
  );

  rs_load #(.DEPTH(RS_LOAD_D), .TAG_W(TAG_W), .DATA_W(FP_DATA_W), .FOP_FLD(FOP_FLD)) u_rs_load (
    .clk(clk), .rst_n(rst_n),
    .dispatch_en(dispatch_en_w && dec_is_mem),
    .dispatch_op(dec_op), .dispatch_dest(rob_tail_tag),
    .dispatch_base(rf_int_v1), .dispatch_q2(dq2), .dispatch_v2(dv2),
    .dispatch_imm(dec_imm), .rs_load_full(rs_load_full_w),
    .cdb_valid(cdb_valid_w), .cdb_tag(cdb_tag_w), .cdb_value(cdb_value_w),
    .issue_valid(load_issue_valid_w), .issue_op(load_issue_op_w),
    .issue_base(load_issue_base_w), .issue_vk(load_issue_vk_w),
    .issue_imm(load_issue_imm_w), .issue_dest(load_issue_dest_w),
    .issue_ack(load_issue_ack_w), .flush(flush_w)
  );

  rs_alu #(.DEPTH(RS_ALU_D), .TAG_W(TAG_W), .DATA_W(INT_DATA_W)) u_rs_alu (
    .clk(clk), .rst_n(rst_n),
    .dispatch_en(dispatch_en_w && (dec_op == FOP_INTADD ||
                                   dec_op == FOP_BEQ || dec_op == FOP_BNE)),
    .dispatch_op(dec_op), .dispatch_dest(rob_tail_tag),
    .dispatch_v1(rf_int_v1), .dispatch_v2(rf_int_v2),
    .dispatch_uses_imm(dec_uses_imm), .dispatch_imm(dec_imm), .dispatch_pc(dec_pc),
    .rs_alu_full(rs_alu_full_w),
    .issue_valid(alu_issue_valid_w), .issue_op(alu_issue_op_w),
    .issue_vj(alu_issue_vj_w), .issue_vk(alu_issue_vk_w),
    .issue_br_imm(alu_issue_br_imm_w), .issue_dest(alu_issue_dest_w),
    .issue_pc(alu_issue_pc_w), .issue_ack(alu_issue_ack_w), .flush(flush_w)
  );

  fp_add_fu #(
    .TAG_W(TAG_W), .DATA_W(FP_DATA_W), .LATENCY(2), .CDW(2),
    .FOP_FPADD(FOP_FPADD), .FOP_FPSUB(FOP_FPSUB)
  ) u_fp_add_fu (
    .clk(clk), .rst_n(rst_n),
    .issue_valid(add_issue_valid_w), .issue_op(add_issue_op_w),
    .issue_vj(add_issue_vj_w), .issue_vk(add_issue_vk_w),
    .issue_dest(add_issue_dest_w), .issue_ack(add_issue_ack_w),
    .result_valid(fpadd_result_valid_w), .result_tag(fpadd_result_tag_w),
    .result_value(fpadd_result_value_w), .result_ack(fpadd_result_ack_w), .flush(flush_w)
  );

  fp_mul_fu #(.TAG_W(TAG_W), .DATA_W(FP_DATA_W), .LATENCY(6), .CDW(3)) u_fp_mul_fu (
    .clk(clk), .rst_n(rst_n),
    .issue_valid(mult_issue_valid_w && (mult_issue_op_w == FOP_FPMUL)),
    .issue_vj(mult_issue_vj_w), .issue_vk(mult_issue_vk_w),
    .issue_dest(mult_issue_dest_w), .issue_ack(fpmul_issue_ack_w),
    .result_valid(fpmul_result_valid_w), .result_tag(fpmul_result_tag_w),
    .result_value(fpmul_result_value_w), .result_ack(fpmul_result_ack_w), .flush(flush_w)
  );

  fp_div_fu #(.TAG_W(TAG_W), .DATA_W(FP_DATA_W), .LATENCY(15), .CDW(4)) u_fp_div_fu (
    .clk(clk), .rst_n(rst_n),
    .issue_valid(mult_issue_valid_w && (mult_issue_op_w == FOP_FPDIV)),
    .issue_vj(mult_issue_vj_w), .issue_vk(mult_issue_vk_w),
    .issue_dest(mult_issue_dest_w), .issue_ack(fpdiv_issue_ack_w),
    .result_valid(fpdiv_result_valid_w), .result_tag(fpdiv_result_tag_w),
    .result_value(fpdiv_result_value_w), .result_ack(fpdiv_result_ack_w), .flush(flush_w)
  );

  mem_fu #(
    .TAG_W(TAG_W), .DATA_W(FP_DATA_W), .ADDR_W(32),
    .DMEM_DEPTH(DMEM_DEPTH), .LATENCY(2), .CDW(2), .FOP_FLD(FOP_FLD)
  ) u_mem_fu (
    .clk(clk), .rst_n(rst_n),
    .issue_valid(load_issue_valid_w), .issue_op(load_issue_op_w),
    .issue_base(load_issue_base_w), .issue_vk(load_issue_vk_w),
    .issue_imm(load_issue_imm_w), .issue_dest(load_issue_dest_w),
    .issue_ack(load_issue_ack_w),
    .result_valid(mem_result_valid_w), .result_tag(mem_result_tag_w),
    .result_value(mem_result_value_w), .result_is_store(mem_result_is_store_w),
    .result_store_addr(mem_result_store_addr_w), .result_store_data(mem_result_store_data_w),
    .result_ack(mem_result_ack_w),
    .store_commit_en(store_commit_en_w), .store_commit_addr(store_commit_addr_w),
    .store_commit_data(store_commit_data_w), .flush(flush_w)
  );

  alu_fu #(
    .TAG_W(TAG_W), .DATA_W(INT_DATA_W), .LATENCY(1), .CDW(1),
    .FOP_INTADD(FOP_INTADD), .FOP_BEQ(FOP_BEQ), .FOP_BNE(FOP_BNE)
  ) u_alu_fu (
    .clk(clk), .rst_n(rst_n),
    .issue_valid(alu_issue_valid_w), .issue_op(alu_issue_op_w),
    .issue_vj(alu_issue_vj_w), .issue_vk(alu_issue_vk_w),
    .issue_br_imm(alu_issue_br_imm_w), .issue_dest(alu_issue_dest_w),
    .issue_pc(alu_issue_pc_w), .issue_ack(alu_issue_ack_w),
    .result_valid(alu_result_valid_w), .result_tag(alu_result_tag_w),
    .result_value(alu_result_value_w), .result_branch_taken(alu_result_branch_taken_w),
    .result_branch_target(alu_result_branch_target_w), .result_branch_pc(alu_result_branch_pc_w),
    .result_ack(alu_result_ack_w), .flush(flush_w)
  );

  bht #(.ENTRIES(BHT_ENTRIES), .IDX_W(BHT_IDX_W)) u_bht (
    .clk(clk), .rst_n(rst_n),
    .fetch_pc(dec_pc), .predict_taken(bht_predict_taken_w),
    .update_en(bht_update_en_w), .update_pc(bht_update_pc_w),
    .actual_taken(bht_actual_taken_w)
  );

  commit #(
    .FP_REGS(FP_REGS), .INT_REGS(INT_REGS),
    .FP_DATA_W(FP_DATA_W), .INT_DATA_W(INT_DATA_W), .TAG_W(TAG_W), .ADDR_W(32)
  ) u_commit (
    .clk(clk), .rst_n(rst_n),
    .commit_valid(rob_commit_valid), .commit_tag(rob_commit_tag),
    .commit_dest_reg(rob_commit_dest_reg), .commit_value(rob_commit_value),
    .commit_is_branch(rob_commit_is_branch), .commit_branch_pred(rob_commit_branch_pred),
    .commit_branch_taken(rob_commit_branch_taken),
    .commit_branch_target(rob_commit_branch_target), .commit_branch_pc(rob_commit_branch_pc),
    .commit_is_store(rob_commit_is_store), .commit_store_addr(rob_commit_store_addr),
    .commit_store_data(rob_commit_store_data), .commit_is_fp(rob_commit_is_fp),
    .commit_en(commit_en_w),
    .rat_commit_en(rat_commit_en_w), .rat_commit_reg(rat_commit_reg_w),
    .rat_commit_tag(rat_commit_tag_w),
    .rf_fp_rs1(dec_rs1), .rf_fp_rs2(dec_rs2), .rf_fp_v1(rf_fp_v1), .rf_fp_v2(rf_fp_v2),
    .rf_int_rs1(dec_rs1), .rf_int_rs2(dec_rs2), .rf_int_v1(rf_int_v1), .rf_int_v2(rf_int_v2),
    .flush(flush_w), .flush_pc(flush_pc_w),
    .store_commit_en(store_commit_en_w), .store_commit_addr(store_commit_addr_w),
    .store_commit_data(store_commit_data_w),
    .bht_update_en(bht_update_en_w), .bht_update_pc(bht_update_pc_w),
    .bht_actual_taken(bht_actual_taken_w), .stall(stall_w),
    .ipc_cycle_cnt(ipc_cycle_cnt), .ipc_commit_cnt(ipc_commit_cnt),
    .ipc_stall_cnt(ipc_stall_cnt), .ipc_flush_cnt(ipc_flush_cnt), .ipc_x100(ipc_x100)
  );

endmodule
