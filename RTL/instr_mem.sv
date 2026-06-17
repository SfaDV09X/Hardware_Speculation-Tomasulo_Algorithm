module instr_mem #(
  parameter DEPTH = 256
)(
  input  logic [31:0] addr,
  output logic [31:0] instr
);

  logic [31:0] mem [0:DEPTH-1];

  initial begin
    for (int i = 0; i < DEPTH; i++) mem[i] = 32'h0000_0013;
    $readmemh("imem.hex", mem);
  end

  assign instr = mem[addr[31:2]];

endmodule
