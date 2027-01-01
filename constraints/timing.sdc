# 宣告板載 50 MHz 主時脈（週期 20.0 ns）
create_clock -name MAX10_CLK1_50 -period 20.000 [get_ports {MAX10_CLK1_50}]

# 自動計算時脈不確定度
derive_clock_uncertainty

# 撥碼開關與按鍵已於 input_ctrl 內部做兩級同步，設為非同步輸入
set_false_path -from [get_ports {SW[*] KEY[*] GPIO[*]}] -to *

# LED、七段顯示器與純類比電阻網 VGA 輸出不須對外部晶片做嚴格 Setup/Hold 檢查
set_false_path -from * -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*] VGA_*}]