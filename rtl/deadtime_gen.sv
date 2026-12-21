`timescale 1ns / 1ps

module deadtime_gen (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       en,
    input  logic       comp_en,
    input  logic       fault_active,
    input  logic [7:0] dt_cycles,
    input  logic       pwm_raw,
    output logic       pwm_h,
    output logic       pwm_l
);

    logic [7:0] dt_cnt_h;
    logic [7:0] dt_cnt_l;
    logic       pwm_h_int;
    logic       pwm_l_int;

    wire target_h = pwm_raw;
    wire target_l = comp_en ? ~pwm_raw : 1'b0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dt_cnt_h  <= 8'd0;
            dt_cnt_l  <= 8'd0;
            pwm_h_int <= 1'b0;
            pwm_l_int <= 1'b0;
        end else if (!en || fault_active) begin
            dt_cnt_h  <= 8'd0;
            dt_cnt_l  <= 8'd0;
            pwm_h_int <= 1'b0;
            pwm_l_int <= 1'b0;
        end else if (!comp_en) begin
            dt_cnt_h  <= 8'd0;
            dt_cnt_l  <= 8'd0;
            pwm_h_int <= target_h;
            pwm_l_int <= 1'b0;
        end else begin
            // High-side rising-edge dead-time delay
            if (!target_h) begin
                dt_cnt_h  <= 8'd0;
                pwm_h_int <= 1'b0;
            end else if (!pwm_l_int) begin
                if (dt_cnt_h >= dt_cycles) begin
                    pwm_h_int <= 1'b1;
                end else begin
                    dt_cnt_h  <= dt_cnt_h + 8'd1;
                    pwm_h_int <= 1'b0;
                end
            end

            // Low-side rising-edge dead-time delay
            if (!target_l) begin
                dt_cnt_l  <= 8'd0;
                pwm_l_int <= 1'b0;
            end else if (!pwm_h_int) begin
                if (dt_cnt_l >= dt_cycles) begin
                    pwm_l_int <= 1'b1;
                end else begin
                    dt_cnt_l  <= dt_cnt_l + 8'd1;
                    pwm_l_int <= 1'b0;
                end
            end
        end
    end

    assign pwm_h = fault_active ? 1'b0 : pwm_h_int;
    assign pwm_l = fault_active ? 1'b0 : pwm_l_int;

endmodule
