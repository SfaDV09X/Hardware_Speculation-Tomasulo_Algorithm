module commit #(
  parameter FP_REGS    = 32,
  parameter INT_REGS   = 32,
  parameter FP_DATA_W  = 64,
  parameter INT_DATA_W = 32,
  parameter TAG_W      = 4,
  parameter ADDR_W     = 32
)(
  input  logic                  clk,
  input  logic                  rst_n,
  input  logic                  commit_valid,
  input  logic [TAG_W-1:0]      commit_tag,
  input  logic [4:0]            commit_dest_reg,
  input  logic [FP_DATA_W-1:0]  commit_value,
  input  logic                  commit_is_branch,
  input  logic                  commit_branch_pred,
  input  logic                  commit_branch_taken,
  input  logic [ADDR_W-1:0]     commit_branch_target,
  input  logic [ADDR_W-1:0]     commit_branch_pc,
  input  logic                  commit_is_store,
  input  logic [ADDR_W-1:0]     commit_store_addr,
  input  logic [FP_DATA_W-1:0]  commit_store_data,
  input  logic                  commit_is_fp,
  output logic                  commit_en,
  output logic                  rat_commit_en,
  output logic [4:0]            rat_commit_reg,
  output logic [TAG_W-1:0]      rat_commit_tag,
  input  logic [4:0]            rf_fp_rs1,
  input  logic [4:0]            rf_fp_rs2,
  output logic [FP_DATA_W-1:0]  rf_fp_v1,
  output logic [FP_DATA_W-1:0]  rf_fp_v2,
  input  logic [4:0]            rf_int_rs1,
  input  logic [4:0]            rf_int_rs2,
  output logic [INT_DATA_W-1:0] rf_int_v1,
  output logic [INT_DATA_W-1:0] rf_int_v2,
  output logic                  flush,
  output logic [ADDR_W-1:0]     flush_pc,
  output logic                  store_commit_en,
  output logic [ADDR_W-1:0]     store_commit_addr,
  output logic [FP_DATA_W-1:0]  store_commit_data,
  output logic                  bht_update_en,
  output logic [ADDR_W-1:0]     bht_update_pc,
  output logic                  bht_actual_taken,
  input  logic                  stall,
  output logic [31:0]           ipc_cycle_cnt,
  output logic [31:0]           ipc_commit_cnt,
  output logic [31:0]           ipc_stall_cnt,
  output logic [31:0]           ipc_flush_cnt,
  output logic [31:0]           ipc_x100
);

  logic [FP_DATA_W-1:0]  fp_regfile  [0:FP_REGS-1];
  logic [INT_DATA_W-1:0] int_regfile [0:INT_REGS-1];

  assign rf_fp_v1  = fp_regfile[rf_fp_rs1];
  assign rf_fp_v2  = fp_regfile[rf_fp_rs2];
  assign rf_int_v1 = (rf_int_rs1 == 5'h0) ? {INT_DATA_W{1'b0}} : int_regfile[rf_int_rs1];
  assign rf_int_v2 = (rf_int_rs2 == 5'h0) ? {INT_DATA_W{1'b0}} : int_regfile[rf_int_rs2];

  logic mispredict;
  assign mispredict = commit_valid && commit_is_branch &&
                      (commit_branch_pred != commit_branch_taken);

  assign commit_en         = commit_valid;
  assign flush             = mispredict;
  assign flush_pc          = commit_branch_taken ? commit_branch_target
                                                 : commit_branch_pc + 32'd4;
  assign rat_commit_en     = commit_valid && commit_is_fp &&
                             !commit_is_branch && !commit_is_store &&
                             (commit_dest_reg != 5'h0);
  assign rat_commit_reg    = commit_dest_reg;
  assign rat_commit_tag    = commit_tag;
  assign store_commit_en   = commit_valid && commit_is_store;
  assign store_commit_addr = commit_store_addr;
  assign store_commit_data = commit_store_data;
  assign bht_update_en     = commit_valid && commit_is_branch;
  assign bht_update_pc     = commit_branch_pc;
  assign bht_actual_taken  = commit_branch_taken;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < FP_REGS;  i++) fp_regfile[i]  <= {FP_DATA_W{1'b0}};
      for (int i = 0; i < INT_REGS; i++) int_regfile[i] <= {INT_DATA_W{1'b0}};
      ipc_cycle_cnt  <= 32'h0;
      ipc_commit_cnt <= 32'h0;
      ipc_stall_cnt  <= 32'h0;
      ipc_flush_cnt  <= 32'h0;
    end else begin
      if (commit_valid && !commit_is_branch && !commit_is_store) begin
        if (commit_is_fp)
          fp_regfile[commit_dest_reg] <= commit_value;
        else if (commit_dest_reg != 5'h0)
          int_regfile[commit_dest_reg] <= commit_value[INT_DATA_W-1:0];
      end
      ipc_cycle_cnt <= ipc_cycle_cnt + 32'd1;
      if (commit_valid && !mispredict) ipc_commit_cnt <= ipc_commit_cnt + 32'd1;
      if (stall)                       ipc_stall_cnt  <= ipc_stall_cnt  + 32'd1;
      if (mispredict)                  ipc_flush_cnt  <= ipc_flush_cnt  + 32'd1;
    end
  end

  assign ipc_x100 = (ipc_cycle_cnt == 32'h0) ? 32'h0
                  : ((ipc_commit_cnt * 32'd100) / ipc_cycle_cnt);

endmodule
