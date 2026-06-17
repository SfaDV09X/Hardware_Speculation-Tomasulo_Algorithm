module fp_add_fu #(
  parameter TAG_W         = 4,
  parameter DATA_W        = 64,
  parameter LATENCY       = 2,
  parameter CDW           = 2,
  parameter [3:0] FOP_FPADD = 4'h0,
  parameter [3:0] FOP_FPSUB = 4'h1
)(
  input  logic               clk,
  input  logic               rst_n,
  input  logic               issue_valid,
  input  logic [3:0]         issue_op,
  input  logic [DATA_W-1:0]  issue_vj,
  input  logic [DATA_W-1:0]  issue_vk,
  input  logic [TAG_W-1:0]   issue_dest,
  output logic               issue_ack,
  output logic               result_valid,
  output logic [TAG_W-1:0]   result_tag,
  output logic [DATA_W-1:0]  result_value,
  input  logic               result_ack,
  input  logic               flush
);

  logic [CDW-1:0]    countdown;
  logic [DATA_W-1:0] lat_vj, lat_vk;
  logic [3:0]        lat_op;
  logic [TAG_W-1:0]  lat_dest;

  logic [DATA_W-1:0] fp_result;
  always_comb begin
    real a, b, r;
    a = $bitstoreal(lat_vj);
    b = $bitstoreal(lat_vk);
    case (lat_op)
      FOP_FPADD: r = a + b;
      FOP_FPSUB: r = a - b;
      default:   r = 0.0;
    endcase
    fp_result = $realtobits(r);
  end

  assign issue_ack = issue_valid && (countdown == {CDW{1'b0}}) && !result_valid;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || flush) begin
      countdown    <= {CDW{1'b0}};
      result_valid <= 1'b0;
      result_tag   <= {TAG_W{1'b0}};
      result_value <= {DATA_W{1'b0}};
      lat_vj       <= {DATA_W{1'b0}};
      lat_vk       <= {DATA_W{1'b0}};
      lat_op       <= 4'h0;
      lat_dest     <= {TAG_W{1'b0}};
    end else begin
      if (result_valid && result_ack) result_valid <= 1'b0;

      if (countdown == {{CDW-1{1'b0}}, 1'b1}) begin
        countdown    <= {CDW{1'b0}};
        result_valid <= 1'b1;
        result_tag   <= lat_dest;
        result_value <= fp_result;
      end else if (countdown != {CDW{1'b0}}) begin
        countdown <= countdown - {{CDW-1{1'b0}}, 1'b1};
      end

      if (issue_valid && (countdown == {CDW{1'b0}}) && !result_valid) begin
        lat_vj    <= issue_vj;
        lat_vk    <= issue_vk;
        lat_op    <= issue_op;
        lat_dest  <= issue_dest;
        countdown <= LATENCY[CDW-1:0];
      end
    end
  end

endmodule
