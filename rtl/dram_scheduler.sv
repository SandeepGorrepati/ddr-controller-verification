// Two banks, four rows per bank, four columns. Fixed timing matches dram_model.
// Source holds valid and payload through the command issue handshake.
module dram_scheduler(
 input wire clk,rst,valid,wr,
 input wire [4:0] addr,
 output wire ready,
 output reg [2:0] cmd,
 output reg bank,
 output wire [1:0] row,col
);
 localparam [2:0] NOP=0,ACT=1,PRE=2,RD=3,WR=4,REF=5;
 reg [1:0] opened;
 reg [1:0] tag[0:1];
 reg [2:0] wait_count;
 reg [5:0] age;
 assign row=addr[3:2];
 assign col=addr[1:0];
 assign ready=(cmd==RD || cmd==WR);
 // Stop accepting before the deadline to drain tRAS, tWR and both banks.
 always @* begin
   bank=addr[4];
   cmd=NOP;
   if (!rst && wait_count==0) begin
     if (age>=22) begin
       bank=opened[0] ? 1'b0 : 1'b1;
       cmd=(|opened) ? PRE : REF;
     end else if (valid) begin
       if (!opened[bank]) cmd=ACT;
       else if (tag[bank]!=row) cmd=PRE;
       else cmd=wr ? WR : RD;
     end
   end
 end
 always @(posedge clk) begin
   if (rst) begin
     age<=0; wait_count<=0; opened<=0; tag[0]<=0; tag[1]<=0;
   end else begin
     age<=age+1'b1;
     if (wait_count!=0) wait_count<=wait_count-1'b1;
     case(cmd)
       ACT: begin
         opened[bank]<=1; tag[bank]<=row;
         // Conservative four-cycle ACT spacing covers tRAS and tRCD.
`ifdef EARLY_COLUMN
         wait_count<=0;
`else
         wait_count<=3;
`endif
       end
       PRE: begin opened[bank]<=0; wait_count<=1; end
       WR: wait_count<=1;
       REF: begin age<=1; wait_count<=2; end
       default: ;
     endcase
   end
 end
endmodule
