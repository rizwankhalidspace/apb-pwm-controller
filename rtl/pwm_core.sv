`timescale 1ns / 1ps

module pwm_core (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        en,
    input  logic        pol,
    input  logic [15:0] period_cfg,
    input  logic [15:0] duty_cfg,
    output logic        pwm_raw,
    output logic        running
);

    logic [15:0] cnt;
    logic [15:0] period_shd;
    logic [15:0] duty_shd;
    logic        pwm_pre_pol;

    wire period_end = (cnt >= period_shd);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt        <= 16'd0;
            period_shd <= 16'd0;
            duty_shd   <= 16'd0;
            running    <= 1'b0;
        end else if (!en) begin
            cnt        <= 16'd0;
            period_shd <= period_cfg;
            duty_shd   <= duty_cfg;
            running    <= 1'b0;
        end else begin
            running <= 1'b1;
            if (period_end) begin
                cnt        <= 16'd0;
                period_shd <= period_cfg;
                duty_shd   <= duty_cfg;
            end else begin
                cnt <= cnt + 16'd1;
            end
        end
    end

    always_comb begin
        if (!en) begin
            pwm_pre_pol = 1'b0;
        end else if (duty_shd == 16'd0) begin
            pwm_pre_pol = 1'b0;
        end else if (duty_shd > period_shd) begin
            pwm_pre_pol = 1'b1;
        end else begin
            pwm_pre_pol = (cnt < duty_shd);
        end

        pwm_raw = pol ? ~pwm_pre_pol : pwm_pre_pol;
    end

endmodule
