module alu_fu #(
  parameter TAG_W         = 4,
  parameter DATA_W        = 32,
  parameter LATENCY       = 1,
  parameter CDW           = 1,
  parameter [3:0] FOP_INTADD = 4'h6,
  parameter [3:0] FOP_BEQ    = 4'hA,
  parameter [3:0] FOP_BNE    = 4'hB
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               issue_valid,
  input  logic [3:0]         issue_op,
  input  logic [DATA_W-1:0]  issue_vj,
  input  logic [DATA_W-1:0]  issue_vk,
  input  logic [DATA_W-1:0]  issue_br_imm,
  input  logic [TAG_W-1:0]   issue_dest,
  input  logic [DATA_W-1:0]  issue_pc,
  output logic               issue_ack,
  output logic               result_valid,
  output logic [TAG_W-1:0]   result_tag,
  output logic [DATA_W-1:0]  result_value,
  output logic               result_branch_taken,
  output logic [DATA_W-1:0]  result_branch_target,
  output logic [DATA_W-1:0]  result_branch_pc,
  input  logic               result_ack,
  input  logic               flush
);

  logic [CDW-1:0]    countdown;
  logic [3:0]        lat_op;
  logic [DATA_W-1:0] lat_vj, lat_vk, lat_br_imm, lat_pc;
  logic [TAG_W-1:0]  lat_dest;

  logic [DATA_W-1:0] alu_out;
  logic              br_taken;

  always_comb begin
    alu_out  = {DATA_W{1'b0}};
    br_taken = 1'b0;
    case (lat_op)
      FOP_INTADD: alu_out  = lat_vj + lat_vk;
      FOP_BEQ:    br_taken = (lat_vj == lat_vk);
      FOP_BNE:    br_taken = (lat_vj != lat_vk);
      default:    alu_out  = {DATA_W{1'b0}};
    endcase
  end

  assign issue_ack = issue_valid && (countdown == {CDW{1'b0}}) && !result_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      countdown            <= {CDW{1'b0}};
      result_valid         <= 1'b0;
      result_tag           <= {TAG_W{1'b0}};
      result_value         <= {DATA_W{1'b0}};
      result_branch_taken  <= 1'b0;
      result_branch_target <= {DATA_W{1'b0}};
      result_branch_pc     <= {DATA_W{1'b0}};
      lat_op               <= 4'h0;
      lat_vj               <= {DATA_W{1'b0}};
      lat_vk               <= {DATA_W{1'b0}};
      lat_br_imm           <= {DATA_W{1'b0}};
      lat_pc               <= {DATA_W{1'b0}};
      lat_dest             <= {TAG_W{1'b0}};
    end else begin
      if (result_valid && result_ack) result_valid <= 1'b0;

      if (countdown == {{CDW-1{1'b0}}, 1'b1}) begin
        countdown            <= {CDW{1'b0}};
        result_valid         <= 1'b1;
        result_tag           <= lat_dest;
        result_value         <= alu_out;
        result_branch_taken  <= br_taken;
        result_branch_target <= lat_pc + lat_br_imm;
        result_branch_pc     <= lat_pc;
      end else if (countdown != {CDW{1'b0}}) begin
        countdown <= countdown - {{CDW-1{1'b0}}, 1'b1};
      end

      if (issue_valid && (countdown == {CDW{1'b0}}) && !result_valid) begin
        lat_op     <= issue_op;
        lat_vj     <= issue_vj;
        lat_vk     <= issue_vk;
        lat_br_imm <= issue_br_imm;
        lat_pc     <= issue_pc;
        lat_dest   <= issue_dest;
        countdown  <= LATENCY[CDW-1:0];
      end
    end
  end

endmodule
