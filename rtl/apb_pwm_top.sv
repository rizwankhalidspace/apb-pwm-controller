`timescale 1ns / 1ps

module apb_pwm_top #(
    parameter int NUM_CHANNELS = 4
) (
    input  logic                    pclk,
    input  logic                    presetn,
    input  logic [7:0]              paddr,
    input  logic                    psel,
    input  logic                    penable,
    input  logic                    pwrite,
    input  logic [31:0]             pwdata,
    output logic [31:0]             prdata,
    output logic                    pready,
    output logic                    pslverr,

    input  logic                    fault_in,
    output logic [NUM_CHANNELS-1:0] pwm_h,
    output logic [NUM_CHANNELS-1:0] pwm_l
);

    // Register Offsets
    localparam logic [7:0] ADDR_CTRL     = 8'h00;
    localparam logic [7:0] ADDR_PERIOD   = 8'h04;
    localparam logic [7:0] ADDR_DEADTIME = 8'h08;
    localparam logic [7:0] ADDR_STATUS   = 8'h0C;
    localparam logic [7:0] ADDR_DUTY_0   = 8'h10;

    // Tie off unused upper APB write bits for clean -Wall lint
    wire _unused_ok = &{1'b0, pwdata[31:16]};

    // Configuration Registers
    logic [NUM_CHANNELS-1:0] reg_ch_en;
    logic                    reg_pol;
    logic                    reg_comp_en;
    logic [15:0]             reg_period;
    logic [7:0]              reg_dt_cycles;
    logic [15:0]             reg_duty [NUM_CHANNELS];
    logic                    fault_flag;

    // 2-FF Synchronizer for asynchronous fault_in
    logic fault_sync_0, fault_sync_1;
    always_ff @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            fault_sync_0 <= 1'b0;
            fault_sync_1 <= 1'b0;
        end else begin
            fault_sync_0 <= fault_in;
            fault_sync_1 <= fault_sync_0;
        end
    end

    // APB Handshake
    wire apb_write = psel && penable && pwrite;
    wire apb_read  = psel && !pwrite;

    assign pready  = 1'b1;
    assign pslverr = 1'b0;

    // Register Writes & Sticky Fault Latch
    always_ff @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            reg_ch_en     <= '0;
            reg_pol       <= 1'b0;
            reg_comp_en   <= 1'b0;
            reg_period    <= 16'd0;
            reg_dt_cycles <= 8'd0;
            fault_flag    <= 1'b0;
            for (int i = 0; i < NUM_CHANNELS; i++) begin
                reg_duty[i] <= 16'd0;
            end
        end else begin
            if (fault_sync_1) begin
                fault_flag <= 1'b1;
            end else if (apb_write && (paddr == ADDR_STATUS) && pwdata[NUM_CHANNELS]) begin
                fault_flag <= 1'b0; // W1C
            end

            if (apb_write) begin
                case (paddr)
                    ADDR_CTRL: begin
                        reg_ch_en   <= pwdata[NUM_CHANNELS-1:0];
                        reg_pol     <= pwdata[4];
                        reg_comp_en <= pwdata[5];
                    end
                    ADDR_PERIOD:   reg_period    <= pwdata[15:0];
                    ADDR_DEADTIME: reg_dt_cycles <= pwdata[7:0];
                    default: begin
                        for (int i = 0; i < NUM_CHANNELS; i++) begin
                            if (paddr == (ADDR_DUTY_0 + 8'(i * 4))) begin
                                reg_duty[i] <= pwdata[15:0];
                            end
                        end
                    end
                endcase
            end
        end
    end

    logic [NUM_CHANNELS-1:0] pwm_raw;
    logic [NUM_CHANNELS-1:0] ch_running;

    // Register Reads
    always_comb begin
        prdata = 32'd0;
        if (apb_read) begin
            case (paddr)
                ADDR_CTRL: begin
                    prdata[NUM_CHANNELS-1:0] = reg_ch_en;
                    prdata[4]                = reg_pol;
                    prdata[5]                = reg_comp_en;
                end
                ADDR_PERIOD:   prdata = {16'd0, reg_period};
                ADDR_DEADTIME: prdata = {24'd0, reg_dt_cycles};
                ADDR_STATUS: begin
                    prdata[NUM_CHANNELS-1:0] = ch_running;
                    prdata[NUM_CHANNELS]     = fault_flag;
                end
                default: begin
                    for (int i = 0; i < NUM_CHANNELS; i++) begin
                        if (paddr == (ADDR_DUTY_0 + 8'(i * 4))) begin
                            prdata = {16'd0, reg_duty[i]};
                        end
                    end
                end
            endcase
        end
    end

    // Parameterized Multi-Channel Instantiation
    genvar ch;
    generate
        for (ch = 0; ch < NUM_CHANNELS; ch++) begin : gen_pwm_ch
            pwm_core u_pwm_core (
                .clk        (pclk),
                .rst_n      (presetn),
                .en         (reg_ch_en[ch] && !fault_flag),
                .pol        (reg_pol),
                .period_cfg (reg_period),
                .duty_cfg   (reg_duty[ch]),
                .pwm_raw    (pwm_raw[ch]),
                .running    (ch_running[ch])
            );

            deadtime_gen u_deadtime_gen (
                .clk          (pclk),
                .rst_n        (presetn),
                .en           (reg_ch_en[ch]),
                .comp_en      (reg_comp_en),
                .fault_active (fault_flag || fault_sync_1),
                .dt_cycles    (reg_dt_cycles),
                .pwm_raw      (pwm_raw[ch]),
                .pwm_h        (pwm_h[ch]),
                .pwm_l        (pwm_l[ch])
            );
        end
    endgenerate

endmodule
