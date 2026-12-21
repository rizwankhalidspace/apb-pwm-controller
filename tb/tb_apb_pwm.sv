`timescale 1ns / 1ps

module tb_apb_pwm;

    localparam int NUM_CH = 4;

    logic              pclk;
    logic              presetn;
    logic [7:0]        paddr;
    logic              psel;
    logic              penable;
    logic              pwrite;
    logic [31:0]       pwdata;
    logic [31:0]       prdata;
    logic              pready;
    logic              pslverr;
    logic              fault_in;
    logic [NUM_CH-1:0] pwm_h;
    logic [NUM_CH-1:0] pwm_l;

    // 100 MHz APB Clock
    initial pclk = 1'b0;
    always #5 pclk = ~pclk;

    apb_pwm_top #(
        .NUM_CHANNELS(NUM_CH)
    ) dut (.*);

    // Continuous shoot-through safety check across all channels
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            // In reset
        end else if (|(pwm_h & pwm_l)) begin
            $error("SHOOT-THROUGH DETECTED across channels: pwm_h=%b pwm_l=%b at %0t!", pwm_h, pwm_l, $time);
            $finish;
        end
    end

    task automatic apb_write(input logic [7:0] addr, input logic [31:0] data);
        @(posedge pclk);
        psel    <= 1'b1;
        penable <= 1'b0;
        pwrite  <= 1'b1;
        paddr   <= addr;
        pwdata  <= data;
        @(posedge pclk);
        penable <= 1'b1;
        @(posedge pclk);
        assert (pready && !pslverr) else $error("APB write handshake error");
        psel    <= 1'b0;
        penable <= 1'b0;
        pwrite  <= 1'b0;
    endtask

    task automatic apb_read(input logic [7:0] addr, output logic [31:0] data);
        @(posedge pclk);
        psel    <= 1'b1;
        penable <= 1'b0;
        pwrite  <= 1'b0;
        paddr   <= addr;
        @(posedge pclk);
        penable <= 1'b1;
        @(posedge pclk);
        assert (pready && !pslverr) else $error("APB read handshake error");
        data    = prdata;
        psel    <= 1'b0;
        penable <= 1'b0;
    endtask

    logic [31:0] rdata;
    int          high_cycles;

    initial begin
        $dumpfile("apb_pwm.vcd");
        $dumpvars(0, tb_apb_pwm);

        presetn  = 1'b0;
        psel     = 1'b0;
        penable  = 1'b0;
        pwrite   = 1'b0;
        paddr    = 8'd0;
        pwdata   = 32'd0;
        fault_in = 1'b0;

        repeat (5) @(posedge pclk);
        presetn = 1'b1;

        // ============================================================
        // TEST 1: 4-Channel Complementary PWM (20%, 40%, 60%, 80%)
        // ============================================================
        $display("[TEST 1] 4-Channel Complementary PWM + Dead-time...");
        apb_write(8'h04, 32'd19); // Period = 20 cycles
        apb_write(8'h08, 32'd3);  // Deadtime = 3 cycles
        apb_write(8'h10, 32'd4);  // CH0 Duty = 4  (20%)
        apb_write(8'h14, 32'd8);  // CH1 Duty = 8  (40%)
        apb_write(8'h18, 32'd12); // CH2 Duty = 12 (60%)
        apb_write(8'h1C, 32'd16); // CH3 Duty = 16 (80%)

        apb_read(8'h18, rdata);
        assert (rdata == 32'd12) else $fatal(1, "CH2 DUTY readback mismatch!");

        // Enable all 4 channels + Complementary mode: CH_EN=4'b1111, POL=0, COMP_EN=1 -> 0x2F
        apb_write(8'h00, 32'h0000_002F);
        repeat (80) @(posedge pclk);

        // ============================================================
        // TEST 2: Global Hardware Fault Trip & W1C Recovery
        // ============================================================
        $display("[TEST 2] Global fault trip & W1C recovery...");
        fault_in = 1'b1;
        repeat (10) @(posedge pclk);
        assert ((pwm_h == 4'b0000) && (pwm_l == 4'b0000))
            else $fatal(1, "Not all channels clamped on fault!");

        fault_in = 1'b0;
        repeat (5) @(posedge pclk);
        apb_read(8'h0C, rdata);
        assert (rdata[4] == 1'b1) else $fatal(1, "Sticky fault flag (bit 4) not latched!");

        apb_write(8'h0C, 32'h0000_0010); // Clear sticky fault (bit 4)
        repeat (40) @(posedge pclk);

        // ============================================================
        // TEST 3: 0% & 100% Duty Edge Cases (CH0 = 0%, CH1 = 100%)
        // ============================================================
        $display("[TEST 3] 0%% (CH0) and 100%% (CH1) duty edge cases...");
        apb_write(8'h00, 32'h0000_0000);
        apb_write(8'h10, 32'd0);  // CH0 = 0%
        apb_write(8'h14, 32'd25); // CH1 = 100% (> Period 19)
        apb_write(8'h00, 32'h0000_0003); // Enable CH0 & CH1 single-ended
        repeat (5) @(posedge pclk);

        high_cycles = 0;
        repeat (20) begin
            @(posedge pclk);
            assert (pwm_h[0] == 1'b0) else $fatal(1, "CH0 0%% duty glitch!");
            if (pwm_h[1]) high_cycles++;
        end
        assert (high_cycles == 20) else $fatal(1, "CH1 100%% duty failed: %0d", high_cycles);

        // ============================================================
        // TEST 4: Glitch-Free Mid-Cycle Shadow Register Update (CH0)
        // ============================================================
        $display("[TEST 4] Glitch-free mid-cycle shadow register update...");
        apb_write(8'h00, 32'h0000_0000);
        apb_write(8'h10, 32'd4); // CH0 = 20%
        apb_write(8'h00, 32'h0000_0001);

        wait (dut.gen_pwm_ch[0].u_pwm_core.cnt == 16'd6);
        apb_write(8'h10, 32'd16);
        assert (dut.gen_pwm_ch[0].u_pwm_core.duty_shd == 16'd4)
            else $fatal(1, "CH0 shadow register updated mid-cycle!");

        wait (dut.gen_pwm_ch[0].u_pwm_core.cnt == 16'd0);
        @(posedge pclk);
        assert (dut.gen_pwm_ch[0].u_pwm_core.duty_shd == 16'd16)
            else $fatal(1, "CH0 shadow register missed period boundary!");

        // ============================================================
        // TEST 5: Polarity Inversion (POL = 1)
        // ============================================================
        $display("[TEST 5] Polarity inversion (active-low)...");
        apb_write(8'h00, 32'h0000_0011); // CH0_EN=1, POL=1, COMP_EN=0
        wait (dut.gen_pwm_ch[0].u_pwm_core.cnt == 16'd0);
        @(posedge pclk);

        high_cycles = 0;
        repeat (20) begin
            @(posedge pclk);
            if (pwm_h[0]) high_cycles++;
        end
        assert (high_cycles == 4) else $fatal(1, "Polarity inversion failed: %0d", high_cycles);

        $display("ALL 5 MULTI-CHANNEL TESTS PASSED!");
        $finish;
    end

endmodule
