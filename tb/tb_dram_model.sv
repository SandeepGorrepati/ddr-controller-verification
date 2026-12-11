module tb_dram_model;
    logic clk = 0;
    always #5 clk = !clk;
    logic rst = 1;
    logic [2:0] cmd;
    logic bank;
    logic [1:0] row, col;
    logic [31:0] wdata, rdata;
    logic read_valid;
    logic [3:0] violation;
    int checks = 0;
    dram_model #(.T_RC(8)) dut (.*);

    localparam NOP=0, ACT=1, PRE=2, RD=3, WR=4, REF=5;

    task automatic issue(input logic [2:0] op, input logic b, input logic [1:0] r,
                         input logic [3:0] expected_error,
                         input logic [31:0] data = 0);
        @(negedge clk);
        rst = 0;
        cmd = op;
        bank = b;
        row = r;
        col = 1;
        wdata = data;
        @(posedge clk);
        #1;
        if (violation !== expected_error)
            $fatal(1, "cmd=%0d bank=%0d got violation=%0d expected=%0d",
                   op, b, violation, expected_error);
        if (read_valid !== (op == RD && expected_error == 0))
            $fatal(1, "unexpected read_valid from cmd=%0d", op);
        if (read_valid && rdata !== data)
            $fatal(1, "row data got=%08x expected=%08x", rdata, data);
        checks++;
    endtask

    initial begin
        issue(3'd7, 0, 0, 1);  // cycle 0: invalid encoding
        issue(RD,  0, 0, 2);   // closed bank
        issue(ACT, 0, 1, 0);
        issue(WR,  0, 0, 3);   // tRCD
        issue(WR,  0, 0, 0, 32'hdada1001);
        issue(PRE, 0, 0, 4);   // tRAS
        issue(WR,  0, 0, 0, 32'hdada1002);
        issue(PRE, 0, 0, 7);   // tWR
        issue(PRE, 0, 0, 0);
        issue(ACT, 0, 2, 5);   // tRP
        issue(ACT, 0, 2, 0);   // tRC and tRP exact boundary
        issue(ACT, 0, 0, 2);   // already open
        issue(WR,  0, 0, 0, 32'hbeef2001);
        issue(ACT, 1, 1, 0);   // bank independence
        issue(REF, 0, 0, 2);   // open banks prevent refresh
        issue(WR,  1, 0, 0, 32'hcafe3001);
        issue(RD,  0, 0, 0, 32'hbeef2001);
        issue(PRE, 1, 0, 0);
        issue(PRE, 0, 0, 0);
        issue(REF, 0, 0, 2);   // wait tRP on all banks
        issue(REF, 0, 0, 0);
        issue(ACT, 0, 1, 8);   // tRFC
        issue(REF, 0, 0, 8);
        issue(ACT, 0, 1, 0);
        issue(NOP, 0, 0, 0);
        issue(RD,  0, 0, 0, 32'hdada1002); // row selection and refresh retention
        issue(PRE, 0, 0, 4);
        issue(PRE, 0, 0, 0);
        issue(NOP, 0, 0, 0);
        repeat (24) issue(NOP, 0, 0, 0); // through refresh deadline (cycle 52)
        issue(NOP, 0, 0, 9);
        issue(REF, 0, 0, 9);   // late refresh reports error and recovers
        issue(NOP, 0, 0, 0);
        issue(NOP, 0, 0, 0);
        issue(ACT, 0, 1, 0);
        issue(NOP, 0, 0, 0);
        issue(RD,  0, 0, 0, 32'hdada1002);
        @(negedge clk) rst = 1;
        @(posedge clk);
        #1;
        issue(RD, 0, 0, 2);
        issue(ACT, 0, 1, 0);
        repeat (3) issue(NOP, 0, 0, 0);
        issue(PRE, 0, 0, 0);   // exactly tRAS
        issue(NOP, 0, 0, 0);
        issue(ACT, 0, 1, 6);   // tRP satisfied, tRC still outstanding
        issue(NOP, 0, 0, 0);
        issue(ACT, 0, 1, 0);   // exactly tRC
        $display("PASS: DRAM command model checks=%0d", checks);
        $finish;
    end
    initial begin #3000; $fatal(1, "DRAM model watchdog"); end
endmodule
