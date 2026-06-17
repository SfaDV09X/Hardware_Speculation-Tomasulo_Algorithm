module rat #(
  parameter FP_REGS = 32,
  parameter TAG_W   = 4
)(
  input  logic             clk,
  input  logic             rst_n,
  input  logic [4:0]       rs1,
  input  logic [4:0]       rs2,
  output logic [TAG_W-1:0] q1,
  output logic [TAG_W-1:0] q2,
  input  logic             dispatch_en,
  input  logic [4:0]       dispatch_rd,
  input  logic [TAG_W-1:0] dispatch_tag,
  input  logic             commit_en,
  input  logic [4:0]       commit_reg,
  input  logic [TAG_W-1:0] commit_tag,
  input  logic             flush
);

  logic [TAG_W-1:0] rat_tag   [0:FP_REGS-1];
  logic             rat_valid [0:FP_REGS-1];

  assign q1 = rat_valid[rs1] ? rat_tag[rs1] : {TAG_W{1'b0}};
  assign q2 = rat_valid[rs2] ? rat_tag[rs2] : {TAG_W{1'b0}};

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      for (int i = 0; i < FP_REGS; i++) begin
        rat_valid[i] <= 1'b0;
        rat_tag[i]   <= {TAG_W{1'b0}};
      end
    end else begin
      if (commit_en && commit_reg != 5'h0)
        if (rat_valid[commit_reg] && rat_tag[commit_reg] == commit_tag)
          rat_valid[commit_reg] <= 1'b0;
      if (dispatch_en && dispatch_rd != 5'h0) begin
        rat_valid[dispatch_rd] <= 1'b1;
        rat_tag[dispatch_rd]   <= dispatch_tag;
      end
    end
  end

endmodule
