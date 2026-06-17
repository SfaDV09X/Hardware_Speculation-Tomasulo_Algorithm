module mem_fu #(
  parameter TAG_W      = 4,
  parameter DATA_W     = 64,
  parameter ADDR_W     = 32,
  parameter DMEM_DEPTH = 256,
  parameter LATENCY    = 2,
  parameter CDW        = 2,
  parameter [3:0] FOP_FLD = 4'h4
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               issue_valid,
  input  logic [3:0]         issue_op,
  input  logic [ADDR_W-1:0]  issue_base,
  input  logic [DATA_W-1:0]  issue_vk,
  input  logic [ADDR_W-1:0]  issue_imm,
  input  logic [TAG_W-1:0]   issue_dest,
  output logic               issue_ack,
  output logic               result_valid,
  output logic [TAG_W-1:0]   result_tag,
  output logic [DATA_W-1:0]  result_value,
  output logic               result_is_store,
  output logic [ADDR_W-1:0]  result_store_addr,
  output logic [DATA_W-1:0]  result_store_data,
  input  logic               result_ack,
  input  logic               store_commit_en,
  input  logic [ADDR_W-1:0]  store_commit_addr,
  input  logic [DATA_W-1:0]  store_commit_data,
  input  logic               flush
);

  logic [DATA_W-1:0] dmem [0:DMEM_DEPTH-1];

  initial begin
    for (int i = 0; i < DMEM_DEPTH; i++) dmem[i] = {DATA_W{1'b0}};
    $readmemh("dmem.hex", dmem);
  end

  always_ff @(posedge clk) begin
    if (store_commit_en)
      dmem[store_commit_addr[ADDR_W-1:3]] <= store_commit_data;
  end

  logic [CDW-1:0]    countdown;
  logic [3:0]        lat_op;
  logic [ADDR_W-1:0] lat_base, lat_imm;
  logic [DATA_W-1:0] lat_vk;
  logic [TAG_W-1:0]  lat_dest;

  logic [ADDR_W-1:0] eff_addr;
  assign eff_addr  = lat_base + lat_imm;
  assign issue_ack = issue_valid && (countdown == {CDW{1'b0}}) && !result_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      countdown         <= {CDW{1'b0}};
      result_valid      <= 1'b0;
      result_tag        <= {TAG_W{1'b0}};
      result_value      <= {DATA_W{1'b0}};
      result_is_store   <= 1'b0;
      result_store_addr <= {ADDR_W{1'b0}};
      result_store_data <= {DATA_W{1'b0}};
      lat_op            <= 4'h0;
      lat_base          <= {ADDR_W{1'b0}};
      lat_imm           <= {ADDR_W{1'b0}};
      lat_vk            <= {DATA_W{1'b0}};
      lat_dest          <= {TAG_W{1'b0}};
    end else begin
      if (result_valid && result_ack) result_valid <= 1'b0;
      if (countdown == {{CDW-1{1'b0}}, 1'b1}) begin
        countdown    <= {CDW{1'b0}};
        result_valid <= 1'b1;
        result_tag   <= lat_dest;
        if (lat_op == FOP_FLD) begin
          result_value      <= dmem[eff_addr[ADDR_W-1:3]];
          result_is_store   <= 1'b0;
          result_store_addr <= {ADDR_W{1'b0}};
          result_store_data <= {DATA_W{1'b0}};
        end else begin
          result_value      <= {DATA_W{1'b0}};
          result_is_store   <= 1'b1;
          result_store_addr <= eff_addr;
          result_store_data <= lat_vk;
        end
      end else if (countdown != {CDW{1'b0}}) begin
        countdown <= countdown - {{CDW-1{1'b0}}, 1'b1};
      end
      if (issue_valid && (countdown == {CDW{1'b0}}) && !result_valid) begin
        lat_op    <= issue_op;
        lat_base  <= issue_base;
        lat_imm   <= issue_imm;
        lat_vk    <= issue_vk;
        lat_dest  <= issue_dest;
        countdown <= LATENCY[CDW-1:0];
      end
    end
  end

endmodule
