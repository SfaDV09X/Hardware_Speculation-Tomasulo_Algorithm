module bht #(
  parameter ENTRIES = 16,
  parameter IDX_W   = 4
)(
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] fetch_pc,
  output logic        predict_taken,
  input  logic        update_en,
  input  logic [31:0] update_pc,
  input  logic        actual_taken
);

  logic [1:0]       bht_mem    [0:ENTRIES-1];
  logic [IDX_W-1:0] fetch_idx;
  logic [IDX_W-1:0] update_idx;
  logic [1:0]       curr_cnt;

  assign fetch_idx  = fetch_pc [IDX_W+1:2];
  assign update_idx = update_pc[IDX_W+1:2];
  assign predict_taken = bht_mem[fetch_idx][1];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) bht_mem[i] <= 2'b01;
    end else if (update_en) begin
      curr_cnt = bht_mem[update_idx];
      if (actual_taken)
        bht_mem[update_idx] <= (curr_cnt == 2'b11) ? 2'b11 : curr_cnt + 2'b01;
      else
        bht_mem[update_idx] <= (curr_cnt == 2'b00) ? 2'b00 : curr_cnt - 2'b01;
    end
  end

endmodule
