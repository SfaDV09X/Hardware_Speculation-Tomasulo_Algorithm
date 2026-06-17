module rob #(
  parameter ROB_SIZE = 16,
  parameter TAG_W    = 4,
  parameter DATA_W   = 64
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               dispatch_en,
  input  logic [4:0]         dispatch_dest_reg,
  input  logic               dispatch_is_branch,
  input  logic               dispatch_branch_pred,
  input  logic               dispatch_is_store,
  input  logic               dispatch_is_fp,
  output logic [TAG_W-1:0]   rob_tail_tag,
  output logic               rob_full,
  input  logic               cdb_valid,
  input  logic [TAG_W-1:0]   cdb_tag,
  input  logic [DATA_W-1:0]  cdb_value,
  input  logic               cdb_branch_taken,
  input  logic [31:0]        cdb_branch_target,
  input  logic [31:0]        cdb_branch_pc,
  input  logic               cdb_is_store,
  input  logic [31:0]        cdb_store_addr,
  input  logic [DATA_W-1:0]  cdb_store_data,
  output logic               commit_valid,
  output logic [TAG_W-1:0]   commit_tag,
  output logic [4:0]         commit_dest_reg,
  output logic [DATA_W-1:0]  commit_value,
  output logic               commit_is_branch,
  output logic               commit_branch_pred,
  output logic               commit_branch_taken,
  output logic [31:0]        commit_branch_target,
  output logic [31:0]        commit_branch_pc,
  output logic               commit_is_store,
  output logic [31:0]        commit_store_addr,
  output logic [DATA_W-1:0]  commit_store_data,
  output logic               commit_is_fp,
  input  logic               commit_en,
  input  logic               flush
);

  logic              r_valid        [0:ROB_SIZE-1];
  logic              r_ready        [0:ROB_SIZE-1];
  logic [4:0]        r_dest_reg     [0:ROB_SIZE-1];
  logic [DATA_W-1:0] r_value        [0:ROB_SIZE-1];
  logic              r_is_branch    [0:ROB_SIZE-1];
  logic              r_branch_pred  [0:ROB_SIZE-1];
  logic              r_branch_taken [0:ROB_SIZE-1];
  logic [31:0]       r_branch_tgt   [0:ROB_SIZE-1];
  logic [31:0]       r_branch_pc    [0:ROB_SIZE-1];
  logic              r_is_store     [0:ROB_SIZE-1];
  logic [31:0]       r_store_addr   [0:ROB_SIZE-1];
  logic [DATA_W-1:0] r_store_data   [0:ROB_SIZE-1];
  logic              r_is_fp        [0:ROB_SIZE-1];

  logic [TAG_W-1:0] head, tail;

  function automatic [TAG_W-1:0] next_ptr(input [TAG_W-1:0] p);
    return (p == ROB_SIZE-1) ? {{TAG_W-1{1'b0}}, 1'b1}
                             : p + {{TAG_W-1{1'b0}}, 1'b1};
  endfunction

  assign rob_tail_tag         = tail;
  assign rob_full             = (next_ptr(tail) == head);
  assign commit_valid         = r_valid[head] & r_ready[head];
  assign commit_tag           = head;
  assign commit_dest_reg      = r_dest_reg[head];
  assign commit_value         = r_value[head];
  assign commit_is_branch     = r_is_branch[head];
  assign commit_branch_pred   = r_branch_pred[head];
  assign commit_branch_taken  = r_branch_taken[head];
  assign commit_branch_target = r_branch_tgt[head];
  assign commit_branch_pc     = r_branch_pc[head];
  assign commit_is_store      = r_is_store[head];
  assign commit_store_addr    = r_store_addr[head];
  assign commit_store_data    = r_store_data[head];
  assign commit_is_fp         = r_is_fp[head];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      head <= {{TAG_W-1{1'b0}}, 1'b1};
      tail <= {{TAG_W-1{1'b0}}, 1'b1};
      for (int i = 0; i < ROB_SIZE; i++) begin
        r_valid[i]        <= 1'b0;
        r_ready[i]        <= 1'b0;
        r_dest_reg[i]     <= 5'h0;
        r_value[i]        <= {DATA_W{1'b0}};
        r_is_branch[i]    <= 1'b0;
        r_branch_pred[i]  <= 1'b0;
        r_branch_taken[i] <= 1'b0;
        r_branch_tgt[i]   <= 32'h0;
        r_branch_pc[i]    <= 32'h0;
        r_is_store[i]     <= 1'b0;
        r_store_addr[i]   <= 32'h0;
        r_store_data[i]   <= {DATA_W{1'b0}};
        r_is_fp[i]        <= 1'b0;
      end
    end else begin
      if (cdb_valid && cdb_tag != {TAG_W{1'b0}}) begin
        r_ready[cdb_tag]        <= 1'b1;
        r_value[cdb_tag]        <= cdb_value;
        r_branch_taken[cdb_tag] <= cdb_branch_taken;
        r_branch_tgt[cdb_tag]   <= cdb_branch_target;
        r_branch_pc[cdb_tag]    <= cdb_branch_pc;
        r_store_addr[cdb_tag]   <= cdb_store_addr;
        r_store_data[cdb_tag]   <= cdb_store_data;
      end
      if (dispatch_en && !rob_full) begin
        r_valid[tail]        <= 1'b1;
        r_ready[tail]        <= 1'b0;
        r_dest_reg[tail]     <= dispatch_dest_reg;
        r_is_branch[tail]    <= dispatch_is_branch;
        r_branch_pred[tail]  <= dispatch_branch_pred;
        r_is_store[tail]     <= dispatch_is_store;
        r_is_fp[tail]        <= dispatch_is_fp;
        r_value[tail]        <= {DATA_W{1'b0}};
        r_branch_taken[tail] <= 1'b0;
        r_branch_tgt[tail]   <= 32'h0;
        r_branch_pc[tail]    <= 32'h0;
        r_store_addr[tail]   <= 32'h0;
        r_store_data[tail]   <= {DATA_W{1'b0}};
        tail                 <= next_ptr(tail);
      end
      if (commit_en && r_valid[head] && r_ready[head]) begin
        r_valid[head] <= 1'b0;
        r_ready[head] <= 1'b0;
        head          <= next_ptr(head);
      end
    end
  end

endmodule
