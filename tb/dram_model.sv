// Command-level educational DRAM. One sampled command per rising clock edge.
module dram_model #(
    parameter integer BANKS = 2,
    parameter integer ROW_BITS = 2,
    parameter integer COL_BITS = 2,
    parameter integer T_RCD = 2, T_RAS = 4, T_RP = 2, T_RC = 6,
    parameter integer T_WR = 2, T_RFC = 3, T_REFI = 32
)(
    input  logic clk, rst,
    input  logic [2:0] cmd,
    input  logic [$clog2(BANKS)-1:0] bank,
    input  logic [ROW_BITS-1:0] row,
    input  logic [COL_BITS-1:0] col,
    input  logic [31:0] wdata,
    output logic read_valid,
    output logic [31:0] rdata,
    output logic [3:0] violation
);
    localparam logic [2:0] NOP=0, ACT=1, PRE=2, RD=3, WR=4, REF=5;
    localparam logic [3:0] OK=0, BAD_CMD=1, BANK_STATE=2, RCD=3, RAS=4,
                           RP=5, RC=6, WR_RECOVERY=7, RFC=8, REFI=9;
    localparam WORDS_PER_BANK = 1 << (ROW_BITS + COL_BITS);
    logic [BANKS-1:0] active;
    logic [ROW_BITS-1:0] open_row [0:BANKS-1];
    logic [31:0] cycle, refresh_allowed, refresh_due;
    logic [31:0] column_allowed [0:BANKS-1], precharge_allowed [0:BANKS-1];
    logic [31:0] activate_after_pre [0:BANKS-1], activate_after_act [0:BANKS-1];
    logic [31:0] write_recovered [0:BANKS-1];
    logic [31:0] storage [BANKS * WORDS_PER_BANK];
    localparam INDEX_BITS = $clog2(BANKS * WORDS_PER_BANK);
    wire [INDEX_BITS-1:0] index_word = INDEX_BITS'({bank, open_row[bank], col});
    wire [BANKS-1:0] refresh_bank_ready;
    for (genvar b = 0; b < BANKS; b++) begin : refresh_readiness
        assign refresh_bank_ready[b] = !active[b] && (cycle >= activate_after_pre[b]);
    end
    wire all_precharged = &refresh_bank_ready;

    always @(posedge clk) begin
        if (rst) begin
            cycle <= 0;
            active <= 0;
            refresh_allowed <= 0;
            refresh_due <= T_REFI;
            for (int b = 0; b < BANKS; b++) begin
                open_row[b] <= 0;
                column_allowed[b] <= 0;
                precharge_allowed[b] <= 0;
                activate_after_pre[b] <= 0;
                activate_after_act[b] <= 0;
                write_recovered[b] <= 0;
            end
            rdata <= 0;
            read_valid <= 0;
            violation <= OK;
        end else begin
            cycle <= cycle + 1;
            read_valid <= 0;
            violation <= OK;
            if (cycle > refresh_due && cmd != REF) violation <= REFI;
            else if (cmd != NOP && cycle < refresh_allowed) violation <= RFC;
            else if (cmd != NOP && cmd != REF && int'(bank) >= BANKS)
                violation <= BAD_CMD;
            else case (cmd)
                NOP: ;
                ACT: begin
                    if (active[bank]) violation <= BANK_STATE;
                    else if (cycle < activate_after_pre[bank]) violation <= RP;
                    else if (cycle < activate_after_act[bank]) violation <= RC;
                    else begin
                        active[bank] <= 1;
                        open_row[bank] <= row;
                        column_allowed[bank] <= cycle + T_RCD;
                        precharge_allowed[bank] <= cycle + T_RAS;
                        activate_after_act[bank] <= cycle + T_RC;
                    end
                end
                PRE: begin
                    if (!active[bank]) violation <= BANK_STATE;
                    else if (cycle < precharge_allowed[bank]) violation <= RAS;
                    else if (cycle < write_recovered[bank]) violation <= WR_RECOVERY;
                    else begin
                        active[bank] <= 0;
                        activate_after_pre[bank] <= cycle + T_RP;
                    end
                end
                RD, WR: begin
                    if (!active[bank]) violation <= BANK_STATE;
                    else if (cycle < column_allowed[bank]) violation <= RCD;
                    else if (cmd == WR) begin
                        storage[index_word] <= wdata;
                        write_recovered[bank] <= cycle + T_WR;
                    end else begin
                        rdata <= storage[index_word];
                        read_valid <= 1;
                    end
                end
                REF: begin
                    if (!all_precharged) violation <= BANK_STATE;
                    else begin
                        if (cycle > refresh_due) violation <= REFI;
                        refresh_allowed <= cycle + T_RFC;
                        refresh_due <= cycle + T_REFI;
                    end
                end
                default: violation <= BAD_CMD;
            endcase
        end
    end
endmodule
