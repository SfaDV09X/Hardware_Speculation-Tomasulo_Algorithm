module rs_mult #(
  parameter DEPTH  = 2,
  parameter TAG_W  = 4,
  parameter DATA_W = 64
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               dispatch_en,
  input  logic [3:0]         dispatch_op,
  input  logic [TAG_W-1:0]   dispatch_dest,
  input  logic [TAG_W-1:0]   dispatch_q1,
  input  logic [TAG_W-1:0]   dispatch_q2,
  input  logic [DATA_W-1:0]  dispatch_v1,
  input  logic [DATA_W-1:0]  dispatch_v2,
  output logic               rs_mult_full,
  input  logic               cdb_valid,
  input  logic [TAG_W-1:0]   cdb_tag,
  input  logic [DATA_W-1:0]  cdb_value,
  output logic               issue_valid,
  output logic [3:0]         issue_op,
  output logic [DATA_W-1:0]  issue_vj,
  output logic [DATA_W-1:0]  issue_vk,
  output logic [TAG_W-1:0]   issue_dest,
  input  logic               issue_ack,
  input  logic               flush
);

  logic              busy [0:DEPTH-1];
  logic [3:0]        op   [0:DEPTH-1];
  logic [DATA_W-1:0] vj   [0:DEPTH-1];
  logic [DATA_W-1:0] vk   [0:DEPTH-1];
  logic [TAG_W-1:0]  qj   [0:DEPTH-1];
  logic [TAG_W-1:0]  qk   [0:DEPTH-1];
  logic [TAG_W-1:0]  dest [0:DEPTH-1];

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
      if (busy[i] && qj[i] == {TAG_W{1'b0}} && qk[i] == {TAG_W{1'b0}})
        begin issue_slot = i[$clog2(DEPTH)-1:0]; issue_found = 1'b1; end
  end

  assign rs_mult_full = !free_found;
  assign issue_valid  = issue_found;
  assign issue_op     = op  [issue_slot];
  assign issue_vj     = vj  [issue_slot];
  assign issue_vk     = vk  [issue_slot];
  assign issue_dest   = dest[issue_slot];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      for (int i = 0; i < DEPTH; i++) busy[i] <= 1'b0;
    end else begin
      if (cdb_valid && cdb_tag != {TAG_W{1'b0}})
        for (int i = 0; i < DEPTH; i++)
          if (busy[i]) begin
            if (qj[i] == cdb_tag) begin vj[i] <= cdb_value; qj[i] <= {TAG_W{1'b0}}; end
            if (qk[i] == cdb_tag) begin vk[i] <= cdb_value; qk[i] <= {TAG_W{1'b0}}; end
          end
      if (issue_ack && issue_found) busy[issue_slot] <= 1'b0;
      if (dispatch_en && free_found) begin
        busy[free_slot] <= 1'b1;
        op  [free_slot] <= dispatch_op;
        dest[free_slot] <= dispatch_dest;
        if (dispatch_q1 == {TAG_W{1'b0}}) begin
          vj[free_slot] <= dispatch_v1; qj[free_slot] <= {TAG_W{1'b0}};
        end else if (cdb_valid && cdb_tag == dispatch_q1) begin
          vj[free_slot] <= cdb_value;  qj[free_slot] <= {TAG_W{1'b0}};
        end else begin
          vj[free_slot] <= {DATA_W{1'b0}}; qj[free_slot] <= dispatch_q1;
        end
        if (dispatch_q2 == {TAG_W{1'b0}}) begin
          vk[free_slot] <= dispatch_v2; qk[free_slot] <= {TAG_W{1'b0}};
        end else if (cdb_valid && cdb_tag == dispatch_q2) begin
          vk[free_slot] <= cdb_value;  qk[free_slot] <= {TAG_W{1'b0}};
        end else begin
          vk[free_slot] <= {DATA_W{1'b0}}; qk[free_slot] <= dispatch_q2;
        end
      end
    end
  end

endmodule
