module rs_alu #(
  parameter DEPTH  = 2,
  parameter TAG_W  = 4,
  parameter DATA_W = 32
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               dispatch_en,
  input  logic [3:0]         dispatch_op,
  input  logic [TAG_W-1:0]   dispatch_dest,
  input  logic [DATA_W-1:0]  dispatch_v1,
  input  logic [DATA_W-1:0]  dispatch_v2,
  input  logic               dispatch_uses_imm,
  input  logic [DATA_W-1:0]  dispatch_imm,
  input  logic [DATA_W-1:0]  dispatch_pc,
  output logic               rs_alu_full,
  output logic               issue_valid,
  output logic [3:0]         issue_op,
  output logic [DATA_W-1:0]  issue_vj,
  output logic [DATA_W-1:0]  issue_vk,
  output logic [DATA_W-1:0]  issue_br_imm,
  output logic [TAG_W-1:0]   issue_dest,
  output logic [DATA_W-1:0]  issue_pc,
  input  logic               issue_ack,
  input  logic               flush
);

  logic              busy   [0:DEPTH-1];
  logic [3:0]        op     [0:DEPTH-1];
  logic [DATA_W-1:0] vj     [0:DEPTH-1];
  logic [DATA_W-1:0] vk     [0:DEPTH-1];
  logic [DATA_W-1:0] br_imm [0:DEPTH-1];
  logic [TAG_W-1:0]  dest   [0:DEPTH-1];
  logic [DATA_W-1:0] ipc    [0:DEPTH-1];

  logic [$clog2(DEPTH)-1:0] free_slot;
  logic                     free_found;
  logic [$clog2(DEPTH)-1:0] issue_slot;
  logic                     issue_found;

  always_comb begin
    free_slot  = {$clog2(DEPTH){1'b0}};
    free_found = 1'b0;
    for (int i = DEPTH-1; i >= 0; i--)
      if (!busy[i]) begin free_slot = i[$clog2(DEPTH)-1:0]; free_found = 1'b1; end
  end

  always_comb begin
    issue_slot  = {$clog2(DEPTH){1'b0}};
    issue_found = 1'b0;
    for (int i = DEPTH-1; i >= 0; i--)
      if (busy[i]) begin issue_slot = i[$clog2(DEPTH)-1:0]; issue_found = 1'b1; end
  end

  assign rs_alu_full  = !free_found;
  assign issue_valid  = issue_found;
  assign issue_op     = op    [issue_slot];
  assign issue_vj     = vj    [issue_slot];
  assign issue_vk     = vk    [issue_slot];
  assign issue_br_imm = br_imm[issue_slot];
  assign issue_dest   = dest  [issue_slot];
  assign issue_pc     = ipc   [issue_slot];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      for (int i = 0; i < DEPTH; i++) busy[i] <= 1'b0;
    end else begin
      if (issue_ack && issue_found) busy[issue_slot] <= 1'b0;
      if (dispatch_en && free_found) begin
        busy  [free_slot] <= 1'b1;
        op    [free_slot] <= dispatch_op;
        dest  [free_slot] <= dispatch_dest;
        ipc   [free_slot] <= dispatch_pc;
        br_imm[free_slot] <= dispatch_imm;
        vj    [free_slot] <= dispatch_v1;
        vk    [free_slot] <= dispatch_uses_imm ? dispatch_imm : dispatch_v2;
      end
    end
  end

endmodule
