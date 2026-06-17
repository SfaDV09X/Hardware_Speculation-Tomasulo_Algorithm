module decode #(
  parameter [6:0] OP_FP      = 7'b101_0011,
  parameter [6:0] OP_LOADFP  = 7'b000_0111,
  parameter [6:0] OP_STOREFP = 7'b010_0111,
  parameter [6:0] OP_IMM     = 7'b001_0011,
  parameter [6:0] OP_BRANCH  = 7'b110_0011,
  parameter [6:0] F7_FADD    = 7'b000_0001,
  parameter [6:0] F7_FSUB    = 7'b000_0101,
  parameter [6:0] F7_FMUL    = 7'b000_1001,
  parameter [6:0] F7_FDIV    = 7'b000_1101,
  parameter [3:0] FOP_FPADD  = 4'h0,
  parameter [3:0] FOP_FPSUB  = 4'h1,
  parameter [3:0] FOP_FPMUL  = 4'h2,
  parameter [3:0] FOP_FPDIV  = 4'h3,
  parameter [3:0] FOP_FLD    = 4'h4,
  parameter [3:0] FOP_FSD    = 4'h5,
  parameter [3:0] FOP_INTADD = 4'h6,
  parameter [3:0] FOP_BEQ    = 4'hA,
  parameter [3:0] FOP_BNE    = 4'hB
)(
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] in_instr,
  input  logic [31:0] in_pc,
  input  logic        in_valid,
  input  logic        stall,
  input  logic        flush,
  output logic [3:0]  out_op,
  output logic [4:0]  out_rs1,
  output logic [4:0]  out_rs2,
  output logic [4:0]  out_rd,
  output logic [31:0] out_imm,
  output logic        out_uses_imm,
  output logic        out_rs1_is_fp,
  output logic        out_rs2_is_fp,
  output logic        out_rd_is_fp,
  output logic        out_is_branch,
  output logic        out_is_mem,
  output logic        out_is_store,
  output logic [31:0] out_pc,
  output logic        out_valid
);

  logic [6:0]  opcode;
  logic [2:0]  funct3;
  logic [6:0]  funct7;
  logic [4:0]  rs1_c, rs2_c, rd_c;
  logic [31:0] imm_i, imm_s, imm_b;

  assign opcode = in_instr[6:0];
  assign funct3 = in_instr[14:12];
  assign funct7 = in_instr[31:25];
  assign rd_c   = in_instr[11:7];
  assign rs1_c  = in_instr[19:15];
  assign rs2_c  = in_instr[24:20];

  assign imm_i = {{20{in_instr[31]}}, in_instr[31:20]};
  assign imm_s = {{20{in_instr[31]}}, in_instr[31:25], in_instr[11:7]};
  assign imm_b = {{19{in_instr[31]}}, in_instr[31], in_instr[7],
                  in_instr[30:25], in_instr[11:8], 1'b0};

  logic [3:0]  c_op;
  logic [31:0] c_imm;
  logic        c_uses_imm, c_rs1_is_fp, c_rs2_is_fp, c_rd_is_fp;
  logic        c_is_branch, c_is_mem, c_is_store;
  logic [4:0]  c_rd;

  always_comb begin
    c_op        = FOP_INTADD;
    c_imm       = 32'h0;
    c_uses_imm  = 1'b0;
    c_rs1_is_fp = 1'b0;
    c_rs2_is_fp = 1'b0;
    c_rd_is_fp  = 1'b0;
    c_is_branch = 1'b0;
    c_is_mem    = 1'b0;
    c_is_store  = 1'b0;
    c_rd        = rd_c;

    case (opcode)
      OP_FP: begin
        c_rs1_is_fp = 1'b1;
        c_rs2_is_fp = 1'b1;
        c_rd_is_fp  = 1'b1;
        case (funct7)
          F7_FADD: c_op = FOP_FPADD;
          F7_FSUB: c_op = FOP_FPSUB;
          F7_FMUL: c_op = FOP_FPMUL;
          F7_FDIV: c_op = FOP_FPDIV;
          default: c_op = FOP_FPADD;
        endcase
      end

      OP_LOADFP: begin
        c_op        = FOP_FLD;
        c_rs1_is_fp = 1'b0;
        c_rs2_is_fp = 1'b0;
        c_rd_is_fp  = 1'b1;
        c_imm       = imm_i;
        c_is_mem    = 1'b1;
      end

      OP_STOREFP: begin
        c_op        = FOP_FSD;
        c_rs1_is_fp = 1'b0;
        c_rs2_is_fp = 1'b1;
        c_rd_is_fp  = 1'b0;
        c_imm       = imm_s;
        c_is_mem    = 1'b1;
        c_is_store  = 1'b1;
        c_rd        = 5'h0;
      end

      OP_IMM: begin
        c_op       = FOP_INTADD;
        c_uses_imm = 1'b1;
        c_imm      = imm_i;
      end

      OP_BRANCH: begin
        c_is_branch = 1'b1;
        c_imm       = imm_b;
        c_rd        = 5'h0;
        case (funct3)
          3'b000:  c_op = FOP_BEQ;
          3'b001:  c_op = FOP_BNE;
          default: c_op = FOP_BEQ;
        endcase
      end

      default: begin end
    endcase
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      out_op        <= FOP_INTADD;
      out_rs1       <= 5'h0;
      out_rs2       <= 5'h0;
      out_rd        <= 5'h0;
      out_imm       <= 32'h0;
      out_uses_imm  <= 1'b0;
      out_rs1_is_fp <= 1'b0;
      out_rs2_is_fp <= 1'b0;
      out_rd_is_fp  <= 1'b0;
      out_is_branch <= 1'b0;
      out_is_mem    <= 1'b0;
      out_is_store  <= 1'b0;
      out_pc        <= 32'h0;
      out_valid     <= 1'b0;
    end else if (stall) begin
    end else begin
      out_op        <= c_op;
      out_rs1       <= rs1_c;
      out_rs2       <= rs2_c;
      out_rd        <= c_rd;
      out_imm       <= c_imm;
      out_uses_imm  <= c_uses_imm;
      out_rs1_is_fp <= c_rs1_is_fp;
      out_rs2_is_fp <= c_rs2_is_fp;
      out_rd_is_fp  <= c_rd_is_fp;
      out_is_branch <= c_is_branch;
      out_is_mem    <= c_is_mem;
      out_is_store  <= c_is_store;
      out_pc        <= in_pc;
      out_valid     <= in_valid;
    end
  end

endmodule
