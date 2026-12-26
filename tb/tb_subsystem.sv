// Simulation adapter for aligned, full-strobe AXI4-Lite traffic.
// One transfer at a time. AW and W are accepted together.
`timescale 1ns/1ps
module tb_subsystem;
  reg clk=0,rst=1,cpu_clk=0;
  always #5 clk=~clk;
  wire [31:0] pc,x10;
  wire illegal;
  core_pipe5 #(.IMEM_HEX("build/soc.hex")) cpu
    (.clk(cpu_clk),.rst(rst),.pc(pc),.illegal_insn(illegal),.dbg_x10(x10));
  reg awvalid=0,wvalid=0,arvalid=0,bready=0,rready=0;
  reg [31:0] awaddr,araddr,wdata;
  reg bvalid=0,rvalid=0;
  wire [31:0] dram_data;
  reg [31:0] rdata;
  wire wr=awvalid && wvalid;
  wire valid=(wr || arvalid) && !bvalid && !rvalid;
  wire [4:0] addr=wr ? awaddr[6:2] : araddr[6:2];
  wire ready,bank,read_valid;
  wire [2:0] cmd;
  wire [1:0] row,col;
  wire [3:0] violation;
  wire awready=ready && wr, wready=awready, arready=ready && !wr;
  dram_scheduler sched(.*);
  dram_model dram(.rdata(dram_data),.*);
  integer refs=0,reads=0,writes=0,acts=0,pre=0;
  always @(posedge clk) begin
    if (rst) begin bvalid<=0; rvalid<=0; end
    else begin
      if (bvalid && bready) bvalid<=0;
      if (rvalid && rready) rvalid<=0;
      if (awready && wready) bvalid<=1;
      if (read_valid) begin rvalid<=1; rdata<=dram_data; end
      case (cmd)
        1: acts<=acts+1;
        2: pre<=pre+1;
        3: reads<=reads+1;
        4: writes<=writes+1;
        5: refs<=refs+1;
      endcase
    end
  end
  always @(negedge clk) if (!rst && violation!==0)
    $fatal(1,"DRAM violation=%0d",violation);
  task automatic transfer(input bit store,input [31:0] a,d);
    begin
      if (a[31:7]!==0 || a[1:0]!==0) $fatal(1,"address outside test aperture");
      @(negedge clk);
      awaddr=a; araddr=a; wdata=d;
      awvalid=store; wvalid=store; arvalid=!store;
      do @(posedge clk); while (!(store ? awready && wready : arready));
      @(negedge clk); awvalid=0; wvalid=0; arvalid=0;
      wait(store ? bvalid : rvalid);
      repeat(2) @(negedge clk);
      bready=store; rready=!store;
      @(negedge clk); bready=0; rready=0;
    end
  endtask
  task automatic step_cpu;
    begin
      @(negedge clk); #1 cpu_clk=1; #2 cpu_clk=0; #1;
    end
  endtask
  integer i,k;
  reg [31:0] shadow[0:31];
  initial begin
    repeat(3) step_cpu();
    rst=0;
    // Keep CPU paused while exercising the command path independently.
    for(i=0;i<32;i=i+1) begin
      shadow[i]=32'h5a001234 ^ (i*37);
      transfer(1,i*4,shadow[i]);
    end
    for(i=0;i<128;i=i+1) begin
      k=(i*13)%32;
      if(i%5==0) begin
        shadow[k]=32'hdead0000+i;
        transfer(1,k*4,shadow[k]);
      end else begin
        transfer(0,k*4,0);
        if(rdata!==shadow[k]) $fatal(1,"shadow mismatch word %0d",k);
      end
    end
    for(i=0;i<32;i=i+1) begin
      transfer(0,i*4,0);
      if(rdata!==shadow[i]) $fatal(1,"final mismatch word %0d",i);
    end
    // Hold pipeline between cycles and override the internal RAM read wire.
    // Poison local RAM after stores so a local-only read cannot pass.
    for(i=0;i<40;i=i+1) begin
      if(illegal) $fatal(1,"illegal CPU instruction");
      if(cpu.exmem_is_load || cpu.exmem_is_store) begin
        transfer(cpu.exmem_is_store,cpu.exmem_alu,cpu.exmem_store_data);
        if(cpu.exmem_is_load) force cpu.dmem_rdata=rdata;
      end
      step_cpu();
      release cpu.dmem_rdata;
      cpu.dmem[0]=32'hbad0bad0;
      cpu.dmem[16]=32'hbad1bad1;
    end
    if(x10!==85 || reads!=136 || writes!=60 || refs<2 || acts<2 || pre<2)
      $fatal(1,"CPU result=%h reads=%0d writes=%0d refs=%0d",x10,reads,writes,refs);
    $display("PASS: 192 shadow transfers + 4 CPU transfers x10=%0d ACT=%0d PRE=%0d REF=%0d",x10,acts,pre,refs);
    $finish;
  end
  initial #100000 $fatal(1,"subsystem timeout");
endmodule
