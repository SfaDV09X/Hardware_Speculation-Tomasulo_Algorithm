module fetch (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        stall,
  input  logic        flush,
  input  logic [31:0] flush_pc,
  input  logic        predict_redirect,
  input  logic [31:0] predict_target,
  output logic [31:0] fetch_pc,
  input  logic [31:0] instr_in,
  output logic [31:0] out_instr,
  output logic [31:0] out_pc,
  output logic        out_valid
);

  logic [31:0] pc_reg;
  assign fetch_pc = pc_reg;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      pc_reg <= 32'h0;
    else if (flush)
      pc_reg <= flush_pc;
    else if (!stall)
      pc_reg <= predict_redirect ? predict_target : pc_reg + 32'd4;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      out_instr <= 32'h0000_0013;
      out_pc    <= 32'h0;
      out_valid <= 1'b0;
    end else if (!stall) begin
      out_instr <= predict_redirect ? 32'h0000_0013 : instr_in;
      out_pc    <= predict_redirect ? 32'h0          : pc_reg;
      out_valid <= !predict_redirect;
    end
  end

endmodule
