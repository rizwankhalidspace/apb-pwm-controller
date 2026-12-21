@echo off
call D:\fpga_asic\oss-cad-suite\environment.bat
cd /d "%~dp0"

yosys -p "read_verilog -sv ..\rtl\pwm_core.sv ..\rtl\deadtime_gen.sv ..\rtl\apb_pwm_top.sv; synth_xilinx -top apb_pwm_top; check -assert; stat"
