@echo off
call D:\fpga_asic\oss-cad-suite\environment.bat
cd /d "%~dp0"

set VERILATOR_ROOT=D:\fpga_asic\oss-cad-suite\share\verilator

REM 1. Strict Verilator lint check
verilator_bin.exe --lint-only -Wall ..\rtl\pwm_core.sv ..\rtl\deadtime_gen.sv ..\rtl\apb_pwm_top.sv ..\tb\tb_apb_pwm.sv --top-module tb_apb_pwm
if %errorlevel% neq 0 exit /b %errorlevel%

REM 2. Compile & run simulation with Icarus Verilog
iverilog -g2012 -o apb_pwm.vvp ..\rtl\pwm_core.sv ..\rtl\deadtime_gen.sv ..\rtl\apb_pwm_top.sv ..\tb\tb_apb_pwm.sv
if %errorlevel% neq 0 exit /b %errorlevel%

vvp apb_pwm.vvp
